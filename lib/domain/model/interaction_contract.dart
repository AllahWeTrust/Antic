import 'model_types.dart';

/// Protocol template defining how ANTIC translates its internal
/// [AnticInteractionRequest] into a provider's native HTTP API and normalizes
/// responses, streaming events, tool calls, reasoning metadata, and errors.
enum ProviderRequestTemplateKind {
  openaiResponses('openai_responses', 'OpenAI Responses API', '/responses'),
  openaiChatCompletions(
    'openai_chat_completions',
    'OpenAI Chat Completions API',
    '/chat/completions',
  ),
  anthropicMessages('anthropic_messages', 'Anthropic Messages API', '/messages'),
  geminiGenerateContent(
    'gemini_generate_content',
    'Gemini GenerateContent API',
    '/models/{model}:generateContent',
  ),
  ollamaChat('ollama_chat', 'Ollama Native Chat API', '/api/chat'),
  openaiCompatible(
    'openai_compatible',
    'OpenAI-Compatible Protocol',
    '/chat/completions',
  ),
  customTemplate('custom_template', 'Custom Protocol', '');

  const ProviderRequestTemplateKind(
    this.wireName,
    this.label,
    this.defaultPath,
  );

  final String wireName;
  final String label;
  final String defaultPath;

  static ProviderRequestTemplateKind defaultForProvider(ProviderKind kind) =>
      switch (kind) {
        ProviderKind.openai => ProviderRequestTemplateKind.openaiResponses,
        ProviderKind.anthropic => ProviderRequestTemplateKind.anthropicMessages,
        ProviderKind.googleGemini =>
          ProviderRequestTemplateKind.geminiGenerateContent,
        ProviderKind.ollama => ProviderRequestTemplateKind.ollamaChat,
        ProviderKind.openRouter ||
        ProviderKind.lmStudio ||
        ProviderKind.openaiCompatible =>
          ProviderRequestTemplateKind.openaiCompatible,
        ProviderKind.comfyUi ||
        ProviderKind.anticManagedRuntime ||
        ProviderKind.customEndpoint =>
          ProviderRequestTemplateKind.customTemplate,
      };

  static ProviderRequestTemplateKind fromWire(String? raw) =>
      ProviderRequestTemplateKind.values.firstWhere(
        (t) => t.wireName == raw,
        orElse: () => ProviderRequestTemplateKind.openaiCompatible,
      );

  /// Genuine capabilities supported by this protocol template.
  Set<String> get supportedCapabilities => switch (this) {
    ProviderRequestTemplateKind.openaiResponses => const {
      'Text',
      'Streaming',
      'Reasoning',
      'Tool Calling',
      'Vision',
      'Image Generation',
      'Structured Output',
    },
    ProviderRequestTemplateKind.openaiChatCompletions => const {
      'Text',
      'Streaming',
      'Reasoning',
      'Tool Calling',
      'Vision',
      'Structured Output',
    },
    ProviderRequestTemplateKind.anthropicMessages => const {
      'Text',
      'Streaming',
      'Reasoning',
      'Tool Calling',
      'Vision',
    },
    ProviderRequestTemplateKind.geminiGenerateContent => const {
      'Text',
      'Streaming',
      'Reasoning',
      'Tool Calling',
      'Vision',
      'Image Generation',
      'Structured Output',
    },
    ProviderRequestTemplateKind.ollamaChat => const {
      'Text',
      'Streaming',
      'Tool Calling',
      'Vision',
    },
    ProviderRequestTemplateKind.openaiCompatible => const {
      'Text',
      'Streaming',
      'Tool Calling',
      'Vision',
    },
    ProviderRequestTemplateKind.customTemplate => const {
      'Text',
      'Streaming',
      'Tool Calling',
    },
  };
}

enum AuthPlacement {
  bearerHeader('bearer_header', 'Bearer Token Header'),
  customHeader('custom_header', 'API Key Header'),
  queryParam('query_param', 'Query Parameter'),
  none('none', 'No Auth');

  const AuthPlacement(this.wireName, this.label);
  final String wireName;
  final String label;

  static AuthPlacement fromWire(String? raw) => AuthPlacement.values.firstWhere(
    (a) => a.wireName == raw,
    orElse: () => AuthPlacement.bearerHeader,
  );
}

