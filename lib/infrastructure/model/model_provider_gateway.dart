import 'package:dio/dio.dart';

import '../../domain/model/model_entities.dart';
import '../../domain/model/model_types.dart';

class ProviderVerifyResult {
  const ProviderVerifyResult({
    required this.ok,
    required this.message,
    this.discoveredModels = const [],
  });

  final bool ok;
  final String message;
  final List<String> discoveredModels;
}

/// Provider-agnostic HTTP gateway for verifying connections and sending real
/// chat completions to OpenAI, Anthropic, Google Gemini, OpenRouter, Ollama,
/// LM Studio, and OpenAI-compatible endpoints. Never fakes responses.
class ModelProviderGateway {
  ModelProviderGateway(this._dio);

  final Dio _dio;

  Future<ProviderVerifyResult> verifyConnection(ProviderConnection p) async {
    final base = p.endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    if (base.isEmpty) {
      return const ProviderVerifyResult(
        ok: false,
        message: 'Enter a provider endpoint URL.',
      );
    }
    if (p.kind.requiresApiKey && p.apiKey.trim().isEmpty) {
      return ProviderVerifyResult(
        ok: false,
        message: '${p.kind.label} requires an API key.',
      );
    }

    try {
      switch (p.kind) {
        case ProviderKind.ollama:
          final res = await _dio.get<Map<String, dynamic>>('$base/api/tags');
          final list = (res.data?['models'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map((m) => m['name'] as String? ?? '')
              .where((s) => s.isNotEmpty)
              .toList(growable: false);
          return ProviderVerifyResult(
            ok: true,
            message: 'Connected to Ollama (${list.length} models installed).',
            discoveredModels: list,
          );

        case ProviderKind.anthropic:
          final res = await _dio.get<Map<String, dynamic>>(
            '$base/models',
            options: Options(
              headers: {
                'x-api-key': p.apiKey.trim(),
                'anthropic-version': '2023-06-01',
              },
            ),
          );
          final list = (res.data?['data'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map((m) => m['id'] as String? ?? '')
              .where((s) => s.isNotEmpty)
              .toList(growable: false);
          return ProviderVerifyResult(
            ok: true,
            message: 'Connected to Anthropic (${list.length} models).',
            discoveredModels: list,
          );

        case ProviderKind.googleGemini:
          final res = await _dio.get<Map<String, dynamic>>(
            '$base/models',
            queryParameters: {'key': p.apiKey.trim()},
          );
          final list = (res.data?['models'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map((m) => (m['name'] as String? ?? '').replaceFirst('models/', ''))
              .where((s) => s.isNotEmpty)
              .toList(growable: false);
          return ProviderVerifyResult(
            ok: true,
            message: 'Connected to Google Gemini (${list.length} models).',
            discoveredModels: list,
          );

        case ProviderKind.openai:
        case ProviderKind.openRouter:
        case ProviderKind.lmStudio:
        case ProviderKind.openaiCompatible:
        case ProviderKind.customEndpoint:
          final res = await _dio.get<Map<String, dynamic>>(
            '$base/models',
            options: Options(
              headers: {
                if (p.apiKey.trim().isNotEmpty)
                  'Authorization': 'Bearer ${p.apiKey.trim()}',
              },
            ),
          );
          final list = (res.data?['data'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map((m) => m['id'] as String? ?? '')
              .where((s) => s.isNotEmpty)
              .toList(growable: false);
          return ProviderVerifyResult(
            ok: true,
            message: 'Connected to ${p.name} (${list.length} models).',
            discoveredModels: list,
          );
      }
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      return ProviderVerifyResult(
        ok: false,
        message: code != null
            ? 'HTTP $code from ${p.name}: ${e.response?.statusMessage ?? e.message}'
            : 'Unable to reach ${p.name} at $base (${e.type.name}).',
      );
    } catch (e) {
      return ProviderVerifyResult(ok: false, message: '$e');
    }
  }

  /// Sends a real chat completion request for Model Playground.
  /// Throws a clear, factual error if the model has no connected runtime or
  /// the endpoint rejects the request.
  Future<String> sendPlaygroundCompletion({
    required WorkspaceModel model,
    required ProviderConnection? provider,
    required List<ModelPlaygroundMessage> history,
    required String systemPrompt,
    required double temperature,
  }) async {
    if (model.category == ModelCategory.localArtifact && provider == null) {
      throw Exception(
        'This model (${model.name}) is a downloaded ${model.format.label} artifact '
        'at "${model.localPath}". Connect a compatible local inference endpoint '
        '(e.g. Ollama, LM Studio, or llama.cpp OpenAI-compatible server) in Provider Connections to run inference.',
      );
    }
    if (provider == null) {
      throw Exception(
        'No Provider Connection linked to "${model.name}". Configure one in Provider Connections.',
      );
    }
    final base = provider.endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    final messagesPayload = <Map<String, String>>[
      if (systemPrompt.trim().isNotEmpty)
        {'role': 'system', 'content': systemPrompt.trim()},
      for (final m in history) {'role': m.role, 'content': m.content},
    ];

    switch (provider.kind) {
      case ProviderKind.ollama:
        final res = await _dio.post<Map<String, dynamic>>(
          '$base/api/chat',
          data: {
            'model': model.modelIdentifier,
            'messages': messagesPayload,
            'stream': false,
            'options': {'temperature': temperature},
          },
        );
        final msg = res.data?['message'] as Map<String, dynamic>?;
        return (msg?['content'] as String? ?? '').trim();

      case ProviderKind.anthropic:
        final res = await _dio.post<Map<String, dynamic>>(
          '$base/messages',
          data: {
            'model': model.modelIdentifier,
            'max_tokens': 2048,
            'temperature': temperature,
            if (systemPrompt.trim().isNotEmpty) 'system': systemPrompt.trim(),
            'messages': [
              for (final m in history) {'role': m.role, 'content': m.content},
            ],
          },
          options: Options(
            headers: {
              'x-api-key': provider.apiKey.trim(),
              'anthropic-version': '2023-06-01',
            },
          ),
        );
        final content = res.data?['content'] as List<dynamic>? ?? const [];
        final first = content.firstOrNull as Map<String, dynamic>?;
        return (first?['text'] as String? ?? '').trim();

      case ProviderKind.googleGemini:
        final res = await _dio.post<Map<String, dynamic>>(
          '$base/models/${model.modelIdentifier}:generateContent',
          queryParameters: {'key': provider.apiKey.trim()},
          data: {
            'contents': [
              for (final m in history)
                {
                  'role': m.role == 'assistant' ? 'model' : 'user',
                  'parts': [
                    {'text': m.content},
                  ],
                },
            ],
            'generationConfig': {'temperature': temperature},
          },
        );
        final cands = res.data?['candidates'] as List<dynamic>? ?? const [];
        final first = cands.firstOrNull as Map<String, dynamic>?;
        final parts =
            (first?['content'] as Map<String, dynamic>?)?['parts']
                as List<dynamic>? ??
            const [];
        return ((parts.firstOrNull as Map<String, dynamic>?)?['text']
                    as String? ??
                '')
            .trim();

      case ProviderKind.openai:
      case ProviderKind.openRouter:
      case ProviderKind.lmStudio:
      case ProviderKind.openaiCompatible:
      case ProviderKind.customEndpoint:
        final res = await _dio.post<Map<String, dynamic>>(
          '$base/chat/completions',
          data: {
            'model': model.modelIdentifier,
            'messages': messagesPayload,
            'temperature': temperature,
          },
          options: Options(
            headers: {
              if (provider.apiKey.trim().isNotEmpty)
                'Authorization': 'Bearer ${provider.apiKey.trim()}',
            },
          ),
        );
        final choices = res.data?['choices'] as List<dynamic>? ?? const [];
        final first = choices.firstOrNull as Map<String, dynamic>?;
        final msg = first?['message'] as Map<String, dynamic>?;
        return (msg?['content'] as String? ?? '').trim();
    }
  }
}
