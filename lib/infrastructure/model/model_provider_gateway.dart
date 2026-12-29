import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_types.dart';
import '../../domain/model/universal_connector.dart';
import '../../domain/usage/usage_entities.dart';
import '../network/web_stream_client.dart';
import 'provider_request_templates.dart';
import 'universal_connector_engine.dart';

class ConnectorDiagnosticResult {
  const ConnectorDiagnosticResult({
    required this.method,
    required this.sanitizedUrl,
    required this.sanitizedHeaders,
    required this.requestBody,
    this.statusCode,
    this.rawResponse = '',
    this.parsedResponse,
    this.streamEvents = const [],
    this.error,
    required this.durationMs,
  });

  final String method;
  final String sanitizedUrl;
  final Map<String, String> sanitizedHeaders;
  final Map<String, dynamic> requestBody;
  final int? statusCode;
  final String rawResponse;
  final AnticInteractionResponse? parsedResponse;
  final List<String> streamEvents;
  final String? error;
  final int durationMs;
}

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

typedef ProviderProxyResolver =
    Future<({ProviderConnection provider, Map<String, String> extraHeaders})>
        Function(ProviderConnection provider);

/// Universal template-driven HTTP gateway for verifying provider connections
/// and executing complete agentic interactions (OpenAI Responses API, Anthropic
/// Messages API, Google Gemini GenerateContent, Ollama Chat, OpenAI-Compatible,
/// and Custom Templates). Never fakes responses and never executes tools.
class ModelProviderGateway {
  ModelProviderGateway(this._dio, {this.proxyResolver});

  /// Returns `true` when [error] is a transient client-side transport drop
  /// (e.g. browser Wi-Fi/Cloudflare disconnect `TypeError: network error`,
  /// `Failed to fetch`, `XMLHttpRequest`, socket drop) rather than a real
  /// upstream model/provider error. Transient client drops must NEVER be
  /// persisted as `role: 'error'` into the shared Host workspace DB.
  static bool isTransientClientTransportError(Object error) {
    final msg = error.toString().toLowerCase();
    if (msg.contains('simulated mid-stream') ||
        msg.contains('http 4') ||
        msg.contains('http 5') ||
        msg.contains('unauthorized') ||
        msg.contains('api key') ||
        msg.contains('model not found')) {
      return false;
    }
    return msg.contains('typeerror: network error') ||
        msg.contains('failed to fetch') ||
        msg.contains('load failed') ||
        msg.contains('networkerror') ||
        msg.contains('xmlhttprequest') ||
        msg.contains('socketexception') ||
        msg.contains('connection closed before full') ||
        msg.contains('connection errored') ||
        msg.contains('connection reset by peer') ||
        msg.contains('broken pipe') ||
        msg.contains('err_network') ||
        msg.contains('err_internet_disconnected');
  }

  final Dio _dio;
  final ProviderProxyResolver? proxyResolver;

  Future<({ProviderConnection provider, Map<String, String> extraHeaders})>
      _resolveProvider(ProviderConnection p) async {
    final resolver = proxyResolver;
    if (resolver == null) {
      return (provider: p, extraHeaders: const <String, String>{});
    }
    try {
      return await resolver(p);
    } catch (_) {
      return (provider: p, extraHeaders: const <String, String>{});
    }
  }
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