/// Structured, persistent request-template configuration for a
/// [ProviderConnection]. Drives actual wire HTTP request construction.
class ProviderTemplateConfig {
  const ProviderTemplateConfig({
    this.httpMethod = 'POST',
    this.endpointPath = '',
    this.authPlacement = AuthPlacement.bearerHeader,
    this.authFieldName = 'Authorization',
    this.extraHeaders = const {},
    this.queryParams = const {},
    this.streamEnabled = true,
    this.streamProtocol = 'SSE',
    this.responseTextPath = '',
  });

  final String httpMethod;
  final String endpointPath;
  final AuthPlacement authPlacement;
  final String authFieldName;
  final Map<String, String> extraHeaders;
  final Map<String, String> queryParams;
  final bool streamEnabled;
  final String streamProtocol;
  final String responseTextPath;

  factory ProviderTemplateConfig.defaultsFor(ProviderRequestTemplateKind kind) =>
      switch (kind) {
        ProviderRequestTemplateKind.openaiResponses =>
          const ProviderTemplateConfig(
            endpointPath: '/responses',
            authPlacement: AuthPlacement.bearerHeader,
            authFieldName: 'Authorization',
            streamProtocol: 'SSE (response.output_text.delta)',
            responseTextPath: 'output[].content[].text',
          ),
        ProviderRequestTemplateKind.openaiChatCompletions =>
          const ProviderTemplateConfig(
            endpointPath: '/chat/completions',
            authPlacement: AuthPlacement.bearerHeader,
            authFieldName: 'Authorization',
            streamProtocol: 'SSE (choices[0].delta.content)',
            responseTextPath: 'choices[0].message.content',
          ),
        ProviderRequestTemplateKind.anthropicMessages =>
          const ProviderTemplateConfig(
            endpointPath: '/messages',
            authPlacement: AuthPlacement.customHeader,
            authFieldName: 'x-api-key',
            extraHeaders: {'anthropic-version': '2023-06-01'},
            streamProtocol: 'SSE (content_block_delta)',
            responseTextPath: 'content[].text',
          ),
        ProviderRequestTemplateKind.geminiGenerateContent =>
          const ProviderTemplateConfig(
            endpointPath: '/models/{model}:generateContent',
            authPlacement: AuthPlacement.queryParam,
            authFieldName: 'key',
            streamProtocol: 'SSE (:streamGenerateContent?alt=sse)',
            responseTextPath: 'candidates[0].content.parts[].text',
          ),
        ProviderRequestTemplateKind.ollamaChat => const ProviderTemplateConfig(
          endpointPath: '/api/chat',
          authPlacement: AuthPlacement.none,
          authFieldName: '',
          streamProtocol: 'NDJSON (message.content)',
          responseTextPath: 'message.content',
        ),
        ProviderRequestTemplateKind.openaiCompatible =>
          const ProviderTemplateConfig(
            endpointPath: '/chat/completions',
            authPlacement: AuthPlacement.bearerHeader,
            authFieldName: 'Authorization',
            streamProtocol: 'SSE (choices[0].delta.content)',
            responseTextPath: 'choices[0].message.content',
          ),
        ProviderRequestTemplateKind.customTemplate =>
          const ProviderTemplateConfig(
            endpointPath: '/chat/completions',
            authPlacement: AuthPlacement.bearerHeader,
            authFieldName: 'Authorization',
            streamProtocol: 'SSE / JSON',
            responseTextPath: 'choices[0].message.content',
          ),
      };

  ProviderTemplateConfig copyWith({
    String? httpMethod,
    String? endpointPath,
    AuthPlacement? authPlacement,
    String? authFieldName,
    Map<String, String>? extraHeaders,
    Map<String, String>? queryParams,
    bool? streamEnabled,
    String? streamProtocol,
    String? responseTextPath,
  }) => ProviderTemplateConfig(
    httpMethod: httpMethod ?? this.httpMethod,
    endpointPath: endpointPath ?? this.endpointPath,
    authPlacement: authPlacement ?? this.authPlacement,
    authFieldName: authFieldName ?? this.authFieldName,
    extraHeaders: extraHeaders ?? this.extraHeaders,
    queryParams: queryParams ?? this.queryParams,
    streamEnabled: streamEnabled ?? this.streamEnabled,
    streamProtocol: streamProtocol ?? this.streamProtocol,
    responseTextPath: responseTextPath ?? this.responseTextPath,
  );

