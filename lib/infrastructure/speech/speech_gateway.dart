import 'dart:convert';

import 'package:dio/dio.dart';

import '../../domain/platform/tts_service.dart';
import '../../domain/speech/language_detector.dart';
import '../../domain/speech/speech_entities.dart';
import '../../domain/speech/speech_types.dart';
import 'speech_adapters.dart';

/// Central universal gateway that dispatches STT/TTS requests, connection tests,
/// and capability discovery to the selected provider's native adapter.
/// Never logs API keys or raw audio payloads.
class WorkspaceSpeechGateway {
  WorkspaceSpeechGateway(this._dio, this._osTts);

  final Dio _dio;
  final TtsService _osTts;

  Dio _effectiveDio(Map<String, String> proxyHeaders) {
    if (proxyHeaders.isEmpty) return _dio;
    final cloned = Dio(
      _dio.options.copyWith(
        headers: {..._dio.options.headers, ...proxyHeaders},
      ),
    );
    cloned.httpClientAdapter = _dio.httpClientAdapter;
    return cloned;
  }

  TtsProviderAdapter? _ttsAdapterFor(SpeechProviderKind kind, Dio dio) =>
      switch (kind) {
        SpeechProviderKind.osNative ||
        SpeechProviderKind.espeakNg => OsNativeTtsAdapter(_osTts),
        SpeechProviderKind.elevenLabs => ElevenLabsTtsAdapter(dio),
        SpeechProviderKind.openai ||
        SpeechProviderKind.kokoro => OpenAiSpeechAdapter(dio),
        SpeechProviderKind.deepgram => DeepgramSpeechAdapter(dio),
        SpeechProviderKind.googleCloud => GoogleCloudSpeechAdapter(dio),
        SpeechProviderKind.azureSpeech => AzureSpeechAdapter(dio),
        SpeechProviderKind.piper ||
        SpeechProviderKind.coquiTts ||
        SpeechProviderKind.sherpaOnnx => PiperHttpTtsAdapter(dio),
        SpeechProviderKind.cartesia ||
        SpeechProviderKind.playHt ||
        SpeechProviderKind.voxcpm2 ||
        SpeechProviderKind.seamlessM4tV2 => OpenAiSpeechAdapter(dio),
        SpeechProviderKind.customLocal ||
        SpeechProviderKind.customHttp => CustomHttpSpeechAdapter(dio),
        _ => null,
      };

  SttProviderAdapter? _sttAdapterFor(SpeechProviderKind kind, Dio dio) =>
      switch (kind) {
        SpeechProviderKind.osNative => const OsNativeSttAdapter(),
        SpeechProviderKind.openai ||
        SpeechProviderKind.fasterWhisper ||
        SpeechProviderKind.seamlessM4tV2 ||
        SpeechProviderKind.whisper ||
        SpeechProviderKind.sherpaOnnx => OpenAiSpeechAdapter(dio),
        SpeechProviderKind.whisperCpp ||
        SpeechProviderKind.vosk => WhisperCppSttAdapter(dio),
        SpeechProviderKind.deepgram => DeepgramSpeechAdapter(dio),
        SpeechProviderKind.googleCloud => GoogleCloudSpeechAdapter(dio),
        SpeechProviderKind.azureSpeech => AzureSpeechAdapter(dio),
        SpeechProviderKind.assemblyAi ||
        SpeechProviderKind.speechmatics ||
        SpeechProviderKind.gladia => AssemblyAiSttAdapter(dio),
        SpeechProviderKind.customLocal ||
        SpeechProviderKind.customHttp => CustomHttpSpeechAdapter(dio),
        _ => null,
      };

