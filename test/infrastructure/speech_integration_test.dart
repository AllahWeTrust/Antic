import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:antic/application/providers.dart';
import 'package:antic/application/speech/workspace_speech_controller.dart';
import 'package:antic/domain/platform/tts_service.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/domain/speech/speech_types.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/speech/drift_speech_repository.dart';
import 'package:antic/infrastructure/speech/speech_gateway.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MultiSpeechMockAdapter implements HttpClientAdapter {
  final List<RequestOptions> captured = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    captured.add(options);
    final url = options.uri.toString();

    // 1. ElevenLabs /voices & /text-to-speech/{voice}
    if (url.contains('api.elevenlabs.io') && url.endsWith('/voices')) {
      expect(options.headers['xi-api-key'], 'el-secret');
      return ResponseBody.fromString(
        jsonEncode({
          'voices': [
            {
              'voice_id': 'v_rachel',
              'name': 'Rachel',
              'labels': {'accent': 'american', 'gender': 'female'},
            },
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (url.contains('api.elevenlabs.io/v1/text-to-speech/v_rachel')) {
      expect(options.headers['xi-api-key'], 'el-secret');
      return ResponseBody.fromBytes(
        Uint8List.fromList([0x49, 0x44, 0x33, 0x01]),
        200,
        headers: {
          Headers.contentTypeHeader: ['audio/mpeg'],
        },
      );
    }

    // 2. OpenAI /audio/speech & /audio/transcriptions
    if (url.contains('api.openai.com/v1/audio/speech')) {
      expect(options.headers['Authorization'], 'Bearer oai-secret');
      return ResponseBody.fromBytes(
        Uint8List.fromList([0xFF, 0xFB, 0x90, 0x00]),
        200,
        headers: {
          Headers.contentTypeHeader: ['audio/mpeg'],
        },
      );
    }
    if (url.contains('api.openai.com/v1/audio/transcriptions')) {
      expect(options.headers['Authorization'], 'Bearer oai-secret');
      return ResponseBody.fromString(
        jsonEncode({
          'text': 'OpenAI transcribed hello',
          'language': 'en',
          'segments': [
            {'text': 'OpenAI transcribed hello', 'start': 0.0, 'end': 1.4},
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    // 3. Deepgram /listen & /speak
    if (url.contains('api.deepgram.com/v1/listen')) {
      expect(options.headers['Authorization'], 'Token dg-secret');
      return ResponseBody.fromString(
        jsonEncode({
          'results': {
            'channels': [
              {
                'detected_language': 'en',
                'alternatives': [
                  {'transcript': 'Deepgram nova transcript', 'confidence': 0.98},
                ],
              },
            ],
          },
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (url.contains('api.deepgram.com/v1/speak')) {
      expect(options.headers['Authorization'], 'Token dg-secret');
      return ResponseBody.fromBytes(
        Uint8List.fromList([1, 2, 3, 4]),
        200,
        headers: {
          Headers.contentTypeHeader: ['audio/mpeg'],
        },
      );
    }

    // 4. Google Cloud TTS /text:synthesize
    if (url.contains('texttospeech.googleapis.com/v1/text:synthesize')) {
      expect(options.queryParameters['key'], 'gcp-secret');
      return ResponseBody.fromString(
        jsonEncode({'audioContent': base64Encode([10, 20, 30, 40])}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    // 5. Azure SSML TTS /cognitiveservices/v1
    if (url.contains('tts.speech.microsoft.com/cognitiveservices/v1')) {
      expect(options.headers['Ocp-Apim-Subscription-Key'], 'az-secret');
      expect(options.headers['Content-Type'], 'application/ssml+xml');
      expect(options.data.toString(), contains('<speak'));
      return ResponseBody.fromBytes(
        Uint8List.fromList([7, 8, 9]),
        200,
        headers: {
          Headers.contentTypeHeader: ['audio/mpeg'],
        },
      );
    }

    // 6. Local whisper.cpp /inference
    if (url.contains('127.0.0.1:8080/inference')) {
      return ResponseBody.fromString(
        jsonEncode({'text': 'Local whisper cpp transcript', 'language': 'en'}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    // 7. Local Piper HTTP /
    if (url.contains('127.0.0.1:5000')) {
      return ResponseBody.fromBytes(
        Uint8List.fromList([0x52, 0x49, 0x46, 0x46]), // RIFF WAV
        200,
        headers: {
          Headers.contentTypeHeader: ['audio/wav'],
        },
      );
    }

    return ResponseBody.fromString('{"error":"unexpected"}', 404);
  }

  @override
  void close({bool force = false}) {}
}

class _NoopTtsService implements TtsService {
  @override
  bool get isSupported => true;
  @override
  TtsPlaybackState get state => const TtsPlaybackState();
  @override
  Stream<TtsPlaybackState> get stateStream => const Stream.empty();
  @override
  Future<List<TtsVoice>> listVoices() async => const [
    TtsVoice(id: 'sys-1', name: 'System Voice', locale: 'en-US'),
  ];
  @override
  Future<void> speak({
    required String messageId,
    required String text,
    String? voiceId,
    double rate = 1.0,
  }) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> stop() async {}
  @override
  void dispose() {}
}

void main() {
  test(
    'Universal Speech Gateway executes genuinely different Cloud & Local STT/TTS protocols',
    () async {
      final adapter = _MultiSpeechMockAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final gw = WorkspaceSpeechGateway(dio, _NoopTtsService());
      final sampleWav = Uint8List.fromList([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0]);

      // 1. ElevenLabs TTS + live voice discovery
      const elConn = SpeechProviderConnection(
        id: 'el',
        workspaceId: 'ws',
        kind: SpeechProviderKind.elevenLabs,
        name: 'ElevenLabs',
        endpointUrl: 'https://api.elevenlabs.io/v1',
        apiKey: 'el-secret',
      );
      final elCap = await gw.discoverCapabilities(elConn);
      expect(elCap.voices.single.id, 'v_rachel');
      final elRes = await gw.synthesize(
        connection: elConn,
        request: const AnticTtsRequest(text: 'Hello', voiceId: 'v_rachel'),
      );
      expect(elRes.audioBytes, [0x49, 0x44, 0x33, 0x01]);

      // 2. OpenAI TTS + STT (multipart + segments)
      const oaiConn = SpeechProviderConnection(
        id: 'oai',
        workspaceId: 'ws',
        kind: SpeechProviderKind.openai,
        name: 'OpenAI',
        endpointUrl: 'https://api.openai.com/v1',
        apiKey: 'oai-secret',
      );
      final oaiTts = await gw.synthesize(
        connection: oaiConn,
        request: const AnticTtsRequest(text: 'Hi'),
      );
      expect(oaiTts.audioBytes, [0xFF, 0xFB, 0x90, 0x00]);
      final oaiStt = await gw.transcribe(
        connection: oaiConn,
        request: AnticSttRequest(audioBytes: sampleWav),
      );
      expect(oaiStt.text, 'OpenAI transcribed hello');
      expect(oaiStt.segments, hasLength(1));

      // 3. Deepgram STT (Token auth, raw binary) + TTS
      const dgConn = SpeechProviderConnection(
        id: 'dg',
        workspaceId: 'ws',
        kind: SpeechProviderKind.deepgram,
        name: 'Deepgram',
        endpointUrl: 'https://api.deepgram.com/v1',
        apiKey: 'dg-secret',
      );
      final dgStt = await gw.transcribe(
        connection: dgConn,
        request: AnticSttRequest(audioBytes: sampleWav),
      );
      expect(dgStt.text, 'Deepgram nova transcript');
      expect(dgStt.confidence, 0.98);
      final dgTts = await gw.synthesize(
        connection: dgConn,
        request: const AnticTtsRequest(text: 'Hi'),
      );
      expect(dgTts.audioBytes, [1, 2, 3, 4]);

      // 4. Google Cloud TTS (query key + base64 audioContent)
      const gcpConn = SpeechProviderConnection(
        id: 'gcp',
        workspaceId: 'ws',
        kind: SpeechProviderKind.googleCloud,
        name: 'Google Cloud',
        endpointUrl: 'https://texttospeech.googleapis.com/v1',
        apiKey: 'gcp-secret',
      );
      final gcpRes = await gw.synthesize(
        connection: gcpConn,
        request: const AnticTtsRequest(text: 'Hi'),
      );
      expect(gcpRes.audioBytes, [10, 20, 30, 40]);

      // 5. Azure Speech TTS (SSML XML + Ocp-Apim-Subscription-Key)
      const azConn = SpeechProviderConnection(
        id: 'az',
        workspaceId: 'ws',
        kind: SpeechProviderKind.azureSpeech,
        name: 'Azure',
        endpointUrl: 'https://eastus.tts.speech.microsoft.com',
        apiKey: 'az-secret',
      );
      final azRes = await gw.synthesize(
        connection: azConn,
        request: const AnticTtsRequest(text: 'Hi <world>'),
      );
      expect(azRes.audioBytes, [7, 8, 9]);

      // 6. Local whisper.cpp STT (no API key)
      const wcppConn = SpeechProviderConnection(
        id: 'wcpp',
        workspaceId: 'ws',
        kind: SpeechProviderKind.whisperCpp,
        name: 'whisper.cpp',
        endpointUrl: 'http://127.0.0.1:8080',
      );
      final wcppRes = await gw.transcribe(
        connection: wcppConn,
        request: AnticSttRequest(audioBytes: sampleWav),
      );
      expect(wcppRes.text, 'Local whisper cpp transcript');

      // 7. Local Piper HTTP TTS (no API key)
      const piperConn = SpeechProviderConnection(
        id: 'piper',
        workspaceId: 'ws',
        kind: SpeechProviderKind.piper,
        name: 'Piper',
        endpointUrl: 'http://127.0.0.1:5000',
      );
      final piperRes = await gw.synthesize(
        connection: piperConn,
        request: const AnticTtsRequest(text: 'Offline speech'),
      );
      expect(piperRes.audioFormat, 'wav');
      expect(piperRes.audioBytes, [0x52, 0x49, 0x46, 0x46]);

      // 8. Planned provider is honestly rejected (never faked)
      const pollyConn = SpeechProviderConnection(
        id: 'polly',
        workspaceId: 'ws',
        kind: SpeechProviderKind.amazonPolly,
        name: 'Polly',
        endpointUrl: 'https://polly.us-east-1.amazonaws.com',
        apiKey: 'k',
      );
      await expectLater(
        () => gw.synthesize(
          connection: pollyConn,
          request: const AnticTtsRequest(text: 'Hi'),
        ),
        throwsException,
      );
    },
  );

  test(
    'WorkspaceSpeechController persists connections & defaults across restart and isolates workspaces',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final repo = DriftSpeechRepository(db);
      final adapter = _MultiSpeechMockAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final gw = WorkspaceSpeechGateway(dio, _NoopTtsService());

      final container = ProviderContainer(
        overrides: [
          speechRepositoryProvider.overrideWithValue(repo),
          workspaceSpeechGatewayProvider.overrideWithValue(gw),
          ttsServiceProvider.overrideWithValue(_NoopTtsService()),
        ],
      );
      addTearDown(container.dispose);

      final subA = container.listen(
        workspaceSpeechControllerProvider('ws-a'),
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subA.close);
      for (var i = 0; i < 40; i++) {
        if (!container.read(workspaceSpeechControllerProvider('ws-a')).isLoading) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      final ctrlA = container.read(
        workspaceSpeechControllerProvider('ws-a').notifier,
      );
      final savedEl = await ctrlA.saveConnection(
        kind: SpeechProviderKind.elevenLabs,
        name: 'Workspace A ElevenLabs',
        endpointUrl: 'https://api.elevenlabs.io/v1',
        apiKey: 'el-secret',
      );
      await ctrlA.updateSettings(
        (s) => s.copyWith(
          defaultTtsConnectionId: () => savedEl.id,
          ttsVoiceId: 'v_rachel',
          ttsSpeed: 1.15,
          autoSpeakResponses: true,
        ),
      );

      // Restart with fresh container against same DB
      final restarted = ProviderContainer(
        overrides: [
          speechRepositoryProvider.overrideWithValue(DriftSpeechRepository(db)),
          workspaceSpeechGatewayProvider.overrideWithValue(gw),
          ttsServiceProvider.overrideWithValue(_NoopTtsService()),
        ],
      );
      addTearDown(restarted.dispose);
      final subA2 = restarted.listen(
        workspaceSpeechControllerProvider('ws-a'),
        (_, _) {},
        fireImmediately: true,
      );
      final subB = restarted.listen(
        workspaceSpeechControllerProvider('ws-b'),
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subA2.close);
      addTearDown(subB.close);
      for (var i = 0; i < 40; i++) {
        if (!restarted.read(workspaceSpeechControllerProvider('ws-a')).isLoading &&
            !restarted.read(workspaceSpeechControllerProvider('ws-b')).isLoading) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      final stateA = restarted.read(workspaceSpeechControllerProvider('ws-a'));
      final stateB = restarted.read(workspaceSpeechControllerProvider('ws-b'));

      expect(stateA.defaultTtsConnection?.id, savedEl.id);
      expect(stateA.settings.ttsVoiceId, 'v_rachel');
      expect(stateA.settings.ttsSpeed, 1.15);
      expect(stateA.settings.autoSpeakResponses, isTrue);

      // Workspace B does NOT see Workspace A's ElevenLabs credentials.
      expect(
        stateB.connections.any((c) => c.kind == SpeechProviderKind.elevenLabs),
        isFalse,
      );
    },
  );
}
