import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_types.dart';
import 'provider_request_templates.dart';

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

/// Universal template-driven HTTP gateway for verifying provider connections
/// and executing complete agentic interactions (OpenAI Responses API, Anthropic
/// Messages API, Google Gemini GenerateContent, Ollama Chat, OpenAI-Compatible,
/// and Custom Templates). Never fakes responses and never executes tools.
class ModelProviderGateway {
  ModelProviderGateway(this._dio);

  final Dio _dio;
  static const _uuid = Uuid();
  static const int _maxInspections = 30;
  final List<RequestInspectionRecord> _inspections = [];

  /// Most recent sanitized request/response traces for the Request Inspector.
  List<RequestInspectionRecord> get recentInspections =>
      List.unmodifiable(_inspections);

  void _recordInspection(RequestInspectionRecord rec) {
    _inspections.insert(0, rec);
    if (_inspections.length > _maxInspections) {
      _inspections.removeRange(_maxInspections, _inspections.length);
    }
  }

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

  /// Executes a provider-independent [AnticInteractionRequest] through the
  /// resolved [ProviderRequestTemplate], supporting both JSON and streaming
  /// protocols, normalizing text / reasoning / tool calls / usage / errors,
  /// and recording a sanitized trace for the Request Inspector.
  Future<AnticInteractionResponse> executeInteraction({
    required AnticInteractionRequest request,
    required ProviderConnection provider,
    ProviderRequestTemplateKind? templateOverride,
    void Function(AnticStreamEvent event)? onStreamEvent,
  }) async {
    final templateKind = templateOverride ?? provider.effectiveTemplate;
    final template = ProviderTemplateRegistry.resolve(templateKind);
    final prepared = ProviderTemplateRegistry.buildConfiguredRequest(
      request,
      provider,
      templateOverride: templateKind,
    );
    final startedAt = DateTime.now();
    final streamLog = <String>[];
    int? statusCode;

    try {
      if (request.stream) {
        final res = await _dio.request<ResponseBody>(
          prepared.url,
          data: prepared.body,
          queryParameters: prepared.queryParameters.isEmpty
              ? null
              : prepared.queryParameters,
          options: Options(
            method: prepared.method,
            headers: prepared.headers,
            responseType: ResponseType.stream,
          ),
        );
        statusCode = res.statusCode;
        final textBuf = StringBuffer();
        final reasoningBuf = StringBuffer();
        final toolCalls = <AnticToolCall>[];
        var finishReason = 'completed';

        final stream = res.data?.stream;
        if (stream != null) {
          var lineBuf = '';
          await for (final chunk in stream) {
            lineBuf += utf8.decode(chunk, allowMalformed: true);
            final lines = lineBuf.split('\n');
            lineBuf = lines.removeLast();
            for (final line in lines) {
              for (final ev in template.parseStreamLine(line)) {
                onStreamEvent?.call(ev);
                if (streamLog.length < 120) {
                  streamLog.add('${ev.type.name}: ${ev.text}');
                }
                switch (ev.type) {
                  case AnticStreamEventType.textDelta:
                    textBuf.write(ev.text);
                  case AnticStreamEventType.reasoningDelta:
                    reasoningBuf.write(ev.text);
                  case AnticStreamEventType.toolCall:
                    if (ev.toolCall != null) toolCalls.add(ev.toolCall!);
                  case AnticStreamEventType.done:
                    if (ev.finishReason != null) {
                      finishReason = ev.finishReason!;
                    }
                  case AnticStreamEventType.error:
                    throw Exception(ev.text);
                }
              }
            }
          }
        }

        final normalized = AnticInteractionResponse(
          text: textBuf.toString().trim(),
          reasoningText: reasoningBuf.toString().trim(),
          toolCalls: toolCalls,
          finishReason: finishReason,
        );
        _recordInspection(
          RequestInspectionRecord(
            id: _uuid.v4(),
            connectionName: provider.name,
            template: templateKind,
            method: prepared.method,
            sanitizedUrl: RequestInspectionRecord.sanitizeUrl(
              prepared.url,
              prepared.queryParameters,
            ),
            sanitizedHeaders: RequestInspectionRecord.sanitizeHeaders(
              prepared.headers,
            ),
            payload: prepared.body,
            streamEvents: streamLog,
            statusCode: statusCode,
            normalizedResponse: normalized,
            durationMs: DateTime.now().difference(startedAt).inMilliseconds,
            timestamp: startedAt,
          ),
        );
        return normalized;
      }

      final res = await _dio.request<Map<String, dynamic>>(
        prepared.url,
        data: prepared.body,
        queryParameters: prepared.queryParameters.isEmpty
            ? null
            : prepared.queryParameters,
        options: Options(method: prepared.method, headers: prepared.headers),
      );
      statusCode = res.statusCode;
      final normalized = template.parseResponse(res.data ?? const {});
      _recordInspection(
        RequestInspectionRecord(
          id: _uuid.v4(),
          connectionName: provider.name,
          template: templateKind,
          method: prepared.method,
          sanitizedUrl: RequestInspectionRecord.sanitizeUrl(
            prepared.url,
            prepared.queryParameters,
          ),
          sanitizedHeaders: RequestInspectionRecord.sanitizeHeaders(
            prepared.headers,
          ),
          payload: prepared.body,
          statusCode: statusCode,
          normalizedResponse: normalized,
          durationMs: DateTime.now().difference(startedAt).inMilliseconds,
          timestamp: startedAt,
        ),
      );
      return normalized;
    } on DioException catch (e) {
      statusCode = e.response?.statusCode;
      final msg = statusCode != null
          ? 'HTTP $statusCode from ${provider.name}: ${e.response?.data ?? e.message}'
          : 'Request to ${provider.name} failed (${e.type.name}): ${e.message}';
      _recordInspection(
        RequestInspectionRecord(
          id: _uuid.v4(),
          connectionName: provider.name,
          template: templateKind,
          method: prepared.method,
          sanitizedUrl: RequestInspectionRecord.sanitizeUrl(
            prepared.url,
            prepared.queryParameters,
          ),
          sanitizedHeaders: RequestInspectionRecord.sanitizeHeaders(
            prepared.headers,
          ),
          payload: prepared.body,
          streamEvents: streamLog,
          statusCode: statusCode,
          error: msg,
          durationMs: DateTime.now().difference(startedAt).inMilliseconds,
          timestamp: startedAt,
        ),
      );
      throw Exception(msg);
    } catch (e) {
      _recordInspection(
        RequestInspectionRecord(
          id: _uuid.v4(),
          connectionName: provider.name,
          template: templateKind,
          method: prepared.method,
          sanitizedUrl: RequestInspectionRecord.sanitizeUrl(
            prepared.url,
            prepared.queryParameters,
          ),
          sanitizedHeaders: RequestInspectionRecord.sanitizeHeaders(
            prepared.headers,
          ),
          payload: prepared.body,
          streamEvents: streamLog,
          statusCode: statusCode,
          error: '$e',
          durationMs: DateTime.now().difference(startedAt).inMilliseconds,
          timestamp: startedAt,
        ),
      );
      rethrow;
    }
  }

  /// Sends a direct Model Playground completion using the unified template engine.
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
        'at "${model.localPath}". Assign a compatible local inference engine in '
        'Model Details (i icon) to run inference.',
      );
    }
    if (provider == null) {
      throw Exception(
        'No Provider Connection linked to "${model.name}". Configure one in Models → Cloud or Model Details.',
      );
    }

    final response = await executeInteraction(
      provider: provider,
      request: AnticInteractionRequest(
        modelIdentifier: model.modelIdentifier,
        systemInstructions: systemPrompt,
        temperature: temperature,
        messages: [
          for (final m in history)
            m.role == 'assistant'
                ? AnticInteractionMessage.agent(m.content)
                : AnticInteractionMessage.human(m.content),
        ],
      ),
    );
    return response.text;
  }
}
