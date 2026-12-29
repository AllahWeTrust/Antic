import 'dart:convert';

import 'package:antic/application/agent/studio_controller.dart';
import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/chat/chat_draft_persistence.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/application/server/remote_proxy_resolver.dart';
import 'package:antic/application/workspace/workspace_list_controller.dart';
import 'package:antic/core/utils/antic_number_format.dart';
import 'package:antic/core/widgets/antic_keyboard_scroll.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/model/model_entities.dart';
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
import 'package:antic/presentation/studio/widgets/antic_activity_and_diff_viewer.dart';
import 'package:antic/presentation/studio/widgets/live_voice_bar.dart';
import 'package:antic/presentation/studio/widgets/shared_chat_widgets.dart';
import 'package:antic/presentation/studio/widgets/studio_settings_view.dart';
import 'package:antic/presentation/studio/widgets/workspace_section_view.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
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

      // 1. Local Workspace: HAS Workspace Runtimes & Execution status card,
      // hides confusing This Device | Remote Host switches (Remote-only),
      // unified Workspace Voice & Speech card, ZERO install buttons!
      await pumpWorkspace(localWs);
      expect(
        find.byKey(const ValueKey('ws-remote-execution-targets-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ws-runtime-exec-target-switch')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('ws-speech-exec-target-switch')),
        findsNothing,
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
      // Inline Remote Host config is hidden on Local Workspaces
      expect(
        find.byKey(const ValueKey('ws-local-remote-host-config')),
        findsNothing,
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

  testWidgets(
    'AnticChatConversationView never yanks user back to bottom when scrolled up during thinking/streaming',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 320));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final scrollCtrl = ScrollController();
      addTearDown(scrollCtrl.dispose);

      Widget buildView(String thinking) => MaterialApp(
        home: Scaffold(
          body: AnticChatConversationView(
            scrollController: scrollCtrl,
            emptyText: 'Empty',
            isStreaming: true,
            streamingModelLabel: 'qwen3.5:4b',
            streamingThinking: thinking,
            messages: [
              AnticChatMessageItem(
                id: 'u1',
                role: 'user',
                content: List.generate(14, (i) => 'Line $i: user prompt item').join('\n'),
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(buildView('Step 1 reasoning...'));
      await tester.pump();
      // Start at bottom (short overflow < 180px, the exact bug case!).
      scrollCtrl.jumpTo(scrollCtrl.position.maxScrollExtent);
      await tester.pump();
      expect(scrollCtrl.position.maxScrollExtent, greaterThan(20));

      // User scrolls UP with mouse wheel / drag toward top (pixels = 0).
      await tester.drag(find.byType(ListView), const Offset(0, 200));
      await tester.pump();
      final posAfterScrollUp = scrollCtrl.position.pixels;
      expect(posAfterScrollUp, lessThan(scrollCtrl.position.maxScrollExtent));

      // Simulate multiple streaming thinking token ticks arriving.
      await tester.pumpWidget(buildView('Step 1 reasoning...\n\nStep 2 more thinking tokens...'));
      await tester.pump();
      await tester.pumpWidget(buildView('Step 1 reasoning...\n\nStep 2 more thinking tokens...\n\nStep 3 even more...'));
      await tester.pump();

      expect(
        scrollCtrl.position.pixels,
        closeTo(posAfterScrollUp, 1.0),
        reason: 'Streaming thinking ticks must NEVER yank the user back to bottom once they scrolled up',
      );
      // Floating jump-to-bottom button should be shown and re-attach cleanly on tap.
      expect(find.byKey(const ValueKey('chat-jump-to-bottom')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('chat-jump-to-bottom')));
      await tester.pump();
      expect(
        scrollCtrl.position.pixels,
        closeTo(scrollCtrl.position.maxScrollExtent, 1.0),
      );
    },
  );

  testWidgets(
    'AnticChatConversationView Ctrl+F opens in-app find bar, counts/highlights matches, steps ↑/↓, and closes on Esc',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(760, 420));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final scrollCtrl = ScrollController();
      addTearDown(scrollCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnticChatConversationView(
              scrollController: scrollCtrl,
              emptyText: 'Empty',
              messages: const [
                AnticChatMessageItem(
                  id: 'm1',
                  role: 'user',
                  content: 'Hey Atlas, configure everything cleanly in order.',
                ),
                AnticChatMessageItem(
                  id: 'm2',
                  role: 'assistant',
                  modelLabel: 'qwen3.5:4b',
                  content: 'Atlas updated Scout and verified Atlas settings.',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('chat-find-bar')), findsNothing);

      // Press Ctrl+F -> opens find bar and focuses input.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(find.byKey(const ValueKey('chat-find-bar')), findsOneWidget);

      // Search "atlas" (3 case-insensitive matches across user + assistant).
      await tester.enterText(
        find.byKey(const ValueKey('chat-find-input')),
        'atlas',
      );
      await tester.pump();
      expect(find.text('1/3'), findsOneWidget);

      // Click Next (↓) -> 2/3, then Next (↓) -> 3/3, then Previous (↑) -> 2/3.
      await tester.tap(find.byKey(const ValueKey('chat-find-next')));
      await tester.pump();
      expect(find.text('2/3'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('chat-find-next')));
      await tester.pump();
      expect(find.text('3/3'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('chat-find-prev')));
      await tester.pump();
      expect(find.text('2/3'), findsOneWidget);

      // Non-matching query -> shows 0/0 cleanly.
      await tester.enterText(
        find.byKey(const ValueKey('chat-find-input')),
        'zzzz-no-match',
      );
      await tester.pump();
      expect(find.text('0/0'), findsOneWidget);

      // Press Escape -> closes find bar cleanly.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byKey(const ValueKey('chat-find-bar')), findsNothing);
    },
  );

  testWidgets(
    'AnticWheelScrollArbiter locks parent->child and child->parent wheel scroll until cursor moves >= 14px',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 420));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final parentCtrl = ScrollController();
      final childCtrl = ScrollController();
      addTearDown(() {
        AnticWheelScrollArbiter.releaseIfOwner(parentCtrl);
        AnticWheelScrollArbiter.releaseIfOwner(childCtrl);
        parentCtrl.dispose();
        childCtrl.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Listener(
              onPointerHover: (e) =>
                  AnticWheelScrollArbiter.onPointerMoved(e.position),
              onPointerSignal: (e) {
                if (e is PointerScrollEvent &&
                    e.scrollDelta.dy != 0 &&
                    AnticWheelScrollArbiter.otherOwnerAt(
                          parentCtrl,
                          e.position,
                        ) ==
                        null) {
                  AnticWheelScrollArbiter.claim(parentCtrl, e.position);
                }
              },
              child: SingleChildScrollView(
                controller: parentCtrl,
                child: Column(
                  children: [
                    const SizedBox(height: 220),
                    SizedBox(
                      height: 260,
                      child: SingleChildScrollView(
                        controller: childCtrl,
                        child: AnticScrollLockTrap(
                          controller: childCtrl,
                          child: const SizedBox(height: 600, width: 500),
                        ),
                      ),
                    ),
                    const SizedBox(height: 800),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // 1. Scroll parent at y=100 -> parent claims ownership.
      const pt = Offset(250, 100);
      await tester.sendEventToBinding(
        const PointerScrollEvent(position: pt, scrollDelta: Offset(0, 180)),
      );
      await tester.pump();
      expect(parentCtrl.position.pixels, greaterThan(100));
      expect(childCtrl.position.pixels, 0.0);

      // 2. Now the nested child has scrolled underneath the EXACT same stationary
      //    cursor (pt): next wheel event MUST continue scrolling parent, NOT snag child!
      final parentBefore = parentCtrl.position.pixels;
      await tester.sendEventToBinding(
        const PointerScrollEvent(position: pt, scrollDelta: Offset(0, 120)),
      );
      await tester.pump();
      expect(
        parentCtrl.position.pixels,
        greaterThan(parentBefore),
        reason: 'Parent must keep scrolling even after nested child passes under stationary cursor',
      );
      expect(
        childCtrl.position.pixels,
        0.0,
        reason: 'Nested child must NOT hijack parent scroll until cursor moves >= 14px',
      );

      // 3. Move cursor >= 14px inside the child -> child can now claim & scroll!
      const childPt = Offset(270, 100);
      await tester.sendEventToBinding(const PointerHoverEvent(position: childPt));
      await tester.sendEventToBinding(
        const PointerScrollEvent(position: childPt, scrollDelta: Offset(0, 100)),
      );
      await tester.pump();
      expect(childCtrl.position.pixels, greaterThan(50));

      // 4. Scroll child all the way to bottom + extra wheel -> parent must NOT move
      //    while cursor stays within 14px!
      final parentLockedAt = parentCtrl.position.pixels;
      await tester.sendEventToBinding(
        const PointerScrollEvent(position: childPt, scrollDelta: Offset(0, 1000)),
      );
      await tester.pump();
      await tester.sendEventToBinding(
        const PointerScrollEvent(position: childPt, scrollDelta: Offset(0, 200)),
      );
      await tester.pump();
      expect(
        parentCtrl.position.pixels,
        closeTo(parentLockedAt, 0.5),
        reason: 'Hitting child bottom must NOT scroll parent until cursor moves >= 14px',
      );
    },
  );

  test('formatCompactCount formats losslessly (654 / 3.3k65 / 2.2M3.3k65)', () {
    expect(formatCompactCount(0), '0');
    expect(formatCompactCount(654), '654');
    expect(formatCompactCount(999), '999');
    expect(formatCompactCount(1000), '1k');
    expect(formatCompactCount(3300), '3.3k');
    expect(formatCompactCount(3365), '3.3k65');
    expect(formatCompactCount(3005), '3k05');
    expect(formatCompactCount(2200000), '2.2M');
    expect(formatCompactCount(2203365), '2.2M3.3k65');
    expect(formatCompactCount(2234654), '2.2M34.6k54');
  });

  test('ChatDraftPersistence remembers unsent draft & steers across app reopen',
      () async {
    final shared = <String, String>{};
    final storeA = _MemPrefsStore(shared);
    final persistA = ChatDraftPersistence(storeA);
    persistA.saveDraftDebounced(
      'agent_ws1_atlas_c1',
      'Half typed message before sudden crash',
      delay: const Duration(milliseconds: 10),
    );
    await persistA.saveSteers('agent_conv_c1', ['Steer 1: check triggers']);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    persistA.dispose();

    // Simulate brand-new app launch reading from same persisted store.
    final persistB = ChatDraftPersistence(_MemPrefsStore(shared));
    expect(
      await persistB.loadDraft('agent_ws1_atlas_c1'),
      'Half typed message before sudden crash',
    );
    expect(
      await persistB.loadSteers('agent_conv_c1'),
      ['Steer 1: check triggers'],
    );
    await persistB.clearDraft('agent_ws1_atlas_c1');
    expect(await persistB.loadDraft('agent_ws1_atlas_c1'), '');

    // Active conv ID, staged attachments, and unsaved form drafts also persist.
    await persistB.saveActiveConvId('agent_ws1_atlas', 'conv-42');
    await persistB.saveAttachments('agent_ws1_atlas_conv-42', const [
      PlaygroundAttachment(
        id: 'att-1',
        name: 'spec.md',
        path: '/tmp/spec.md',
        kind: PlaygroundAttachmentKind.document,
        mimeType: 'text/markdown',
        sizeBytes: 120,
        extractedText: 'Important spec',
      ),
    ]);
    persistB.saveFormDraftDebounced(
      'agent_overview_ws1_atlas',
      {'name': 'Atlas Draft', 'desc': 'Unsaved description'},
      delay: const Duration(milliseconds: 10),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    persistB.dispose();

    final persistC = ChatDraftPersistence(_MemPrefsStore(shared));
    expect(await persistC.loadActiveConvId('agent_ws1_atlas'), 'conv-42');
    final atts = await persistC.loadAttachments('agent_ws1_atlas_conv-42');
    expect(atts.length, 1);
    expect(atts.first.name, 'spec.md');
    final form = await persistC.loadFormDraft('agent_overview_ws1_atlas');
    expect(form['name'], 'Atlas Draft');
    expect(form['desc'], 'Unsaved description');
    persistC.dispose();

    // AgentPanelState preserves open tabs, active agent, dock, and geometry.
    const panel = AgentPanelState(
      isOpen: true,
      agentId: 'atlas',
      openAgentIds: ['atlas', 'scout'],
      dock: AgentPanelDock.right,
      dockWidth: 510,
    );
    final restored = AgentPanelState.fromPrefsJson(
      jsonEncode(panel.toPrefsJson()),
    );
    expect(restored.isOpen, isTrue);
    expect(restored.agentId, 'atlas');
    expect(restored.openAgentIds, ['atlas', 'scout']);
    expect(restored.dock, AgentPanelDock.right);
    expect(restored.dockWidth, 510);
  });

  testWidgets('AnticBoundedListContainer renders bounded infinite-scroll list',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const Text('Settings Form Header'),
                AnticBoundedListContainer(
                  itemCount: 80,
                  maxHeight: 260,
                  itemBuilder: (_, i) => SizedBox(
                    height: 44,
                    child: Text('Skill Item #$i'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Skill Item #0'), findsOneWidget);
    // Bounded height must be clamped to maxHeight (260) instead of expanding 80 * 44 = 3520px.
    final box = tester.getSize(find.byType(AnticBoundedListContainer));
    expect(box.height, 260.0);
  });
}

class _MemPrefsStore implements AppPrefsStore {
  _MemPrefsStore(this._data);
  final Map<String, String> _data;
  @override
  Future<String?> read(String key) async => _data[key];
  @override
  Future<void> write(String key, String value) async => _data[key] = value;
}