  Future<ProviderVerifyResult> verifyConnection(ProviderConnection raw) async {
    final resolved = await _resolveProvider(raw);
    final p = resolved.provider;
    final proxyHeaders = resolved.extraHeaders;
    final base = p.endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    if (base.isEmpty) {
      return const ProviderVerifyResult(
        ok: false,
        message: 'Enter a provider endpoint URL.',
      );
    }
    // ── Universal Connector path (purely configuration-driven discovery) ──
    final connectorDef = UniversalConnectorDefinition.tryParse(
      p.templateConfigJson,
    );
    if (connectorDef != null) {
      if (connectorDef.modelsDiscoveryPath.trim().isEmpty) {
        return const ProviderVerifyResult(
          ok: true,
          message:
              'Connector saved. No model discovery endpoint configured — register model IDs manually in Models.',
        );
      }
      try {
        final dPath = connectorDef.modelsDiscoveryPath.trim();
        final url = dPath.startsWith('http://') || dPath.startsWith('https://')
            ? dPath
            : '$base${dPath.startsWith('/') ? dPath : '/$dPath'}';
        final headers = <String, String>{
          ...connectorDef.headers,
          ...proxyHeaders,
        };
        final query = <String, dynamic>{...connectorDef.queryParams};
        final key = p.apiKey.trim();
        if (key.isNotEmpty) {
          switch (connectorDef.authPlacement) {
            case AuthPlacement.bearerHeader:
              headers[connectorDef.authFieldName.isEmpty
                      ? 'Authorization'
                      : connectorDef.authFieldName] =
                  'Bearer $key';
            case AuthPlacement.customHeader:
              headers[connectorDef.authFieldName.isEmpty
                      ? 'x-api-key'
                      : connectorDef.authFieldName] =
                  key;
            case AuthPlacement.queryParam:
              query[connectorDef.authFieldName.isEmpty
                      ? 'key'
                      : connectorDef.authFieldName] =
                  key;
            case AuthPlacement.none:
              break;
          }
        }
        final res = await _dio.get<dynamic>(
          url,
          queryParameters: query.isEmpty ? null : query,
          options: Options(headers: headers),
        );
        final discovered = UniversalConnectorEngine.extractDiscoveredModels(
          res.data,
          connectorDef,
        );
        return ProviderVerifyResult(
          ok: true,
          message:
              'Connected to ${p.name} (${discovered.length} model(s) discovered).',
          discoveredModels: discovered,
        );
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

    if (p.kind.requiresApiKey && p.apiKey.trim().isEmpty) {
      return ProviderVerifyResult(
        ok: false,
        message: '${p.kind.label} requires an API key.',
      );
    }

    try {
      switch (p.kind) {
        case ProviderKind.ollama:
          final res = await _dio.get<Map<String, dynamic>>(
            '$base/api/tags',
            options: proxyHeaders.isEmpty
                ? null
                : Options(headers: proxyHeaders),
          );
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
                ...proxyHeaders,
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
            options: proxyHeaders.isEmpty
                ? null
                : Options(headers: proxyHeaders),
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

        case ProviderKind.comfyUi:
          await _dio.get<dynamic>(
            '$base/system_stats',
            options: proxyHeaders.isEmpty
                ? null
                : Options(headers: proxyHeaders),
          );
          return ProviderVerifyResult(
            ok: true,
            message: 'Connected to ComfyUI at $base.',
          );

        case ProviderKind.anticManagedRuntime:
          final res = await _dio.get<Map<String, dynamic>>(
            '$base/health',
            options: proxyHeaders.isEmpty
                ? null
                : Options(headers: proxyHeaders),
          );
          final ok = res.data?['ok'] == true;
          return ProviderVerifyResult(
            ok: ok,
            message: ok
                ? 'ANTIC Managed Runtime healthy (${res.data?['device'] ?? 'local'}).'
                : 'ANTIC Managed Runtime is not running.',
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
                ...proxyHeaders,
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
    CancelToken? cancelToken,
    void Function(AnticStreamEvent event)? onStreamEvent,
  }) async {
    final resolved = await _resolveProvider(provider);
    final effectiveProvider = resolved.provider;
    final proxyHeaders = resolved.extraHeaders;
    final connectorDef = UniversalConnectorDefinition.tryParse(
      effectiveProvider.templateConfigJson,
    );
    final templateKind = templateOverride ?? effectiveProvider.effectiveTemplate;
    final template = ProviderTemplateRegistry.resolve(templateKind);
    final prepared = connectorDef != null
        ? UniversalConnectorEngine.buildRequest(
            request: request,
            connection: effectiveProvider,
            def: connectorDef,
          )
        : ProviderTemplateRegistry.buildConfiguredRequest(
            request,
            effectiveProvider,
            templateOverride: templateKind,
          );
    final effectiveHeaders = <String, String>{
      ...prepared.headers,
      ...proxyHeaders,
    };
    final shouldStream = connectorDef != null
        ? (request.stream &&
              connectorDef.supportsStreaming &&
              connectorDef.streamFormat != ConnectorStreamFormat.none)
        : request.stream;
    final startedAt = DateTime.now();
    final streamLog = <String>[];
    int? statusCode;

    try {
      if (shouldStream) {
        Stream<List<int>>? stream;
        double? streamHeaderCostUsd;
        if (kIsWeb) {
          // Retry once on transient initial browser fetch network drops
          // (e.g. stale HTTP/2 connection reset before any response headers).
          WebFetchStreamResponse webRes;
          try {
            webRes = await openWebFetchStream(
              method: prepared.method,
              url: prepared.url,
              headers: effectiveHeaders,
              queryParameters: prepared.queryParameters,
              body: prepared.body,
              cancelToken: cancelToken,
            );
          } catch (firstErr) {
            final msg = firstErr.toString().toLowerCase();
            final isTransientFetchDrop =
                cancelToken?.isCancelled != true &&
                (msg.contains('network error') ||
                    msg.contains('failed to fetch'));
            if (!isTransientFetchDrop) rethrow;
            await Future<void>.delayed(const Duration(milliseconds: 350));
            webRes = await openWebFetchStream(
              method: prepared.method,
              url: prepared.url,
              headers: effectiveHeaders,
              queryParameters: prepared.queryParameters,
              body: prepared.body,
              cancelToken: cancelToken,
            );
          }
          statusCode = webRes.statusCode;
          stream = webRes.stream;
        } else {
          final res = await _dio.request<ResponseBody>(
            prepared.url,
            data: prepared.body,
            cancelToken: cancelToken,
            queryParameters: prepared.queryParameters.isEmpty
                ? null
                : prepared.queryParameters,
            options: Options(
              method: prepared.method,
              headers: effectiveHeaders,
              responseType: ResponseType.stream,
              receiveTimeout: const Duration(minutes: 5),
              sendTimeout: const Duration(minutes: 2),
            ),
          );
          statusCode = res.statusCode;
          stream = res.data?.stream;
          final headerCost = _extractHeaderCostUsd(res.headers);
          if (headerCost != null) {
            streamHeaderCostUsd = headerCost;
          }
        }
        final textBuf = StringBuffer();
        final reasoningBuf = StringBuffer();
        final toolCalls = <AnticToolCall>[];
        final generatedImages = <AnticGeneratedImage>[];
        var streamUsage = streamHeaderCostUsd != null
            ? AnticTokenUsage(
                providerReported: true,
                providerReportedCostUsd: streamHeaderCostUsd,
              )
            : const AnticTokenUsage();
        var finishReason = 'completed';

        if (stream != null) {
          // Per-request accumulator for Anthropic streaming `tool_use` blocks
          // (`content_block_start` sends `input: {}`, arguments stream via
          // `input_json_delta` until `content_block_stop`).
          final isAnthropicStream =
              connectorDef == null &&
              template.kind == ProviderRequestTemplateKind.anthropicMessages;
          String? activeAnthropicToolId;
          String? activeAnthropicToolName;
          final activeAnthropicToolJson = StringBuffer();

          void handleStreamLine(String line) {
            if (isAnthropicStream) {
              final t = line.trim();
              if (t.startsWith('data:')) {
                try {
                  final map = jsonDecode(t.substring(5).trim());
                  if (map is Map<String, dynamic>) {
                    final evType = map['type']?.toString() ?? '';
                    if (evType == 'content_block_start') {
                      final cb = map['content_block'] as Map<String, dynamic>?;
                      if (cb?['type'] == 'tool_use') {
                        activeAnthropicToolId =
                            cb?['id']?.toString() ??
                            'anthropic_call_${DateTime.now().microsecondsSinceEpoch}';
                        activeAnthropicToolName = cb?['name']?.toString() ?? '';
                        activeAnthropicToolJson.clear();
                      }
                    } else if (evType == 'content_block_delta' &&
                        activeAnthropicToolName != null) {
                      final delta = map['delta'] as Map<String, dynamic>?;
                      if (delta?['type'] == 'input_json_delta' &&
                          delta?['partial_json'] != null) {
                        activeAnthropicToolJson.write(
                          delta!['partial_json'].toString(),
                        );
                      }
                    } else if (evType == 'content_block_stop' &&
                        activeAnthropicToolName != null &&
                        activeAnthropicToolName!.isNotEmpty) {
                      Map<String, dynamic> args = const {};
                      final rawJson = activeAnthropicToolJson.toString().trim();
                      if (rawJson.isNotEmpty) {
                        try {
                          final decoded = jsonDecode(rawJson);
                          if (decoded is Map<String, dynamic>) args = decoded;
                        } catch (_) {}
                      }
                      final call = AnticToolCall(
                        id: activeAnthropicToolId ??
                            'anthropic_call_${DateTime.now().microsecondsSinceEpoch}',
                        name: activeAnthropicToolName!,
                        arguments: args,
                      );
                      final ev = AnticStreamEvent(
                        type: AnticStreamEventType.toolCall,
                        toolCall: call,
                      );
                      onStreamEvent?.call(ev);
                      toolCalls.add(call);
                      activeAnthropicToolId = null;
                      activeAnthropicToolName = null;
                      activeAnthropicToolJson.clear();
                    }
                  }
                } catch (_) {}
              }
            }
            final events = connectorDef != null
                ? UniversalConnectorEngine.parseStreamLine(line, connectorDef)
                : template.parseStreamLine(line);
            for (final ev in events) {
              onStreamEvent?.call(ev);
              if (streamLog.length < 120) {
                streamLog.add('${ev.type.name}: ${ev.text}');
              }
              switch (ev.type) {
                case AnticStreamEventType.textDelta:
                  textBuf.write(ev.text);
                case AnticStreamEventType.reasoningDelta:
                  reasoningBuf.write(ev.text);
                case AnticStreamEventType.reasoningReset:
                  reasoningBuf.clear();
                case AnticStreamEventType.toolCall:
                  if (ev.toolCall != null) toolCalls.add(ev.toolCall!);
                case AnticStreamEventType.mediaGenerating:
                  break;
                case AnticStreamEventType.mediaGenerated:
                  if (ev.mediaImage != null) {
                    generatedImages.add(ev.mediaImage!);
                  }
                case AnticStreamEventType.usage:
                  if (ev.usage != null) {
                    streamUsage = streamUsage.merge(ev.usage!);
                  }
                case AnticStreamEventType.done:
                  if (ev.finishReason != null) {
                    finishReason = ev.finishReason!;
                  }
                case AnticStreamEventType.error:
                  throw Exception(ev.text);
              }
            }
          }

          final lineBuf = StringBuffer();
          final decodedStream = const Utf8Decoder(
            allowMalformed: true,
          ).bind(stream);
          final streamDone = Completer<void>();
          late final StreamSubscription<String> sub;
          sub = decodedStream.listen(
            (textChunk) {
              if (cancelToken?.isCancelled == true) {
                unawaited(sub.cancel());
                if (!streamDone.isCompleted) {
                  streamDone.completeError(
                    DioException.requestCancelled(
                      requestOptions: RequestOptions(path: prepared.url),
                      reason: cancelToken!.cancelError ?? 'Cancelled',
                    ),
                  );
                }
                return;
              }
              try {
                // O(N) incremental newline scan — avoids O(M^2) string copying
                // when multi-MB base64 partial images arrive across hundreds of chunks.
                var start = 0;
                while (true) {
                  final nl = textChunk.indexOf('\n', start);
                  if (nl == -1) {
                    if (start < textChunk.length) {
                      lineBuf.write(
                        start == 0 ? textChunk : textChunk.substring(start),
                      );
                    }
                    break;
                  }
                  final piece = textChunk.substring(start, nl);
                  if (lineBuf.isEmpty) {
                    handleStreamLine(piece);
                  } else {
                    lineBuf.write(piece);
                    handleStreamLine(lineBuf.toString());
                    lineBuf.clear();
                  }
                  start = nl + 1;
                }
              } catch (e, st) {
                unawaited(sub.cancel());
                if (!streamDone.isCompleted) {
                  streamDone.completeError(e, st);
                }
              }
            },
            onError: (Object e, StackTrace st) {
              if (!streamDone.isCompleted) {
                streamDone.completeError(e, st);
              }
            },
            onDone: () {
              if (!streamDone.isCompleted) {
                streamDone.complete();
              }
            },
            cancelOnError: true,
          );
          if (cancelToken != null) {
            unawaited(
              cancelToken.whenCancel.then((err) {
                unawaited(sub.cancel());
                if (!streamDone.isCompleted) {
                  streamDone.completeError(
                    DioException.requestCancelled(
                      requestOptions: RequestOptions(path: prepared.url),
                      reason: err,
                    ),
                  );
                }
              }),
            );
          }
          await streamDone.future;
          // Preserve cancellation semantics on Web where AbortError closes the
          // stream without throwing.
          if (cancelToken?.isCancelled == true) {
            throw DioException.requestCancelled(
              requestOptions: RequestOptions(path: prepared.url),
              reason: cancelToken!.cancelError ?? 'Cancelled',
            );
          }
          // Flush any trailing line without a final newline.
          if (lineBuf.isNotEmpty) {
            handleStreamLine(lineBuf.toString());
            lineBuf.clear();
          }
        }

        final finalStreamUsage = generatedImages.isNotEmpty
            ? streamUsage.merge(
                AnticTokenUsage(imageCount: generatedImages.length),
              )
            : streamUsage;
        final normalized = AnticInteractionResponse(
          text: textBuf.toString().trim(),
          reasoningText: reasoningBuf.toString().trim(),
          toolCalls: toolCalls,
          generatedImages: generatedImages,
          finishReason: finishReason,
          usage: finalStreamUsage,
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
        cancelToken: cancelToken,
        queryParameters: prepared.queryParameters.isEmpty
            ? null
            : prepared.queryParameters,
        options: Options(
          method: prepared.method,
          headers: effectiveHeaders,
          receiveTimeout: const Duration(minutes: 5),
          sendTimeout: kIsWeb ? null : const Duration(minutes: 2),
        ),
      );
      statusCode = res.statusCode;
      final parsedResp = connectorDef != null
          ? UniversalConnectorEngine.parseResponse(
              res.data ?? const {},
              connectorDef,
            )
          : template.parseResponse(res.data ?? const {});
      final headerCost = _extractHeaderCostUsd(res.headers);
      final normalized = (headerCost != null &&
              parsedResp.usage.providerReportedCostUsd == null)
          ? AnticInteractionResponse(
              text: parsedResp.text,
              reasoningText: parsedResp.reasoningText,
              toolCalls: parsedResp.toolCalls,
              generatedImages: parsedResp.generatedImages,
              structuredOutput: parsedResp.structuredOutput,
              finishReason: parsedResp.finishReason,
              usage: parsedResp.usage.merge(
                AnticTokenUsage(
                  providerReported: true,
                  providerReportedCostUsd: headerCost,
                ),
              ),
              rawProviderMetadata: parsedResp.rawProviderMetadata,
            )
          : parsedResp;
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

  static double? _extractHeaderCostUsd(Headers? headers) {
    if (headers == null) return null;
    for (final name in const [
      'x-litellm-response-cost',
      'x-cost-usd',
      'x-billing-cost',
      'x-response-cost',
      'x-openai-cost',
    ]) {
      final raw = headers.value(name)?.trim();
      if (raw != null && raw.isNotEmpty) {
        final v = double.tryParse(raw);
        if (v != null && v >= 0) return v;
      }
    }
    return null;
  }

  static bool _isLocalOrPrivateEndpoint(String url) {
    final trimmed = url.trim().toLowerCase();
    if (trimmed.isEmpty) return true;
    final host = Uri.tryParse(trimmed)?.host.toLowerCase() ?? '';
    if (host.isEmpty ||
        host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host == '0.0.0.0' ||
        host.endsWith('.local') ||
        host.startsWith('10.') ||
        host.startsWith('192.168.')) {
      return true;
    }
    final m172 = RegExp(r'^172\.(\d+)\.').firstMatch(host);
    if (m172 != null) {
      final second = int.tryParse(m172.group(1)!) ?? 0;
      if (second >= 16 && second <= 31) return true;
    }
    return false;
  }

  /// Queries a connected third-party provider's REAL billing / credits API
  /// directly from the provider's servers (OpenRouter `/credits`, DeepSeek
  /// `/user/balance`, OpenAI `/organization/costs`, Anthropic
  /// `/organizations/cost_report`) instead of guessing costs locally.
  Future<ProviderBillingSnapshot> fetchProviderBilling(
    ProviderConnection raw,
  ) async {
    final now = DateTime.now();
    final isLocalKind =
        raw.kind == ProviderKind.ollama ||
        raw.kind == ProviderKind.lmStudio ||
        raw.kind == ProviderKind.comfyUi ||
        raw.kind == ProviderKind.anticManagedRuntime;
    if (isLocalKind || _isLocalOrPrivateEndpoint(raw.endpointUrl)) {
      return ProviderBillingSnapshot(
        providerId: raw.id,
        providerName: raw.name,
        providerKind: raw.kind.wireName,
        endpointUrl: raw.endpointUrl,
        syncedAt: now,
        billingSource: 'Self-Hosted / Free',
        isSelfHostedFree: true,
        statusMessage: 'Local or self-hosted endpoint (\$0.00).',
      );
    }

    final resolved = await _resolveProvider(raw);
    final p = resolved.provider;
    final proxyHeaders = resolved.extraHeaders;
    final base = p.endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    final key = p.apiKey.trim();
    final lowerBase = base.toLowerCase();
    final lowerName = p.name.toLowerCase();

    try {
      // 1. OpenRouter: GET /credits returns live total_credits + total_usage in USD
      if (p.kind == ProviderKind.openRouter ||
          lowerBase.contains('openrouter.ai')) {
        final res = await _dio.get<Map<String, dynamic>>(
          '$base/credits',
          options: Options(
            headers: {
              ...proxyHeaders,
              if (key.isNotEmpty) 'Authorization': 'Bearer $key',
            },
            receiveTimeout: const Duration(seconds: 15),
          ),
        );
        final data =
            (res.data?['data'] as Map<String, dynamic>?) ??
            res.data ??
            const <String, dynamic>{};
        final totalCredits = (data['total_credits'] as num?)?.toDouble();
        final totalUsage = (data['total_usage'] as num?)?.toDouble();
        final remaining = (totalCredits != null && totalUsage != null)
            ? (totalCredits - totalUsage).clamp(0.0, double.infinity)
            : null;
        return ProviderBillingSnapshot(
          providerId: raw.id,
          providerName: raw.name,
          providerKind: raw.kind.wireName,
          endpointUrl: raw.endpointUrl,
          syncedAt: now,
          billingSource: 'OpenRouter Credits API',
          accountCreditsUsd: totalCredits,
          accountSpendUsd: totalUsage,
          accountRemainingUsd: remaining,
          statusMessage: 'Live credits & usage synced from OpenRouter.',
        );
      }

      // 2. DeepSeek: GET /user/balance returns exact live account balance
      if (lowerBase.contains('deepseek') || lowerName.contains('deepseek')) {
        final res = await _dio.get<Map<String, dynamic>>(
          '$base/user/balance',
          options: Options(
            headers: {
              ...proxyHeaders,
              if (key.isNotEmpty) 'Authorization': 'Bearer $key',
            },
            receiveTimeout: const Duration(seconds: 15),
          ),
        );
        final infos = (res.data?['balance_infos'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
        final primary = infos.firstOrNull;
        final totalBal = primary == null
            ? null
            : double.tryParse(primary['total_balance']?.toString() ?? '');
        final currency = primary?['currency']?.toString().trim().isNotEmpty == true
            ? primary!['currency'].toString().trim()
            : 'USD';
        return ProviderBillingSnapshot(
          providerId: raw.id,
          providerName: raw.name,
          providerKind: raw.kind.wireName,
          endpointUrl: raw.endpointUrl,
          syncedAt: now,
          billingSource: 'DeepSeek Balance API',
          accountRemainingUsd: totalBal,
          currency: currency,
          statusMessage: totalBal != null
              ? 'Live balance synced from DeepSeek ($currency ${totalBal.toStringAsFixed(2)}).'
              : 'Connected to DeepSeek; no balance data returned.',
        );
      }

      // 3. OpenAI: GET /organization/costs (works with Org Admin API keys)
      if (p.kind == ProviderKind.openai || lowerBase.contains('api.openai.com')) {
        final monthStart = DateTime.utc(now.year, now.month, 1);
        final startSec = monthStart.millisecondsSinceEpoch ~/ 1000;
        try {
          final res = await _dio.get<Map<String, dynamic>>(
            '$base/organization/costs',
            queryParameters: {'start_time': startSec, 'limit': 31},
            options: Options(
              headers: {
                ...proxyHeaders,
                if (key.isNotEmpty) 'Authorization': 'Bearer $key',
              },
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          var sumUsd = 0.0;
          final buckets = res.data?['data'] as List<dynamic>? ?? const [];
          for (final b in buckets.whereType<Map<String, dynamic>>()) {
            for (final item in (b['results'] as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>()) {
              final amt = item['amount'];
              if (amt is Map) {
                sumUsd += (amt['value'] as num?)?.toDouble() ?? 0.0;
              }
            }
          }
          return ProviderBillingSnapshot(
            providerId: raw.id,
            providerName: raw.name,
            providerKind: raw.kind.wireName,
            endpointUrl: raw.endpointUrl,
            syncedAt: now,
            billingSource: 'OpenAI Org Costs API',
            accountSpendUsd: sumUsd,
            statusMessage: 'Live monthly spend synced from OpenAI.',
          );
        } on DioException catch (e) {
          final code = e.response?.statusCode;
          return ProviderBillingSnapshot(
            providerId: raw.id,
            providerName: raw.name,
            providerKind: raw.kind.wireName,
            endpointUrl: raw.endpointUrl,
            syncedAt: now,
            billingSource: 'OpenAI Usage Tokens',
            statusMessage: (code == 401 || code == 403)
                ? 'Per-request tokens tracked; OpenAI org billing API requires an Admin key.'
                : 'OpenAI billing sync unavailable (HTTP ${code ?? e.type.name}).',
          );
        }
      }

      // 4. Anthropic: GET /organizations/cost_report (works with Admin API keys)
      if (p.kind == ProviderKind.anthropic ||
          lowerBase.contains('api.anthropic.com')) {
        final monthStart = DateTime.utc(now.year, now.month, 1).toIso8601String();
        try {
          final res = await _dio.get<Map<String, dynamic>>(
            '$base/organizations/cost_report',
            queryParameters: {'starting_at': monthStart},
            options: Options(
              headers: {
                ...proxyHeaders,
                if (key.isNotEmpty) 'x-api-key': key,
                'anthropic-version': '2023-06-01',
              },
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          var sumUsd = 0.0;
          final buckets = res.data?['data'] as List<dynamic>? ?? const [];
          for (final b in buckets.whereType<Map<String, dynamic>>()) {
            for (final item in (b['results'] as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>()) {
              final amt = double.tryParse(item['amount']?.toString() ?? '');
              if (amt != null) sumUsd += amt / 100.0; // Anthropic reports cents
            }
          }
          return ProviderBillingSnapshot(
            providerId: raw.id,
            providerName: raw.name,
            providerKind: raw.kind.wireName,
            endpointUrl: raw.endpointUrl,
            syncedAt: now,
            billingSource: 'Anthropic Cost Report API',
            accountSpendUsd: sumUsd,
            statusMessage: 'Live monthly spend synced from Anthropic.',
          );
        } on DioException catch (e) {
          final code = e.response?.statusCode;
          return ProviderBillingSnapshot(
            providerId: raw.id,
            providerName: raw.name,
            providerKind: raw.kind.wireName,
            endpointUrl: raw.endpointUrl,
            syncedAt: now,
            billingSource: 'Anthropic Usage Tokens',
            statusMessage: (code == 401 || code == 403)
                ? 'Per-request tokens tracked; Anthropic cost report API requires an Admin key.'
                : 'Anthropic billing sync unavailable (HTTP ${code ?? e.type.name}).',
          );
        }
      }

      // 5. Gemini / Custom cloud endpoints without a public billing balance API
      return ProviderBillingSnapshot(
        providerId: raw.id,
        providerName: raw.name,
        providerKind: raw.kind.wireName,
        endpointUrl: raw.endpointUrl,
        syncedAt: now,
        billingSource: 'Provider Per-Request Usage',
        statusMessage: p.kind == ProviderKind.googleGemini
            ? 'Gemini API reports exact tokens per request; billing lives in Google Cloud Billing.'
            : 'Tracks provider-reported cost/tokens per request (no balance endpoint).',
      );
    } catch (e) {
      return ProviderBillingSnapshot(
        providerId: raw.id,
        providerName: raw.name,
        providerKind: raw.kind.wireName,
        endpointUrl: raw.endpointUrl,
        syncedAt: now,
        billingSource: 'Provider Sync Error',
        statusMessage: 'Could not sync billing: ${e.toString().replaceFirst('Exception: ', '')}',
      );
    }
  }

  /// Pulls live provider-published per-token pricing directly from OpenRouter's
  /// live `/models` catalog (or a custom catalog URL / connected OpenRouter host)
  /// so ANTIC never relies on stale hardcoded rates.
  Future<List<ModelPricingRate>> fetchLiveModelPricingCatalog({
    ProviderConnection? openRouterProvider,
    String? catalogUrlOverride,
  }) async {
    final now = DateTime.now();
    final url = (catalogUrlOverride != null && catalogUrlOverride.trim().isNotEmpty)
        ? catalogUrlOverride.trim()
        : (openRouterProvider != null
              ? '${openRouterProvider.endpointUrl.trim().replaceAll(RegExp(r'/$'), '')}/models'
              : 'https://openrouter.ai/api/v1/models');
    final headers = <String, String>{};
    if (openRouterProvider != null && openRouterProvider.apiKey.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${openRouterProvider.apiKey.trim()}';
    }
    final res = await _dio.get<Map<String, dynamic>>(
      url,
      options: Options(
        headers: headers.isEmpty ? null : headers,
        receiveTimeout: const Duration(seconds: 20),
      ),
    );
    final list = res.data?['data'] as List<dynamic>? ?? const [];
    final out = <ModelPricingRate>[];
    for (final entry in list.whereType<Map<String, dynamic>>()) {
      final rawId = entry['id']?.toString().trim() ?? '';
      final pricing = entry['pricing'];
      if (rawId.isEmpty || pricing is! Map) continue;
      final promptPerTok = double.tryParse(pricing['prompt']?.toString() ?? '');
      final compPerTok =
          double.tryParse(pricing['completion']?.toString() ?? '');
      if (promptPerTok == null || compPerTok == null) continue;
      if (promptPerTok < 0 || compPerTok < 0) continue;
      final cacheReadPerTok = double.tryParse(
        pricing['input_cache_read']?.toString() ?? '',
      );
      final inPer1M = promptPerTok * 1000000.0;
      final outPer1M = compPerTok * 1000000.0;
      final cachePer1M = (cacheReadPerTok != null && cacheReadPerTok >= 0)
          ? cacheReadPerTok * 1000000.0
          : 0.0;

      // Save exact OpenRouter ID rate
      out.add(
        ModelPricingRate(
          id: 'live-sync-openrouter-$rawId',
          providerKind: 'openrouter',
          modelPattern: rawId,
          inputPer1MTokensUsd: inPer1M,
          outputPer1MTokensUsd: outPer1M,
          cachedInputPer1MTokensUsd: cachePer1M,
          effectiveFrom: now,
          notes: 'Live pricing synced from provider catalog ($rawId)',
          updatedAt: now,
        ),
      );
      // Also map canonical vendor prefix (openai/*, anthropic/*, google/*, deepseek/*)
      final slash = rawId.indexOf('/');
      if (slash > 0) {
        final vendor = rawId.substring(0, slash).toLowerCase();
        final modelSlug = rawId.substring(slash + 1);
        final mappedKind = switch (vendor) {
          'openai' => 'openai',
          'anthropic' => 'anthropic',
          'google' => 'google_gemini',
          'deepseek' => 'openai_compatible',
          _ => null,
        };
        if (mappedKind != null && modelSlug.isNotEmpty) {
          out.add(
            ModelPricingRate(
              id: 'live-sync-$mappedKind-$modelSlug',
              providerKind: mappedKind,
              modelPattern: modelSlug,
              inputPer1MTokensUsd: inPer1M,
              outputPer1MTokensUsd: outPer1M,
              cachedInputPer1MTokensUsd: cachePer1M,
              effectiveFrom: now,
              notes: 'Live pricing synced from provider catalog ($rawId)',
              updatedAt: now,
            ),
          );
        }
      }
    }
    return out;
  }

  /// Executes a live diagnostic request against [connection] + [def] and
  /// returns full sanitized request/response details (never exposing API keys).
  Future<ConnectorDiagnosticResult> runConnectorTest({
    required ProviderConnection connection,
    required UniversalConnectorDefinition def,
    required String modelIdentifier,
    String prompt = 'Reply with OK.',
    bool stream = false,
  }) async {
    final req = AnticInteractionRequest(
      modelIdentifier: modelIdentifier,
      messages: [AnticInteractionMessage.human(prompt)],
      temperature: 0.2,
      maxTokens: 64,
      stream: stream,
    );
    final resolved = await _resolveProvider(connection);
    final effectiveConn = resolved.provider;
    final proxyHeaders = resolved.extraHeaders;
    final prepared = UniversalConnectorEngine.buildRequest(
      request: req,
      connection: effectiveConn,
      def: def,
    );
    final effectiveHeaders = <String, String>{
      ...prepared.headers,
      ...proxyHeaders,
    };
    final sanitizedUrl = RequestInspectionRecord.sanitizeUrl(
      prepared.url,
      prepared.queryParameters,
    );
    final sanitizedHeaders = RequestInspectionRecord.sanitizeHeaders(
      prepared.headers,
    );
    final sw = Stopwatch()..start();
    final streamLog = <String>[];

    try {
      final useStream =
          stream &&
          def.supportsStreaming &&
          def.streamFormat != ConnectorStreamFormat.none;
      if (useStream) {
        final res = await _dio.request<ResponseBody>(
          prepared.url,
          data: prepared.body,
          queryParameters: prepared.queryParameters.isEmpty
              ? null
              : prepared.queryParameters,
          options: Options(
            method: prepared.method,
            headers: effectiveHeaders,
            responseType: ResponseType.stream,
            receiveTimeout: const Duration(minutes: 2),
          ),
        );
        final rawBuf = StringBuffer();
        final textBuf = StringBuffer();
        var lineBuf = '';
        final bodyStream = res.data?.stream;
        if (bodyStream != null) {
          await for (final chunk in bodyStream) {
            final s = utf8.decode(chunk, allowMalformed: true);
            rawBuf.write(s);
            lineBuf += s;
            final lines = lineBuf.split('\n');
            lineBuf = lines.removeLast();
            for (final line in lines) {
              for (final ev in UniversalConnectorEngine.parseStreamLine(
                line,
                def,
              )) {
                streamLog.add('${ev.type.name}: ${ev.text}');
                if (ev.type == AnticStreamEventType.textDelta) {
                  textBuf.write(ev.text);
                }
              }
            }
          }
          if (lineBuf.trim().isNotEmpty) {
            for (final ev in UniversalConnectorEngine.parseStreamLine(
              lineBuf,
              def,
            )) {
              streamLog.add('${ev.type.name}: ${ev.text}');
              if (ev.type == AnticStreamEventType.textDelta) {
                textBuf.write(ev.text);
              }
            }
          }
        }
        sw.stop();
        return ConnectorDiagnosticResult(
          method: prepared.method,
          sanitizedUrl: sanitizedUrl,
          sanitizedHeaders: sanitizedHeaders,
          requestBody: prepared.body,
          statusCode: res.statusCode,
          rawResponse: rawBuf.toString(),
          parsedResponse: AnticInteractionResponse(
            text: textBuf.toString().trim(),
          ),
          streamEvents: streamLog,
          durationMs: sw.elapsedMilliseconds,
        );
      }

      final res = await _dio.request<dynamic>(
        prepared.url,
        data: prepared.body,
        queryParameters: prepared.queryParameters.isEmpty
            ? null
            : prepared.queryParameters,
        options: Options(
          method: prepared.method,
          headers: effectiveHeaders,
          receiveTimeout: const Duration(minutes: 2),
        ),
      );
      sw.stop();
      final rawStr = res.data is Map || res.data is List
          ? const JsonEncoder.withIndent('  ').convert(res.data)
          : '${res.data}';
      final parsed = res.data is Map<String, dynamic>
          ? UniversalConnectorEngine.parseResponse(
              res.data as Map<String, dynamic>,
              def,
            )
          : AnticInteractionResponse(text: rawStr);
      return ConnectorDiagnosticResult(
        method: prepared.method,
        sanitizedUrl: sanitizedUrl,
        sanitizedHeaders: sanitizedHeaders,
        requestBody: prepared.body,
        statusCode: res.statusCode,
        rawResponse: rawStr,
        parsedResponse: parsed,
        durationMs: sw.elapsedMilliseconds,
      );
    } on DioException catch (e) {
      sw.stop();
      return ConnectorDiagnosticResult(
        method: prepared.method,
        sanitizedUrl: sanitizedUrl,
        sanitizedHeaders: sanitizedHeaders,
        requestBody: prepared.body,
        statusCode: e.response?.statusCode,
        rawResponse: '${e.response?.data ?? ''}',
        error: e.message ?? e.type.name,
        durationMs: sw.elapsedMilliseconds,
      );
    } catch (e) {
      sw.stop();
      return ConnectorDiagnosticResult(
        method: prepared.method,
        sanitizedUrl: sanitizedUrl,
        sanitizedHeaders: sanitizedHeaders,
        requestBody: prepared.body,
        error: e.toString().replaceFirst('Exception: ', ''),
        durationMs: sw.elapsedMilliseconds,
      );
    }
  }
}