  Map<String, dynamic> toJson() => {
    'httpMethod': httpMethod,
    'endpointPath': endpointPath,
    'authPlacement': authPlacement.wireName,
    'authFieldName': authFieldName,
    'extraHeaders': extraHeaders,
    'queryParams': queryParams,
    'streamEnabled': streamEnabled,
    'streamProtocol': streamProtocol,
    'responseTextPath': responseTextPath,
  };

  factory ProviderTemplateConfig.fromJson(
    Map<String, dynamic> m, {
    required ProviderRequestTemplateKind fallbackKind,
  }) {
    final d = ProviderTemplateConfig.defaultsFor(fallbackKind);
    return ProviderTemplateConfig(
      httpMethod: m['httpMethod']?.toString() ?? d.httpMethod,
      endpointPath: m['endpointPath']?.toString() ?? d.endpointPath,
      authPlacement: AuthPlacement.fromWire(
        m['authPlacement']?.toString() ?? d.authPlacement.wireName,
      ),
      authFieldName: m['authFieldName']?.toString() ?? d.authFieldName,
      extraHeaders: (m['extraHeaders'] is Map)
          ? (m['extraHeaders'] as Map).map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            )
          : d.extraHeaders,
      queryParams: (m['queryParams'] is Map)
          ? (m['queryParams'] as Map).map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            )
          : d.queryParams,
      streamEnabled: m['streamEnabled'] as bool? ?? d.streamEnabled,
      streamProtocol: m['streamProtocol']?.toString() ?? d.streamProtocol,
      responseTextPath: m['responseTextPath']?.toString() ?? d.responseTextPath,
    );
  }
}

enum AnticMessageRole { human, agent, toolResult }

enum AnticContentPartType { text, imageUrl, imageBase64 }

/// Provider-independent multimodal content part.
class AnticContentPart {
  const AnticContentPart.text(this.text)
    : type = AnticContentPartType.text,
      url = null,
      base64Data = null,
      mimeType = null;

  const AnticContentPart.imageUrl(this.url, {this.mimeType = 'image/png'})
    : type = AnticContentPartType.imageUrl,
      text = null,
      base64Data = null;

  const AnticContentPart.imageBase64(
    this.base64Data, {
    required this.mimeType,
  }) : type = AnticContentPartType.imageBase64,
       text = null,
       url = null;

  final AnticContentPartType type;
  final String? text;
  final String? url;
  final String? base64Data;
  final String? mimeType;
}

/// Provider-independent tool definition exposed to a model.
class AnticToolDefinition {
  const AnticToolDefinition({
    required this.name,
    required this.description,
    this.parametersSchema = const {'type': 'object', 'properties': {}},
    this.requiresWrite = false,
    this.requiresDelete = false,
  });

  final String name;
  final String description;
  final Map<String, dynamic> parametersSchema;
  final bool requiresWrite;
  final bool requiresDelete;
}

/// Normalized tool invocation requested by a model.
class AnticToolCall {
  const AnticToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  final String id;
  final String name;
  final Map<String, dynamic> arguments;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'arguments': arguments,
  };
}

/// Normalized tool execution result returned back to the model.
class AnticToolResult {
  const AnticToolResult({
    required this.toolCallId,
    required this.toolName,
    required this.output,
    this.isError = false,
  });

  final String toolCallId;
  final String toolName;
  final String output;
  final bool isError;
}

/// Provider-independent message in an agentic interaction thread.
class AnticInteractionMessage {
  const AnticInteractionMessage({
    required this.role,
    this.parts = const [],
    this.toolCalls = const [],
    this.toolResult,
    this.reasoningText,
  });

  factory AnticInteractionMessage.human(String text) => AnticInteractionMessage(
    role: AnticMessageRole.human,
    parts: [AnticContentPart.text(text)],
  );

  factory AnticInteractionMessage.agent(
    String text, {
    List<AnticToolCall> toolCalls = const [],
    String? reasoningText,
  }) => AnticInteractionMessage(
    role: AnticMessageRole.agent,
    parts: text.isEmpty ? const [] : [AnticContentPart.text(text)],
    toolCalls: toolCalls,
    reasoningText: reasoningText,
  );

  factory AnticInteractionMessage.toolResult(AnticToolResult result) =>
      AnticInteractionMessage(
        role: AnticMessageRole.toolResult,
        toolResult: result,
      );

