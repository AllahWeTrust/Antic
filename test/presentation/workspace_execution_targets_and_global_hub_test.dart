import 'package:antic/application/agent/studio_controller.dart';
import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/application/server/remote_proxy_resolver.dart';
import 'package:antic/application/workspace/workspace_list_controller.dart';
import 'package:antic/domain/platform/tts_service.dart';
import 'package:antic/domain/runtime/host_runtime_suite.dart';
import 'package:antic/domain/runtime/managed_runtime.dart';
import 'package:antic/domain/speech/speech_routing.dart';
import 'package:antic/domain/speech/speech_types.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/agent/drift_agent_repository.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:antic/infrastructure/speech/audio_io_services.dart';
import 'package:antic/infrastructure/speech/drift_speech_repository.dart';
import 'package:antic/infrastructure/workspace/drift_workspace_repository.dart';
import 'package:antic/presentation/studio/widgets/live_voice_bar.dart';
import 'package:antic/presentation/studio/widgets/shared_chat_widgets.dart';
import 'package:antic/presentation/studio/widgets/studio_settings_view.dart';
import 'package:antic/presentation/studio/widgets/workspace_section_view.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _MemPrefs implements AppPrefsStore {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
}

class _NoopTts implements TtsService {
  @override
  bool get isSupported => true;
  @override
  TtsPlaybackState get state => const TtsPlaybackState();
  @override
  Stream<TtsPlaybackState> get stateStream => const Stream.empty();
  @override
  Future<List<TtsVoice>> listVoices() async => const [];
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

class _NoopMic extends MicrophoneRecorderService {
  @override
  bool get isSupported => true;
  @override
  Future<List<AudioInputDevice>> listMicrophones() async => const [
    AudioInputDevice(id: '', name: 'Default Mic'),
  ];
  @override
  Future<void> startRecording({
    String deviceId = '',
    void Function(double)? onLevel,
    void Function(String)? onError,
  }) async {}
  @override
  Future<Uint8List> stopRecording() async => Uint8List(0);
}

void main() {
  testWidgets(
    'WorkspaceSectionView shows Execution Targets (Runtimes + Speech) ONLY on Remote Desktop and ZERO install buttons',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wsRepo = DriftWorkspaceRepository(db);
      final agentRepo = DriftAgentRepository(db);
      final modelRepo = DriftModelRepository(db);
      final speechRepo = DriftSpeechRepository(db);
      final prefs = _MemPrefs();

      final localWs = Workspace(
        id: 'ws-ui-local',
        name: 'Local UI WS',
        deployment: DeploymentType.local,
        location: 'C:/tmp/local',
        status: ConnectionStatus.ready,
        createdAt: DateTime.now(),
        lastUsedAt: DateTime.now(),
      );
      final remoteWs = Workspace(
        id: 'ws-ui-remote',
        name: 'Remote UI WS',
        deployment: DeploymentType.custom,
        location: 'https://vps.example.com',
        status: ConnectionStatus.ready,
        createdAt: DateTime.now(),
        lastUsedAt: DateTime.now(),
      );
      await wsRepo.save(localWs);
      await wsRepo.save(remoteWs);

      Future<void> pumpWorkspace(Workspace ws) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              workspaceRepositoryProvider.overrideWithValue(wsRepo),
              agentRepositoryProvider.overrideWithValue(agentRepo),
              modelRepositoryProvider.overrideWithValue(modelRepo),
              speechRepositoryProvider.overrideWithValue(speechRepo),
              appPrefsStoreProvider.overrideWithValue(prefs),
              ttsServiceProvider.overrideWithValue(_NoopTts()),
              microphoneRecorderProvider.overrideWithValue(_NoopMic()),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) {
                    ref.watch(workspaceListControllerProvider);
                    final studio = ref.watch(studioControllerProvider(ws.id));
                    final ctrl = ref.read(
                      studioControllerProvider(ws.id).notifier,
                    );
                    return WorkspaceSectionView(
                      workspace: ws,
                      studio: studio,
                      controller: ctrl,
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      // 1. Local Workspace: HAS Workspace Runtimes & Execution card (default This Device),
      // unified Workspace Voice & Speech card, ZERO install buttons!
      await pumpWorkspace(localWs);
      expect(
        find.byKey(const ValueKey('ws-remote-execution-targets-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ws-runtime-exec-target-switch')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ws-speech-exec-target-switch')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('ws-voice-speech-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('managed-runtime-panel')), findsNothing);
      expect(
        find.byKey(const ValueKey('speech-provider-scope-switch')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('ws-manage-global-speech-btn')),
        findsOneWidget,
      );
      // Inline Remote Host config is hidden while Local Workspace stays on This Device
      expect(
        find.byKey(const ValueKey('ws-local-remote-host-config')),
        findsNothing,
      );
      // Switching Local Workspace Runtime to Remote Host reveals inline Remote ANTIC Host picker!
      final localRtSwitch = find.byKey(
        const ValueKey('ws-runtime-exec-target-switch'),
      );
      await tester.tap(
        find.descendant(of: localRtSwitch, matching: find.text('Remote Host')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ws-local-remote-host-config')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('ws-custom-remote-url-field')),
        'https://gpu.internal.example',
      );
      await tester.tap(find.byKey(const ValueKey('ws-custom-remote-save-btn')));
      await tester.pumpAndSettle();
      final savedHost = await RemoteProxyResolver.readCustomRemoteHost(
        prefsStore: prefs,
        workspaceId: localWs.id,
      );
      expect(savedHost.origin, 'https://gpu.internal.example');
      expect(
        await RemoteProxyResolver.preferLocalDeviceRuntime(
          prefsStore: prefs,
          workspaceId: localWs.id,
          isRemoteWorkspace: false,
          isWeb: false,
        ),
        isFalse,
      );

      // 2. Remote Workspace on Desktop: symmetric Execution Targets (Runtimes + Speech), ZERO install buttons!
      await pumpWorkspace(remoteWs);
      expect(
        find.byKey(const ValueKey('ws-remote-execution-targets-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ws-runtime-exec-target-switch')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ws-speech-exec-target-switch')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('ws-voice-speech-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('managed-runtime-panel')), findsNothing);
      expect(
        find.byKey(const ValueKey('speech-provider-scope-switch')),
        findsNothing,
      );

      // Tap "This Device" on Model & Media Runtimes -> persists in AppPrefsStore
      final runtimeSwitch = find.byKey(
        const ValueKey('ws-runtime-exec-target-switch'),
      );
      await tester.tap(
        find.descendant(of: runtimeSwitch, matching: find.text('This Device')),
      );
      await tester.pumpAndSettle();
      expect(
        await RemoteProxyResolver.preferLocalDeviceRuntime(
          prefsStore: prefs,
          workspaceId: remoteWs.id,
          isWeb: false,
        ),
        isTrue,
      );

      // Tap "This Device" on Voice & Speech -> persists SpeechExecutionTarget.localDevice
      final speechSwitch = find.byKey(
        const ValueKey('ws-speech-exec-target-switch'),
      );
      await tester.tap(
        find.descendant(of: speechSwitch, matching: find.text('This Device')),
      );
      await tester.pumpAndSettle();
      final rawRouting = await agentRepo.readStudioPref(
        remoteWs.id,
        'speech_routing_config',
      );
      expect(
        WorkspaceSpeechRoutingConfig.tryParse(rawRouting).executionTarget,
        SpeechExecutionTarget.localDevice,
      );
    },
  );

  testWidgets(
    'Global App Settings (StudioSettingsView) hosts single ManagedRuntime + Ollama/ComfyUI (no FFmpeg/Cloudflared) + unified Speech Engines card',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 2600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wsRepo = DriftWorkspaceRepository(db);
      final agentRepo = DriftAgentRepository(db);
      final modelRepo = DriftModelRepository(db);
      final speechRepo = DriftSpeechRepository(db);
      final prefs = _MemPrefs();
      final mgr = ManagedRuntimeManager(dio: Dio(), prefsStore: prefs);

      const rtState = ManagedRuntimeState(
        status: ManagedRuntimeStatus.installedStopped,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceRepositoryProvider.overrideWithValue(wsRepo),
            agentRepositoryProvider.overrideWithValue(agentRepo),
            modelRepositoryProvider.overrideWithValue(modelRepo),
            speechRepositoryProvider.overrideWithValue(speechRepo),
            appPrefsStoreProvider.overrideWithValue(prefs),
            ttsServiceProvider.overrideWithValue(_NoopTts()),
            microphoneRecorderProvider.overrideWithValue(_NoopMic()),
            managedRuntimeManagerProvider.overrideWithValue(mgr),
            managedRuntimeStateProvider.overrideWith(
              (ref) => Stream.value(rtState),
            ),
            hostRuntimeSuiteProvider.overrideWith(
              (ref) => Stream.value(const HostRuntimeSuiteSnapshot(components: {})),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: StudioSettingsView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Single Managed Runtime + Ollama & ComfyUI only (FFmpeg & Cloudflared removed)
      expect(find.byKey(const ValueKey('managed-runtime-panel')), findsOneWidget);
      expect(find.byKey(const ValueKey('host-rt-row-ollama')), findsOneWidget);
      expect(find.byKey(const ValueKey('host-rt-row-comfyui')), findsOneWidget);
      expect(find.byKey(const ValueKey('host-rt-row-ffmpeg')), findsNothing);
      expect(find.byKey(const ValueKey('host-rt-row-cloudflared')), findsNothing);
      expect(find.byKey(const ValueKey('host-rt-row-speech_stt')), findsNothing);
      expect(find.byKey(const ValueKey('host-rt-row-speech_tts')), findsNothing);

      // Single unified Speech Engines card (Local | Cloud), ZERO duplicated TTS/STT sliders
      expect(
        find.byKey(const ValueKey('speech-provider-scope-switch')),
        findsOneWidget,
      );
      expect(find.text('Adaptive Routing & Text-to-Speech (TTS)'), findsNothing);
      expect(find.text('Adaptive Speech-to-Text (STT)'), findsNothing);
    },
  );

  testWidgets(
    'LiveVoiceBar & AnticSttDebugTag render active model/provider/device badge & full 220-sample waveform',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 300));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const meta = ActiveSttTranscriptionMeta(
        providerName: 'Whisper Large V3',
        providerKind: SpeechProviderKind.fasterWhisper,
        brandId: 'whisper',
        modelName: 'tiny',
        languageCode: 'en',
        device: 'cuda',
      );
      final levels = List<double>.generate(
        220,
        (i) => 0.12 + 0.85 * ((i % 17) / 17.0),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LiveVoiceBar(
                    liveTranscript: '',
                    detectedLanguage: 'en',
                    sttDebugMeta: meta,
                    audioLevels: levels,
                    onCancel: () {},
                    onStop: () {},
                  ),
                  const SizedBox(height: 12),
                  const AnticSttDebugTag(meta: meta, isActive: false),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(AnticSttDebugTag), findsNWidgets(2));
      expect(find.textContaining('Whisper Large V3'), findsNWidgets(2));
      expect(find.textContaining('tiny'), findsNWidgets(2));
      expect(find.textContaining('cuda'), findsNWidgets(2));
      expect(find.text('Listening…'), findsOneWidget);
    },
  );

