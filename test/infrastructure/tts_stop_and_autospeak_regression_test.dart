import 'package:antic/application/providers.dart';
import 'package:antic/application/speech/workspace_speech_controller.dart';
import 'package:antic/domain/platform/tts_service.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/platform/platform_tts_service.dart';
import 'package:antic/infrastructure/speech/drift_speech_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'PlatformTtsService handles rapid concurrent speak/pause/resume/stop without throwing StreamSink is bound to a stream',
    () async {
      final tts = PlatformTtsService();
      addTearDown(tts.dispose);

      // Fire overlapping speak + pause + resume + stop calls concurrently —
      // previously threw `Bad state: StreamSink is bound to a stream` on Windows!
      await Future.wait([
        tts.speak(
          messageId: 'msg-race-1',
          text: 'Testing concurrent stop safety so Windows never crashes or hangs.',
          rate: 1.0,
        ),
        tts.stop(),
        tts.speak(
          messageId: 'msg-race-2',
          text: 'Second overlapping utterance interrupted right away.',
          rate: 1.1,
        ),
        tts.pause(),
        tts.resume(),
        tts.stop(),
        tts.stop(),
      ]);

      expect(tts.state.status, TtsPlaybackStatus.idle);
      expect(tts.state.activeMessageId, isNull);
    },
  );

  test(
    'WorkspaceSpeechController NEVER auto-speaks normal typed chat replies outside Autonomous Voice Mode (even if autoSpeakResponses is true)',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final speechRepo = DriftSpeechRepository(db);
      final tts = PlatformTtsService();
      addTearDown(tts.dispose);

      const wsId = 'ws-no-auto';
      await speechRepo.saveSettings(
        const WorkspaceSpeechSettings(
          workspaceId: wsId,
          ttsVolume: 1.0,
          autoSpeakResponses: true,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          speechRepositoryProvider.overrideWithValue(speechRepo),
          ttsServiceProvider.overrideWithValue(tts),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(workspaceSpeechControllerProvider(wsId).notifier);
      await Future<void>.delayed(const Duration(milliseconds: 60));

      await ctrl.notifyVoiceAssistantTurnComplete(
        targetKey: 'playground',
        messageId: 'm-typed-1',
        text: 'This reply must stay silent unless Autonomous Voice Mode is active.',
      );

      final st = container.read(workspaceSpeechControllerProvider(wsId));
      expect(st.isVoiceSessionActive, isFalse);
      expect(st.isSpeaking, isFalse);
      expect(st.activeSpeakingMessageId, isNull);
      expect(tts.state.status, TtsPlaybackStatus.idle);
    },
  );
}