  final AnticMessageRole role;
  final List<AnticContentPart> parts;
  final List<AnticToolCall> toolCalls;
  final AnticToolResult? toolResult;
  final String? reasoningText;

  String get plainText => parts
      .where((p) => p.type == AnticContentPartType.text && p.text != null)
      .map((p) => p.text!)
      .join('\n');
}

/// Normalized reasoning configuration driven by the model's real capabilities.
class AnticReasoningConfig {
  const AnticReasoningConfig({
    this.enabled = false,
    this.effort = '',
    this.budgetTokens,
    this.providerOverrides = const {},
  });

  final bool enabled;

  /// Normalized effort level: 'low' | 'medium' | 'high' | 'extended' | ''.
  final String effort;
  final int? budgetTokens;
  final Map<String, dynamic> providerOverrides;
}

/// Complete provider-independent internal ANTIC interaction request.
class AnticInteractionRequest {
  const AnticInteractionRequest({
    required this.modelIdentifier,
    this.systemInstructions = '',
    this.memoryContext = const [],
    required this.messages,
    this.tools = const [],
    this.toolChoice = 'auto',
    this.reasoning = const AnticReasoningConfig(),
    this.structuredOutputSchema,
    this.temperature = 0.4,
    this.topP,
    this.maxTokens = 2048,
    this.maxContextTokens,
    this.stream = false,
    this.enableNativeImageGeneration = true,
    this.providerExtras = const {},
  });

  final String modelIdentifier;
  final String systemInstructions;
  final List<String> memoryContext;
  final List<AnticInteractionMessage> messages;
  final List<AnticToolDefinition> tools;
  final String toolChoice;
  final AnticReasoningConfig reasoning;
  final Map<String, dynamic>? structuredOutputSchema;
  final double temperature;
  final double? topP;
  final int maxTokens;
  final int? maxContextTokens;
  final bool stream;
  final bool enableNativeImageGeneration;
  final Map<String, dynamic> providerExtras;

  String get composedSystemInstructions {
    final parts = <String>[
      if (systemInstructions.trim().isNotEmpty) systemInstructions.trim(),
      if (memoryContext.isNotEmpty)
        'Relevant Agent Memory:\n${memoryContext.map((m) => '- $m').join('\n')}',
    ];
    return parts.join('\n\n');
  }

  AnticInteractionRequest copyWith({
    String? systemInstructions,
    List<AnticInteractionMessage>? messages,
    int? maxTokens,
    int? maxContextTokens,
    bool? stream,
  }) => AnticInteractionRequest(
    modelIdentifier: modelIdentifier,
    systemInstructions: systemInstructions ?? this.systemInstructions,
    memoryContext: memoryContext,
    messages: messages ?? this.messages,
    tools: tools,
    toolChoice: toolChoice,
    reasoning: reasoning,
    structuredOutputSchema: structuredOutputSchema,
    temperature: temperature,
    topP: topP,
    maxTokens: maxTokens ?? this.maxTokens,
    maxContextTokens: maxContextTokens ?? this.maxContextTokens,
    stream: stream ?? this.stream,
    enableNativeImageGeneration: enableNativeImageGeneration,
    providerExtras: providerExtras,
  );
}

/// Image produced directly by an image-capable LLM (OpenAI Responses
/// `image_generation_call`, Gemini `inlineData`, OpenRouter multimodal) or by
/// an agentic `generate_media` tool invocation.
class AnticGeneratedImage {
  const AnticGeneratedImage({
    this.base64Data,
    this.url,
    this.filePath,
    this.mimeType = 'image/png',
    this.revisedPrompt = '',
    this.modelName = '',
    this.width,
    this.height,
  });

  final String? base64Data;
  final String? url;
  final String? filePath;
  final String mimeType;
  final String revisedPrompt;
  final String modelName;
  final int? width;
  final int? height;

  bool get hasRenderableSource =>
      (base64Data != null && base64Data!.trim().isNotEmpty) ||
      (url != null && url!.trim().isNotEmpty) ||
      (filePath != null && filePath!.trim().isNotEmpty);

  Map<String, dynamic> toJson() => {
    if (base64Data != null && base64Data!.isNotEmpty) 'base64Data': base64Data,
    if (url != null && url!.isNotEmpty) 'url': url,
    if (filePath != null && filePath!.isNotEmpty) 'filePath': filePath,
    'mimeType': mimeType,
    if (revisedPrompt.isNotEmpty) 'revisedPrompt': revisedPrompt,
    if (modelName.isNotEmpty) 'modelName': modelName,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
  };