  test(
    'RemoteProxyResolver never double-proxies already-proxied /api/v1/proxy/ URLs',
    () {
      final res = RemoteProxyResolver.resolveUrl(
        'http://127.0.0.1:8499/api/v1/proxy/ollama',
        isWeb: true,
        webBaseOrigin: 'http://127.0.0.1:8499',
        authToken: 'tok-123',
      );
      expect(res.proxied, isTrue);
      expect(res.endpointUrl, 'http://127.0.0.1:8499/api/v1/proxy/ollama');
      expect(res.headers['X-Antic-Token'], 'tok-123');
    },
  );

  testWidgets(
    'AnticChatConversationView Ctrl+A never steals focus from an empty TextField',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final scrollCtrl = ScrollController();
      addTearDown(scrollCtrl.dispose);
      final textCtrl = TextEditingController();
      addTearDown(textCtrl.dispose);
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: AnticChatConversationView(
                    scrollController: scrollCtrl,
                    emptyText: 'Empty',
                    messages: [
                      const AnticChatMessageItem(
                        id: 'm1',
                        role: 'user',
                        content: 'Hello world',
                      ),
                    ],
                  ),
                ),
                TextField(
                  controller: textCtrl,
                  focusNode: focusNode,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      focusNode.requestFocus();
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);

      // Press Ctrl+A while TextField is empty -> selects chat, AND pressing
      // Backspace immediately restores focus cleanly back to the TextField!
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.backspace);
      await tester.pump();

      expect(
        focusNode.hasFocus,
        isTrue,
        reason: 'Backspace after Ctrl+A on an empty TextField must immediately restore focus to the TextField',
      );
    },
  );
}
