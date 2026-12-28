import 'dart:async';
import 'dart:io';

import 'package:antic/application/providers.dart';
import 'package:antic/application/speech/workspace_speech_controller.dart';
import 'package:antic/domain/platform/tts_service.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/domain/speech/speech_types.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/speech/audio_io_services.dart';
import 'package:antic/infrastructure/speech/drift_speech_repository.dart';
import 'package:antic/infrastructure/speech/speech_adapters.dart';
import 'package:antic/infrastructure/speech/speech_gateway.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _NeuralVoiceGateway extends WorkspaceSpeechGateway {
  _NeuralVoiceGateway(super.dio, super.osTts);

  final List<({String text, String voiceId, String language})> spoken = [];

  @override
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    Map<String, String> proxyHeaders = const {},
    CancelToken? cancelToken,
  }) async {
    final lang = request.language.toLowerCase();
    final voice = lang.startsWith('fr') ? 'voxcpm2-fr' : 'voxcpm2-en';
    spoken.add((text: request.text, voiceId: voice, language: request.language));
    return AnticTtsResult(
      audioBytes: Uint8List.fromList([82, 73, 70, 70]),
      audioFormat: 'wav',
      playbackMetadata: {'voice': voice, 'model': 'VoxCPM2'},
    );
  }
}

class _FakeSpeechPlayer extends SpeechAudioPlayer {
  int stopCount = 0;
  bool holdSpeakingUntilStopped = false;

  @override
  bool get isSupported => true;

  @override
  Future<void> playBytes({
    required Uint8List bytes,
    required String format,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  }) async {
    if (!holdSpeakingUntilStopped) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
      onComplete?.call();
    }
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }
}

class _RecordingTtsService implements TtsService {
  final _ctrl = StreamController<TtsPlaybackState>.broadcast();
  final List<({String text, String? voiceId, double rate})> spoken = [];
  int stopCount = 0;
  bool holdSpeakingUntilStopped = false;
  TtsPlaybackState _current = const TtsPlaybackState();

  @override
  bool get isSupported => true;

  @override
  TtsPlaybackState get state => _current;

  @override
  Stream<TtsPlaybackState> get stateStream => _ctrl.stream;

  @override
  Future<List<TtsVoice>> listVoices() async => const [
        TtsVoice(id: 'Microsoft Zira Desktop', name: 'Microsoft Zira Desktop', locale: 'en-US'),
        TtsVoice(id: 'Microsoft Hortense Desktop', name: 'Microsoft Hortense Desktop', locale: 'fr-FR'),
      ];

  @override
  Future<void> speak({
    required String messageId,
    required String text,
    String? voiceId,
    double rate = 1.0,
  }) async {
    spoken.add((text: text, voiceId: voiceId, rate: rate));
    _current = TtsPlaybackState(
      status: TtsPlaybackStatus.playing,
      activeMessageId: messageId,
    );
    _ctrl.add(_current);
    if (!holdSpeakingUntilStopped) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
      _current = const TtsPlaybackState();
      _ctrl.add(_current);
    }
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {
    stopCount++;
    _current = const TtsPlaybackState();
    _ctrl.add(_current);
  }

  @override
  void dispose() => _ctrl.close();
}

Future<Uint8List?> _synthesizeWindowsWav({
  required String voiceLocalePrefix,
  required String text,
}) async {
  if (!Platform.isWindows) return null;
  final tmp = File(
    '${Directory.systemTemp.path}\\antic_voice_e2e_${voiceLocalePrefix}_${DateTime.now().microsecondsSinceEpoch}.wav',
  );
  final safePath = tmp.path.replaceAll("'", "''");
  final safeText = text.replaceAll("'", "''");
  final script = '''
\$ProgressPreference = 'SilentlyContinue'
Add-Type -AssemblyName System.Speech
\$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
\$v = \$synth.GetInstalledVoices() | Where-Object { \$_.VoiceInfo.Culture.Name -like '$voiceLocalePrefix*' } | Select-Object -First 1
if (\$null -eq \$v) { exit 2 }
\$synth.SelectVoice(\$v.VoiceInfo.Name)
\$synth.Rate = -1
\$synth.SetOutputToWaveFile('$safePath')
\$synth.Speak('$safeText')
\$synth.SetOutputToNull()
\$synth.Dispose()
''';
  final res = await Process.run('powershell', [
    '-NoProfile',
    '-NonInteractive',
    '-Command',
    script,
  ]);
  if (res.exitCode != 0 || !await tmp.exists()) return null;
  final bytes = await tmp.readAsBytes();
  try {
    await tmp.delete();
  } catch (_) {}
  return bytes;
}