  void _ensureExecutable(SpeechProviderConnection conn) {
    if (!conn.kind.maturity.isExecutable) {
      throw Exception(
        '${conn.kind.label} is currently Planned and not yet implemented.',
      );
    }
    if (conn.kind.requiresApiKey && conn.apiKey.trim().isEmpty) {
      throw Exception('${conn.kind.label} requires an API key.');
    }
  }

  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    Map<String, String> proxyHeaders = const {},
    CancelToken? cancelToken,
  }) async {
    _ensureExecutable(connection);
    final adapter = _ttsAdapterFor(
      connection.kind,
      _effectiveDio(proxyHeaders),
    );
    if (adapter == null || !connection.kind.supportsTts) {
      throw Exception('${connection.kind.label} does not support TTS.');
    }
    final detectedLang = SpeechLanguageDetector.detectLanguageCode(
      request.text,
    );
    final effectiveReq =
        (request.voiceId.trim().isEmpty || request.voiceId == 'auto')
        ? AnticTtsRequest(
            text: request.text,
            voiceId: '',
            language: SpeechLanguageDetector.defaultLocaleFor(detectedLang),
            model: request.model,
            speed: request.speed,
            pitch: request.pitch,
            volume: request.volume,
            audioFormat: request.audioFormat,
          )
        : request;
    try {
      return await adapter.synthesize(
        connection: connection,
        request: effectiveReq,
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      throw Exception(_friendlyDioError(connection, e));
    }
  }

  Future<AnticSttResult> transcribe({
    required SpeechProviderConnection connection,
    required AnticSttRequest request,
    Map<String, String> proxyHeaders = const {},
    CancelToken? cancelToken,
  }) async {
    _ensureExecutable(connection);
    final adapter = _sttAdapterFor(
      connection.kind,
      _effectiveDio(proxyHeaders),
    );
    if (adapter == null || !connection.kind.supportsStt) {
      throw Exception('${connection.kind.label} does not support STT.');
    }
    if (request.audioBytes.isEmpty) {
      throw Exception('No audio data captured for transcription.');
    }
    try {
      return await adapter.transcribe(
        connection: connection,
        request: request,
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      throw Exception(_friendlyDioError(connection, e));
    }
  }

  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection, {
    Map<String, String> proxyHeaders = const {},
  }) async {
    _ensureExecutable(connection);
    final dio = _effectiveDio(proxyHeaders);
    try {
      if (connection.kind.supportsTts) {
        final tts = _ttsAdapterFor(connection.kind, dio);
        if (tts != null) return await tts.discoverCapabilities(connection);
      }
      if (connection.kind.supportsStt) {
        final stt = _sttAdapterFor(connection.kind, dio);
        if (stt != null) return await stt.discoverCapabilities(connection);
      }
      return const SpeechCapabilitiesDiscovery(
        discoveryNote: 'Manual configuration required for this provider.',
      );
    } on DioException catch (e) {
      throw Exception(_friendlyDioError(connection, e));
    }
  }

  String _friendlyDioError(SpeechProviderConnection conn, DioException e) {
    final code = e.response?.statusCode;
    final body = e.response?.data;
    String? serverMsg;
    try {
      if (body is Map) {
        final errVal = body['error'];
        if (errVal is Map) {
          serverMsg = errVal['message']?.toString();
        } else if (errVal != null) {
          serverMsg = errVal.toString();
        }
      } else if (body is List<int> && body.isNotEmpty) {
        final txt = utf8.decode(body, allowMalformed: true).trim();
        if (txt.startsWith('{')) {
          final parsed = jsonDecode(txt);
          if (parsed is Map && parsed['error'] != null) {
            serverMsg = parsed['error'] is Map
                ? (parsed['error'] as Map)['message']?.toString()
                : parsed['error'].toString();
          }
        }
      } else if (body is String && body.trim().startsWith('{')) {
        final parsed = jsonDecode(body.trim());
        if (parsed is Map && parsed['error'] != null) {
          serverMsg = parsed['error'].toString();
        }
      }
    } catch (_) {}
    if (serverMsg != null && serverMsg.trim().isNotEmpty) {
      return serverMsg.trim();
    }
    if (code != null) {
      return '${conn.name} returned HTTP $code.';
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return '${conn.name} timed out at ${conn.endpointUrl}.';
    }
    return 'Unable to reach ${conn.name} at ${conn.endpointUrl}: ${e.message ?? e.type.name}';
  }
}