  factory AnticGeneratedImage.fromJson(Map<String, dynamic> json) =>
      AnticGeneratedImage(
        base64Data: json['base64Data']?.toString(),
        url: json['url']?.toString(),
        filePath: json['filePath']?.toString(),
        mimeType: json['mimeType']?.toString().trim().isNotEmpty == true
            ? json['mimeType'].toString().trim()
            : 'image/png',
        revisedPrompt: json['revisedPrompt']?.toString() ?? '',
        modelName: json['modelName']?.toString() ?? '',
        width: (json['width'] as num?)?.toInt(),
        height: (json['height'] as num?)?.toInt(),
      );

  /// Formats one or more [images] as `antic-media` fenced blocks appended to
  /// assistant message content so they persist cleanly across Desktop, Web,
  /// SQLite, and sync snapshots and render inline via `RichMessageRenderer`.
  static String appendBlocks(
    String text,
    List<AnticGeneratedImage> images,
  ) {
    final valid = images.where((i) => i.hasRenderableSource).toList();
    if (valid.isEmpty) return text;
    if (text.contains('```antic-media')) return text;
    final buf = StringBuffer();
    if (text.trim().isNotEmpty) {
      buf.writeln(text.trimRight());
      buf.writeln();
    }
    for (final img in valid) {
      buf.writeln('```antic-media');
      buf.writeln(_encodeCompactJson(img.toJson()));
      buf.writeln('```');
    }
    return buf.toString().trim();
  }

  static String _encodeCompactJson(Map<String, dynamic> m) {
    final parts = <String>[];
    for (final e in m.entries) {
      final k = _esc(e.key);
      final v = e.value;
      if (v is num || v is bool) {
        parts.add('"$k":$v');
      } else {
        parts.add('"$k":"${_esc(v.toString())}"');
      }
    }
    return '{${parts.join(',')}}';
  }

  static String _esc(String s) => s
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r')
      .replaceAll('\t', r'\t');
}

class AnticTokenUsage {
  const AnticTokenUsage({
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.reasoningTokens = 0,
    this.cachedTokens = 0,
    this.imageCount = 0,
    this.audioSeconds = 0.0,
    this.videoSeconds = 0.0,
    this.providerReported = false,
    this.providerReportedCostUsd,
  });

  final int inputTokens;
  final int outputTokens;
  final int reasoningTokens;
  final int cachedTokens;
  final int imageCount;
  final double audioSeconds;
  final double videoSeconds;
  final bool providerReported;

  /// Exact USD cost reported directly by the provider (e.g. OpenRouter
  /// `usage.cost`, LiteLLM `x-litellm-response-cost`, proxy `x-cost-usd`).
  /// Always preferred over any local calculation when present.
  final double? providerReportedCostUsd;

  int get totalTokens => inputTokens + outputTokens;

  bool get hasAnyMetrics =>
      inputTokens > 0 ||
      outputTokens > 0 ||
      reasoningTokens > 0 ||
      cachedTokens > 0 ||
      imageCount > 0 ||
      audioSeconds > 0 ||
      videoSeconds > 0 ||
      providerReportedCostUsd != null;

  AnticTokenUsage merge(AnticTokenUsage other) => AnticTokenUsage(
    inputTokens: other.inputTokens > 0 ? other.inputTokens : inputTokens,
    outputTokens: other.outputTokens > 0 ? other.outputTokens : outputTokens,
    reasoningTokens:
        other.reasoningTokens > 0 ? other.reasoningTokens : reasoningTokens,
    cachedTokens: other.cachedTokens > 0 ? other.cachedTokens : cachedTokens,
    imageCount: imageCount + other.imageCount,
    audioSeconds: audioSeconds + other.audioSeconds,
    videoSeconds: videoSeconds + other.videoSeconds,
    providerReported: providerReported || other.providerReported,
    providerReportedCostUsd:
        other.providerReportedCostUsd ?? providerReportedCostUsd,
  );

  Map<String, dynamic> toJson() => {
    'inputTokens': inputTokens,
    'outputTokens': outputTokens,
    'reasoningTokens': reasoningTokens,
    'cachedTokens': cachedTokens,
    if (imageCount > 0) 'imageCount': imageCount,
    if (audioSeconds > 0) 'audioSeconds': audioSeconds,
    if (videoSeconds > 0) 'videoSeconds': videoSeconds,
    'providerReported': providerReported,
    if (providerReportedCostUsd != null)
      'providerReportedCostUsd': providerReportedCostUsd,
    'totalTokens': totalTokens,
  };
}