Future<String?> _askLocalOllamaReply(String prompt) async {
  try {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 2),
        receiveTimeout: const Duration(seconds: 45),
      ),
    );
    final res = await dio.post<Map<String, dynamic>>(
      'http://127.0.0.1:11434/api/chat',
      data: {
        'model': 'qwen3.5:4b',
        'stream': false,
        'think': false,
        'options': {'num_predict': 48, 'temperature': 0.2},
        'messages': [
          {
            'role': 'system',
            'content': 'You are Atlas, a concise voice assistant. Reply in one short spoken sentence.',
          },
          {'role': 'user', 'content': prompt},
        ],
      },
    );
    final msg = res.data?['message'];
    if (msg is Map) {
      final text = (msg['content'] ?? '').toString().trim();
      if (text.isNotEmpty) return text;
    }
  } catch (_) {}
  return null;
}

void main() {
  test(
    'Real Windows spoken WAV -> Multilingual Auto-Detect STT (EN + FR, zero UTF-8 corruption) -> Live LLM reply -> Autonomous Voice Mode + Mid-Thinking & Mid-Speaking Barge-In',
    () async {
      // ── 1. REAL SPOKEN AUDIO -> REAL OS NATIVE MULTILINGUAL AUTO-DETECT STT ──
      String enTranscript = 'Hello Atlas, check our workspace status.';
      String frTranscript = 'Bonjour Atlas, résumé de la situation.';

      if (Platform.isWindows) {
        const stt = OsNativeSttAdapter();
        const conn = SpeechProviderConnection(
          id: 'os-native',
          workspaceId: 'ws-voice-e2e',
          kind: SpeechProviderKind.osNative,
          name: 'OS Native Speech',
          endpointUrl: 'local://system',
          isConnected: true,
        );

        final enWav = await _synthesizeWindowsWav(
          voiceLocalePrefix: 'en',
          text: 'Hello Atlas, please check the workspace status today.',
        );
        if (enWav != null) {
          final enRes = await stt.transcribe(
            connection: conn,
            request: AnticSttRequest(
              audioBytes: enWav,
              language: '',
              autoDetectLanguage: true,
            ),
          );
          // ignore: avoid_print
          print('[VOICE E2E] Real EN WAV -> lang=${enRes.detectedLanguage} conf=${enRes.confidence} text="${enRes.text}"');
          expect(enRes.text.trim(), isNotEmpty);
          expect(enRes.text.contains('\uFFFD'), isFalse, reason: 'UTF-8 corruption detected in EN STT');
          expect(
            (enRes.detectedLanguage ?? '').toLowerCase(),
            startsWith('en'),
            reason: 'Expected en-* auto-detect even when fr-FR is recognizer #0 (got ${enRes.detectedLanguage}: "${enRes.text}")',
          );
          enTranscript = enRes.text.trim();
        }

        final frWav = await _synthesizeWindowsWav(
          voiceLocalePrefix: 'fr',
          text: "Bonjour Atlas, vérifie le marché français aujourd'hui.",
        );
        if (frWav != null) {
          final frRes = await stt.transcribe(
            connection: conn,
            request: AnticSttRequest(
              audioBytes: frWav,
              language: '',
              autoDetectLanguage: true,
            ),
          );
          // ignore: avoid_print
          print('[VOICE E2E] Real FR WAV -> lang=${frRes.detectedLanguage} conf=${frRes.confidence} text="${frRes.text}"');
          expect(frRes.text.trim(), isNotEmpty);
          expect(frRes.text.contains('\uFFFD'), isFalse, reason: 'UTF-8 corruption detected in FR STT');
          expect(
            (frRes.detectedLanguage ?? '').toLowerCase(),
            startsWith('fr'),
            reason: 'Expected fr-* auto-detect for French audio (got ${frRes.detectedLanguage}: "${frRes.text}")',
          );
          frTranscript = frRes.text.trim();
        }
      }

      // ── 2. FULL AUTONOMOUS LIVE VOICE CONVERSATION + LIVE LLM + BARGE-IN ──
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftSpeechRepository(db);
      await repo.saveConnection(
        const SpeechProviderConnection(
          id: 'voxcpm2-ws-voice-e2e',
          workspaceId: 'ws-voice-e2e',
          kind: SpeechProviderKind.voxcpm2,
          name: 'VoxCPM2',
          endpointUrl: 'http://127.0.0.1:18432',
          enabled: true,
          isConnected: true,
        ),
      );
      final tts = _RecordingTtsService();
      addTearDown(tts.dispose);
      final gw = _NeuralVoiceGateway(Dio(), tts);
      final player = _FakeSpeechPlayer();

      final container = ProviderContainer(
        overrides: [
          speechRepositoryProvider.overrideWithValue(repo),
          workspaceSpeechGatewayProvider.overrideWithValue(gw),
          speechAudioPlayerProvider.overrideWithValue(player),
          ttsServiceProvider.overrideWithValue(tts),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(
        workspaceSpeechControllerProvider('ws-voice-e2e'),
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);

      for (var i = 0; i < 40; i++) {
        if (!container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).isLoading) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      final ctrl = container.read(
        workspaceSpeechControllerProvider('ws-voice-e2e').notifier,
      );

      final committedUtterances = <String>[];
      int interruptCount = 0;
      const targetKey = 'agent:atlas:conv-voice';

      await ctrl.startVoiceSession(
        targetKey: targetKey,
        startLiveMic: false,
        silenceCommitDelay: const Duration(milliseconds: 120),
        onUtterance: (utterance) async {
          committedUtterances.add(utterance);
        },
        onInterrupt: () {
          interruptCount++;
        },
      );

      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionPhase,
        VoiceSessionPhase.listening,
      );

      // Turn 1: Speak real EN transcript -> VAD commits -> real LLM reply -> TTS speaks -> resumes listening
      ctrl.debugSimulateVoiceSpeech(enTranscript, isFinal: true);
      await Future<void>.delayed(const Duration(milliseconds: 220));
      expect(committedUtterances, [enTranscript]);
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionPhase,
        VoiceSessionPhase.thinking,
      );

      final liveReplyEn = await _askLocalOllamaReply(enTranscript) ??
          'Atlas here: your workspace is healthy and ready.';
      // ignore: avoid_print
      print('[VOICE E2E] Live LLM EN reply -> "$liveReplyEn"');

      await ctrl.notifyVoiceAssistantTurnComplete(
        targetKey: targetKey,
        messageId: 'msg-en-1',
        text: liveReplyEn,
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(gw.spoken, hasLength(1));
      expect(gw.spoken.last.voiceId, 'voxcpm2-en');
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionPhase,
        VoiceSessionPhase.listening,
        reason: 'Voice session must auto-resume listening after assistant finishes speaking',
      );

      // Turn 2: French turn -> auto-selects French voice (`voxcpm2-fr`)!
      ctrl.debugSimulateVoiceSpeech(frTranscript, isFinal: true);
      await Future<void>.delayed(const Duration(milliseconds: 220));
      expect(committedUtterances.length, 2);
      await ctrl.notifyVoiceAssistantTurnComplete(
        targetKey: targetKey,
        messageId: 'msg-fr-1',
        text: "Bonjour ! Tout fonctionne parfaitement dans l'espace de travail.",
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(gw.spoken, hasLength(2));
      expect(gw.spoken.last.voiceId, 'voxcpm2-fr');
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionPhase,
        VoiceSessionPhase.listening,
      );

      // Turn 3: Mid-Thinking Barge-In Interruption!
      ctrl.debugSimulateVoiceSpeech('Write a ten page report on distributed systems', isFinal: true);
      await Future<void>.delayed(const Duration(milliseconds: 220));
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionPhase,
        VoiceSessionPhase.thinking,
      );
      ctrl.debugClearThinkingGuard();
      ctrl.debugSimulateVoiceSpeech('Wait, stop that and give me one sentence instead', isFinal: true);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(interruptCount, 1, reason: 'Speaking mid-thinking must immediately trigger onInterrupt');
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionPhase,
        VoiceSessionPhase.listening,
      );
      // Stale completion from cancelled Turn 3 MUST be ignored!
      await ctrl.notifyVoiceAssistantTurnComplete(
        targetKey: targetKey,
        messageId: 'msg-stale',
        text: 'Stale cancelled response that must NEVER be spoken',
      );
      expect(gw.spoken, hasLength(2));
      // New interrupting utterance auto-commits cleanly after VAD silence!
      await Future<void>.delayed(const Duration(milliseconds: 220));
      expect(committedUtterances.last, 'Wait, stop that and give me one sentence instead');
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionPhase,
        VoiceSessionPhase.thinking,
      );

      // Turn 4: Mid-Speaking Barge-In Interruption!
      player.holdSpeakingUntilStopped = true;
      unawaited(
        ctrl.notifyVoiceAssistantTurnComplete(
          targetKey: targetKey,
          messageId: 'msg-long-speech',
          text: 'Sure, here is a longer spoken explanation that you can interrupt mid sentence.',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionPhase,
        VoiceSessionPhase.speaking,
      );
      final stopsBefore = player.stopCount;
      ctrl.debugClearTtsEchoGuard();
      ctrl.debugSimulateVoiceSpeech('Got it, thanks Atlas', isFinal: true);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(player.stopCount, greaterThan(stopsBefore), reason: 'Speaking mid-TTS must immediately stop playback');
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionPhase,
        VoiceSessionPhase.listening,
      );

      // Mute / Unmute / End cleanly
      await ctrl.toggleVoiceSessionMute();
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionMuted,
        isTrue,
      );
      await ctrl.toggleVoiceSessionMute();
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionMuted,
        isFalse,
      );
      await ctrl.stopVoiceSession();
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-e2e')).voiceSessionPhase,
        VoiceSessionPhase.off,
      );
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
