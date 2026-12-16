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

  TtsProviderAdapter? _ttsAdapterFor(SpeechProviderKind kind) => switch (kind) {
    SpeechProviderKind.osNative ||
    SpeechProviderKind.espeakNg => OsNativeTtsAdapter(_osTts),
    SpeechProviderKind.elevenLabs => ElevenLabsTtsAdapter(_dio),
    SpeechProviderKind.openai ||
    SpeechProviderKind.kokoro => OpenAiSpeechAdapter(_dio),
    SpeechProviderKind.deepgram => DeepgramSpeechAdapter(_dio),
    SpeechProviderKind.googleCloud => GoogleCloudSpeechAdapter(_dio),
    SpeechProviderKind.azureSpeech => AzureSpeechAdapter(_dio),
    SpeechProviderKind.piper ||
    SpeechProviderKind.coquiTts ||
    SpeechProviderKind.sherpaOnnx => PiperHttpTtsAdapter(_dio),
    SpeechProviderKind.cartesia ||
    SpeechProviderKind.playHt => OpenAiSpeechAdapter(_dio),
    _ => null,
  };

  SttProviderAdapter? _sttAdapterFor(SpeechProviderKind kind) => switch (kind) {
    SpeechProviderKind.osNative => const OsNativeSttAdapter(),
    SpeechProviderKind.openai ||
    SpeechProviderKind.fasterWhisper ||
    SpeechProviderKind.whisper ||
    SpeechProviderKind.sherpaOnnx => OpenAiSpeechAdapter(_dio),
    SpeechProviderKind.whisperCpp ||
    SpeechProviderKind.vosk => WhisperCppSttAdapter(_dio),
    SpeechProviderKind.deepgram => DeepgramSpeechAdapter(_dio),
    SpeechProviderKind.googleCloud => GoogleCloudSpeechAdapter(_dio),
    SpeechProviderKind.azureSpeech => AzureSpeechAdapter(_dio),
    SpeechProviderKind.assemblyAi ||
    SpeechProviderKind.speechmatics ||
    SpeechProviderKind.gladia => AssemblyAiSttAdapter(_dio),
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
    CancelToken? cancelToken,
  }) async {
    _ensureExecutable(connection);
    final adapter = _ttsAdapterFor(connection.kind);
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
    CancelToken? cancelToken,
  }) async {
    _ensureExecutable(connection);
    final adapter = _sttAdapterFor(connection.kind);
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
    SpeechProviderConnection connection,
  ) async {
    _ensureExecutable(connection);
    try {
      if (connection.kind.supportsTts) {
        final tts = _ttsAdapterFor(connection.kind);
        if (tts != null) return await tts.discoverCapabilities(connection);
      }
      if (connection.kind.supportsStt) {
        final stt = _sttAdapterFor(connection.kind);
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