enum AnticStreamEventType {
  textDelta,
  reasoningDelta,
  reasoningReset,
  toolCall,
  mediaGenerating,
  mediaGenerated,
  usage,
  done,
  error,
}

class AnticStreamEvent {
  const AnticStreamEvent({
    required this.type,
    this.text = '',
    this.toolCall,
    this.mediaImage,
    this.usage,
    this.finishReason,
  });

  final AnticStreamEventType type;
  final String text;
  final AnticToolCall? toolCall;
  final AnticGeneratedImage? mediaImage;
  final AnticTokenUsage? usage;
  final String? finishReason;
}

/// Normalized response returned by every Provider Request Template.
class AnticInteractionResponse {
  const AnticInteractionResponse({
    this.text = '',
    this.reasoningText = '',
    this.toolCalls = const [],
    this.generatedImages = const [],
    this.structuredOutput,
    this.finishReason = '',
    this.usage = const AnticTokenUsage(),
    this.rawProviderMetadata = const {},
  });

  final String text;
  final String reasoningText;
  final List<AnticToolCall> toolCalls;
  final List<AnticGeneratedImage> generatedImages;
  final Map<String, dynamic>? structuredOutput;
  final String finishReason;
  final AnticTokenUsage usage;
  final Map<String, dynamic> rawProviderMetadata;

  bool get hasToolCalls => toolCalls.isNotEmpty;
  bool get hasGeneratedImages => generatedImages.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'text': text,
    if (reasoningText.isNotEmpty) 'reasoningText': reasoningText,
    if (toolCalls.isNotEmpty)
      'toolCalls': toolCalls.map((t) => t.toJson()).toList(),
    if (generatedImages.isNotEmpty)
      'generatedImages': generatedImages.map((i) => i.toJson()).toList(),
    if (structuredOutput != null) 'structuredOutput': structuredOutput,
    'finishReason': finishReason,
    'usage': usage.toJson(),
  };
}

/// Postman-inspired sanitized debugging trace for a single model request.
/// Sensitive credentials (API keys, Bearer tokens, query keys) are ALWAYS masked.
class RequestInspectionRecord {
  const RequestInspectionRecord({
    required this.id,
    required this.connectionName,
    required this.template,
    required this.method,
    required this.sanitizedUrl,
    required this.sanitizedHeaders,
    required this.payload,
    this.streamEvents = const [],
    this.statusCode,
    this.normalizedResponse,
    this.error,
    required this.durationMs,
    required this.timestamp,
  });

  final String id;
  final String connectionName;
  final ProviderRequestTemplateKind template;
  final String method;
  final String sanitizedUrl;
  final Map<String, String> sanitizedHeaders;
  final Map<String, dynamic> payload;
  final List<String> streamEvents;
  final int? statusCode;
  final AnticInteractionResponse? normalizedResponse;
  final String? error;
  final int durationMs;
  final DateTime timestamp;

  /// Redacts sensitive headers and query parameters so credentials never leak.
  static Map<String, String> sanitizeHeaders(Map<String, String> raw) {
    final out = <String, String>{};
    for (final e in raw.entries) {
      final lower = e.key.toLowerCase();
      if (lower.contains('auth') ||
          lower.contains('token') ||
          lower.contains('secret') ||
          lower.contains('key')) {
        out[e.key] = e.value.startsWith('Bearer ') ? 'Bearer ••••••••' : '••••••••';
      } else {
        out[e.key] = e.value;
      }
    }
    return out;
  }

  static String sanitizeUrl(String url, Map<String, dynamic> queryParams) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    final sanitizedQuery = <String, String>{};
    for (final e in {...uri.queryParameters, ...queryParams}.entries) {
      final lower = e.key.toLowerCase();
      sanitizedQuery[e.key] =
          (lower.contains('key') ||
              lower.contains('token') ||
              lower.contains('auth') ||
              lower.contains('secret'))
          ? '••••••••'
          : '${e.value}';
    }
    return uri.replace(
      queryParameters: sanitizedQuery.isEmpty ? null : sanitizedQuery,
    ).toString();
  }
}
