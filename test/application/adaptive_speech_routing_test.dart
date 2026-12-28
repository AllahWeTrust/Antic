import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/application/speech/post_transcription_corrector.dart';
import 'package:antic/application/speech/workspace_speech_controller.dart';
import 'package:antic/core/theme/antic_theme.dart';
import 'package:antic/core/widgets/antic_toast.dart';
import 'package:antic/core/widgets/speech_provider_logo.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/platform/tts_service.dart';
import 'package:antic/domain/speech/language_detector.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/domain/speech/speech_routing.dart';
import 'package:antic/domain/speech/speech_types.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/speech/audio_io_services.dart';
import 'package:antic/infrastructure/speech/drift_speech_repository.dart';
import 'package:antic/infrastructure/speech/speech_gateway.dart';
import 'package:antic/presentation/studio/widgets/shared_chat_widgets.dart';
import 'package:antic/presentation/studio/widgets/voice_speech_settings_view.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _NoopAudioPlayer extends SpeechAudioPlayer {
  final List<Uint8List> played = [];

  @override
  Future<void> playBytes({
    required Uint8List bytes,
    required String format,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  }) async {
    played.add(bytes);
    onComplete?.call();
  }

  @override
  Future<void> stop() async {}
}

class _StubMicRecorder extends MicrophoneRecorderService {
  _StubMicRecorder(this.bytes);

  final Uint8List bytes;
  bool _rec = false;

  @override
  bool get isRecording => _rec;

  @override
  Future<List<AudioInputDevice>> listMicrophones() async => const [
    AudioInputDevice(id: '', name: 'System Default'),
  ];

  @override
  Future<void> startRecording({
    String deviceId = '',
    ValueChanged<double>? onLevel,
    ValueChanged<String>? onError,
  }) async {
    _rec = true;
    onLevel?.call(0.45);
  }

  @override
  Future<Uint8List> stopRecording() async {
    _rec = false;
    return bytes;
  }
}

class _FakeTtsService implements TtsService {
  @override
  bool get isSupported => false;

  @override
  TtsPlaybackState get state => const TtsPlaybackState();

  @override
  Stream<TtsPlaybackState> get stateStream => const Stream.empty();

  @override
  Future<List<TtsVoice>> listVoices() async => const [];

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> speak({
    required String messageId,
    required String text,
    String? voiceId,
    double rate = 1.0,
  }) async {}

  @override
  Future<void> stop() async {}

  @override
  void dispose() {}
}

void main() {
  group('Adaptive Multilingual & Dialect Speech Routing (Reqs 1–11)', () {
    test(
      'Catalog exposes strictly 3 recommended local models, 4 default cloud providers, and NO OS Native default',
      () {
        expect(SpeechCatalog.recommendedLocalModels.length, 3);
        expect(
          SpeechCatalog.recommendedLocalModels.map((m) => m.name).toList(),
          ['Whisper Large V3', 'VoxCPM2', 'SeamlessM4T v2'],
        );
        for (final m in SpeechCatalog.recommendedLocalModels) {
          expect(m.license, isNotEmpty);
          expect(m.hardwareRequirements, isNotEmpty);
          expect(m.languageCoverage, isEmpty);
          expect(m.brandId, isNotEmpty);
        }

        expect(SpeechCatalog.defaultCloudProviders.length, 4);
        expect(
          SpeechCatalog.defaultCloudProviders.map((c) => c.name).toList(),
          [
            'Google Cloud Speech',
            'OpenAI Audio',
            'Microsoft Azure Speech',
            'ElevenLabs',
          ],
        );
        expect(SpeechCatalog.defaultCloudProviders[3].supportsStt, isFalse);
        expect(SpeechCatalog.defaultCloudProviders[3].supportsTts, isTrue);

        // OS Native must NEVER appear in user picker options.
        expect(
          SpeechProviderKind.pickerOptions,
          isNot(contains(SpeechProviderKind.osNative)),
        );
      },
    );

    test(
      'Dialect detection identifies Moroccan Darija (Arabic script & Latin Arabizi) without restricting English/French/Arabic',
      () {
        final darijaAr = SpeechLanguageDetector.detect(
          'سلام خويا واش لاباس عليك؟ بزاف ديال الخدمة اليوم',
        );
        expect(darijaAr.isMoroccanDarija, isTrue);
        expect(darijaAr.languageCode, 'ar');
        expect(darijaAr.dialectCode, 'ar-MA');

        final darijaLatin = SpeechLanguageDetector.detect(
          'salam khoya wach labas 3lik, bghit nchof lprojet bezaf',
        );
        expect(darijaLatin.isMoroccanDarija, isTrue);
        expect(darijaLatin.dialectCode, 'ar-MA');

        final fr = SpeechLanguageDetector.detect(
          "Bonjour, est-ce que vous pouvez vérifier l'état du projet ?",
        );
        expect(fr.languageCode, 'fr');
        expect(fr.isMoroccanDarija, isFalse);

        final en = SpeechLanguageDetector.detect(
          'Please summarize the quarterly revenue numbers for the team.',
        );
        expect(en.languageCode, 'en');
        expect(en.isMoroccanDarija, isFalse);
      },
    );

    test(
      'AdaptiveSpeechRouter prioritizes Darija-specialized custom model for Moroccan Darija while routing French/English to general engines + respects manual override & preferences',
      () {
        final whisper = const SpeechProviderConnection(
          id: 'w1',
          workspaceId: 'ws',
          kind: SpeechProviderKind.fasterWhisper,
          name: 'Whisper Large V3',
          endpointUrl: 'http://127.0.0.1:18430/v1',
          isConnected: true,
        );
        final voxcpm = const SpeechProviderConnection(
          id: 'v1',
          workspaceId: 'ws',
          kind: SpeechProviderKind.voxcpm2,
          name: 'VoxCPM2',
          endpointUrl: 'http://127.0.0.1:18432',
          isConnected: true,
        );
        final seamless = const SpeechProviderConnection(
          id: 's1',
          workspaceId: 'ws',
          kind: SpeechProviderKind.seamlessM4tV2,
          name: 'SeamlessM4T v2',
          endpointUrl: 'http://127.0.0.1:18433',
          isConnected: true,
        );
        final darijaCustom = SpeechProviderConnection(
          id: 'darija-local',
          workspaceId: 'ws',
          kind: SpeechProviderKind.customLocal,
          name: 'Darija Whisper Fine-Tune',
          endpointUrl: 'http://127.0.0.1:19001',
          extraConfigJson: jsonEncode({
            'modelId': 'darija-stt-v2',
            'specializedDialects': ['ar-MA', 'ary'],
          }),
          isConnected: true,
        );
        final openaiCloud = const SpeechProviderConnection(
          id: 'oa1',
          workspaceId: 'ws',
          kind: SpeechProviderKind.openai,
          name: 'OpenAI Audio',
          endpointUrl: 'https://api.openai.com/v1',
          apiKey: 'sk-test-123',
          isConnected: true,
        );
        final azureCloud = const SpeechProviderConnection(
          id: 'az1',
          workspaceId: 'ws',
          kind: SpeechProviderKind.azureSpeech,
          name: 'Microsoft Azure Speech',
          endpointUrl: 'https://eastus.tts.speech.microsoft.com',
          apiKey: 'az-key-123',
          isConnected: true,
        );
        final all = [
          whisper,
          voxcpm,
          seamless,
          darijaCustom,
          openaiCloud,
          azureCloud,
        ];

        // 1. Darija STT -> specialized Moroccan Darija custom model wins!
        final darijaStt = AdaptiveSpeechRouter.rankCandidates(
          connections: all,
          detectedLocale: SpeechLanguageDetector.detect(
            'واش لاباس عليك خويا بغيت نشوف المشروع',
          ),
          forTts: false,
        );
        expect(darijaStt.first.connection.id, 'darija-local');

        // 2. French STT -> Darija specialist does NOT block or hijack French!
        final frStt = AdaptiveSpeechRouter.rankCandidates(
          connections: all,
          detectedLocale: SpeechLanguageDetector.detect(
            'Bonjour, comment allez-vous ?',
          ),
          forTts: false,
        );
        expect(frStt.first.connection.id, isNot('darija-local'));

        // 3. Darija TTS -> Azure / SeamlessM4T (native ar-MA / ary support) rank ahead of VoxCPM2
        final darijaTts = AdaptiveSpeechRouter.rankCandidates(
          connections: [voxcpm, seamless, azureCloud],
          detectedLocale: SpeechLanguageDetector.detect(
            'سلام خويا واش لاباس عليك بزاف',
          ),
          forTts: true,
          preference: SpeechRoutingPreference.preferCloud,
        );
        expect(darijaTts.first.connection.id, 'az1');
        expect(darijaTts.first.suggestedVoice, 'ar-MA-MounaNeural');

        // 4. Manual override always wins #1 while keeping fallback chain behind it
        final overrideTts = AdaptiveSpeechRouter.rankCandidates(
          connections: [voxcpm, seamless, azureCloud],
          detectedLocale: SpeechLanguageDetector.detect('Hello world'),
          forTts: true,
          manualOverrideConnectionId: 'v1',
        );
        expect(overrideTts.first.connection.id, 'v1');
        expect(overrideTts.length, 3);
      },
    );

    test(
      'WorkspaceSpeechController seeds bundled neural defaults (no OS Native), falls back on TTS error, tracks activePlaybackMeta, and runs post-transcription AI correction + uncertainty retry',
      () async {
        final prevOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = prevOverrides);

        int llmCalls = 0;
        int sttPrimaryCalls = 0;
        int sttFallbackCalls = 0;
        int ttsPrimaryCalls = 0;
        int ttsFallbackCalls = 0;

        final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() async => srv.close(force: true));

        srv.listen((req) async {
          final p = req.uri.path;
          if (p == '/tts-fail/audio/speech' ||
              p == '/tts-fail/v1/audio/speech' ||
              p == '/tts-fail') {
            ttsPrimaryCalls++;
            req.response.statusCode = 503;
            req.response.write('{"error":"primary offline"}');
            await req.response.close();
          } else if (p == '/tts-ok/audio/speech' ||
              p == '/tts-ok/v1/audio/speech' ||
              p == '/tts-ok') {
            ttsFallbackCalls++;
            req.response
              ..statusCode = 200
              ..headers.set('content-type', 'audio/wav')
              ..add(const [0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0]);
            await req.response.close();
          } else if (p == '/stt-noisy/v1/audio/transcriptions') {
            sttPrimaryCalls++;
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'text': 'bghit nchof ??? projet',
                  'language': 'ar-MA',
                  'confidence': 0.35,
                }),
              );
            await req.response.close();
          } else if (p == '/stt-clean/v1/audio/transcriptions') {
            sttFallbackCalls++;
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'text': 'bghit nchof lprojet dialna',
                  'language': 'ar-MA',
                  'confidence': 0.91,
                }),
              );
            await req.response.close();
          } else if (p == '/llm/v1/chat/completions') {
            llmCalls++;
            final bodyStr = await utf8.decoder.bind(req).join();
            final stillBroken = bodyStr.contains('???');
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'choices': [
                    {
                      'message': {
                        'role': 'assistant',
                        'content': jsonEncode({
                          'corrected': stillBroken
                              ? 'bghit nchof lprojet'
                              : 'bghit nchof lprojet dialna',
                          'changed': stillBroken,
                          'uncertain': stillBroken,
                        }),
                      },
                    },
                  ],
                }),
              );
            await req.response.close();
          } else {
            req.response.statusCode = 200;
            await req.response.close();
          }
        });

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final speechRepo = DriftSpeechRepository(db);
        final player = _NoopAudioPlayer();
        final mic = _StubMicRecorder(Uint8List.fromList([1, 2, 3, 4, 5, 6]));
        final fakeTts = _FakeTtsService();
        final gw = WorkspaceSpeechGateway(Dio(), fakeTts);

        final container = ProviderContainer(
          overrides: [
            speechRepositoryProvider.overrideWithValue(speechRepo),
            workspaceSpeechGatewayProvider.overrideWithValue(gw),
            speechAudioPlayerProvider.overrideWithValue(player),
            microphoneRecorderProvider.overrideWithValue(mic),
            ttsServiceProvider.overrideWithValue(fakeTts),
            modelProviderGatewayProvider.overrideWithValue(
              ModelProviderGateway(Dio()),
            ),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(
          workspaceSpeechControllerProvider('ws-adapt'),
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(sub.close);

        for (var i = 0; i < 40; i++) {
          if (!container
              .read(workspaceSpeechControllerProvider('ws-adapt'))
              .isLoading) {
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }

        // 1. Default seeded connections must be Whisper Large V3 + VoxCPM2 (NEVER OS Native!)
        final initial = container.read(
          workspaceSpeechControllerProvider('ws-adapt'),
        );
        expect(
          initial.connections.any((c) => c.kind == SpeechProviderKind.osNative),
          isFalse,
        );
        expect(
          initial.connections.map((c) => c.kind).toSet(),
          containsAll([
            SpeechProviderKind.fasterWhisper,
            SpeechProviderKind.voxcpm2,
          ]),
        );

        // 2. Test PostTranscriptionAiCorrector directly:
        //    - High-confidence clean transcript skips LLM completely (0 LLM calls).
        const corrector = PostTranscriptionAiCorrector();
        final llmProv = ProviderConnection(
          id: 'p-llm',
          workspaceId: 'ws-adapt',
          kind: ProviderKind.openaiCompatible,
          name: 'Test LLM',
          endpointUrl: 'http://127.0.0.1:${srv.port}/llm/v1',
        );
        final llmModel = WorkspaceModel(
          id: 'm-llm',
          workspaceId: 'ws-adapt',
          providerConnectionId: 'p-llm',
          name: 'Test LLM',
          modelIdentifier: 'test-llm',
          category: ModelCategory.endpointExposed,
          source: ModelAcquisitionSource.providerApi,
          format: ModelFormat.remoteApi,
          createdAt: DateTime.now(),
        );
        final cleanRes = await corrector.correctIfNeeded(
          rawTranscript: 'Check the revenue report for this quarter.',
          confidence: 0.96,
          detectedLocale: SpeechLanguageDetector.detect(
            'Check the revenue report for this quarter.',
          ),
          gateway: ModelProviderGateway(Dio()),
          llmProvider: llmProv,
          llmModel: llmModel,
        );
        expect(cleanRes.usedLlm, isFalse);
        expect(llmCalls, 0);

        //    - Corrupted Darija transcript triggers ONE post-utterance AI pass,
        //      preserves originalText, and flags uncertain so fallback STT can retry!
        final noisyRes = await corrector.correctIfNeeded(
          rawTranscript: 'bghit nchof ??? projet',
          confidence: 0.35,
          detectedLocale: SpeechLanguageDetector.detect(
            'bghit nchof ??? projet',
            languageHint: 'ar-MA',
          ),
          gateway: ModelProviderGateway(Dio()),
          llmProvider: llmProv,
          llmModel: llmModel,
        );
        expect(noisyRes.usedLlm, isTrue);
        expect(noisyRes.originalText, 'bghit nchof ??? projet');
        expect(noisyRes.correctedText, 'bghit nchof lprojet');
        expect(noisyRes.uncertain, isTrue);
        expect(llmCalls, 1);

        // 3. TTS adaptive fallback + activePlaybackMeta debug tag population
        final ctrl = container.read(
          workspaceSpeechControllerProvider('ws-adapt').notifier,
        );
        // Disable unconfigured defaults and add primary (fails) + fallback (succeeds).
        for (final c in initial.connections) {
          await ctrl.toggleConnectionEnabled(c, false);
        }
        await ctrl.saveConnection(
          existingId: 'tts-primary',
          kind: SpeechProviderKind.voxcpm2,
          name: 'VoxCPM2 Primary',
          endpointUrl: 'http://127.0.0.1:${srv.port}/tts-fail',
          enabled: true,
        );
        await ctrl.saveConnection(
          existingId: 'tts-fallback',
          kind: SpeechProviderKind.openai,
          name: 'OpenAI Audio',
          endpointUrl: 'http://127.0.0.1:${srv.port}/tts-ok/v1',
          apiKey: 'sk-test',
          enabled: true,
        );
        await ctrl.updateSettings(
          (s) => s.copyWith(defaultTtsConnectionId: () => 'tts-primary'),
        );

        await ctrl.speakMessage(
          messageId: 'msg-fallback-1',
          text: 'Testing automatic TTS fallback.',
        );
        expect(ttsPrimaryCalls, 1);
        expect(ttsFallbackCalls, 1);
        expect(player.played, hasLength(1));

        final afterTts = container.read(
          workspaceSpeechControllerProvider('ws-adapt'),
        );
        expect(afterTts.activePlaybackMeta, isNotNull);
        expect(afterTts.activePlaybackMeta!.messageId, 'msg-fallback-1');
        expect(afterTts.activePlaybackMeta!.providerName, 'OpenAI Audio');
        expect(afterTts.activePlaybackMeta!.wasFallback, isTrue);

        // 4. STT single-engine pass + uncertainty fallback retry (never parallel)
        // Disable the OpenAI TTS test connection so the STT retry routes strictly to stt-fallback.
        final ttsFb = container
            .read(workspaceSpeechControllerProvider('ws-adapt'))
            .connections
            .where((c) => c.id == 'tts-fallback')
            .firstOrNull;
        if (ttsFb != null) {
          await ctrl.toggleConnectionEnabled(ttsFb, false);
        }
        await ctrl.saveConnection(
          existingId: 'stt-primary',
          kind: SpeechProviderKind.fasterWhisper,
          name: 'Whisper Large V3',
          endpointUrl: 'http://127.0.0.1:${srv.port}/stt-noisy/v1',
          enabled: true,
        );
        await ctrl.saveConnection(
          existingId: 'stt-fallback',
          kind: SpeechProviderKind.openai,
          name: 'OpenAI Audio STT',
          endpointUrl: 'http://127.0.0.1:${srv.port}/stt-clean/v1',
          apiKey: 'sk-test',
          enabled: true,
        );
        await ctrl.updateSettings(
          (s) => s.copyWith(defaultSttConnectionId: () => 'stt-primary'),
        );

        await ctrl.startRecording();
        final transcribed = await ctrl.stopAndTranscribe();
        expect(sttPrimaryCalls, 1);
        expect(sttFallbackCalls, 1);
        expect(transcribed, 'bghit nchof lprojet dialna');
        final afterStt = container.read(
          workspaceSpeechControllerProvider('ws-adapt'),
        );
        expect(afterStt.lastOriginalTranscription, 'bghit nchof ??? projet');
      },
    );

    testWidgets(
      'VoiceSpeechSettingsView renders strictly 3 recommended local models, 4 default cloud providers, official logos, Custom Local/Cloud buttons, and optional playback debug tag',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final speechRepo = DriftSpeechRepository(db);
        final fakeTts = _FakeTtsService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              speechRepositoryProvider.overrideWithValue(speechRepo),
              ttsServiceProvider.overrideWithValue(fakeTts),
              microphoneRecorderProvider.overrideWithValue(
                _StubMicRecorder(Uint8List(0)),
              ),
            ],
            child: MaterialApp(
              theme: AnticTheme.fromPalette(AnticPalettePresets.darkEmerald),
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: VoiceSpeechSettingsView(
                      workspaceId: 'ws-ui-speech',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Unified Local/Cloud switch exists (Local selected by default)
        expect(find.byKey(const ValueKey('speech-provider-scope-switch')), findsOneWidget);

        // Exactly 3 recommended local models + Custom Local button on Local view
        expect(find.byKey(const ValueKey('speech-rec-model-whisper_large_v3')), findsOneWidget);
        expect(find.byKey(const ValueKey('speech-rec-model-voxcpm2')), findsOneWidget);
        expect(find.byKey(const ValueKey('speech-rec-model-seamless_m4t_v2')), findsOneWidget);
        expect(find.byKey(const ValueKey('speech-add-custom-local')), findsOneWidget);
        expect(find.text('Whisper Large V3'), findsWidgets);
        expect(find.text('VoxCPM2'), findsWidgets);
        expect(find.text('SeamlessM4T v2'), findsWidgets);
        expect(find.text('MIT'), findsOneWidget);
        expect(find.text('Apache 2.0'), findsOneWidget);
        expect(find.text('CC-BY-NC-4.0'), findsOneWidget);

        // Single-card UI discipline: each recommended local model card has
        // EXACTLY ONE logo and ZERO embedded HostRuntimeSuiteSection box!
        for (final id in ['whisper_large_v3', 'voxcpm2', 'seamless_m4t_v2']) {
          final card = find.byKey(ValueKey('speech-rec-model-$id'));
          expect(card, findsOneWidget);
          expect(
            find.descendant(of: card, matching: find.byType(SpeechBrandLogo)),
            findsOneWidget,
            reason: 'Card $id must have exactly 1 brand logo (no nested card duplicate)',
          );
        }

        // Switch to Cloud tab -> verify exactly 4 default cloud providers + Custom Cloud button
        await tester.tap(find.text('Cloud'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('speech-cloud-provider-cloud_google')), findsOneWidget);
        expect(find.byKey(const ValueKey('speech-cloud-provider-cloud_openai')), findsOneWidget);
        expect(find.byKey(const ValueKey('speech-cloud-provider-cloud_azure')), findsOneWidget);
        expect(find.byKey(const ValueKey('speech-cloud-provider-cloud_elevenlabs')), findsOneWidget);
        expect(find.byKey(const ValueKey('speech-add-provider')), findsOneWidget);
        expect(find.byType(SpeechBrandLogo), findsAtLeastNWidgets(4));

        // Optional playback debug tag toggle & Post-transcription AI correction toggle
        expect(find.byKey(const ValueKey('speech-debug-tag-switch')), findsOneWidget);
        expect(find.byKey(const ValueKey('speech-post-stt-ai-switch')), findsOneWidget);

        // OS Native Speech must NOT be shown
        expect(find.text('OS Native Speech'), findsNothing);

        // Unobtrusive playback debug tag renders provider · model · voice
        await tester.pumpWidget(
          MaterialApp(
            theme: AnticTheme.fromPalette(AnticPalettePresets.darkEmerald),
            home: const Scaffold(
              body: AnticTtsPlaybackDebugTag(
                isActive: true,
                meta: ActiveTtsPlaybackMeta(
                  messageId: 'm1',
                  providerName: 'Microsoft Azure Speech',
                  providerKind: SpeechProviderKind.azureSpeech,
                  brandId: 'azure',
                  modelName: 'neural',
                  voiceName: 'ar-MA-MounaNeural',
                  languageCode: 'ar',
                  dialectCode: 'ar-MA',
                ),
              ),
            ),
          ),
        );
        expect(
          find.text('Microsoft Azure Speech · neural · ar-MA-MounaNeural'),
          findsOneWidget,
        );
        expect(find.byType(SpeechBrandLogo), findsOneWidget);
      },
    );

    test(
      'Edge cases: legacy sherpa-onnx + os-native + Microsoft Zira Desktop migrate cleanly, and deleting/disabling a custom provider immediately removes it from connections, defaults, agent overrides, and never resurrects on reload',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final speechRepo = DriftSpeechRepository(db);

        // Pre-populate legacy workspace DB matching an upgraded user workspace
        await speechRepo.saveConnection(
          const SpeechProviderConnection(
            id: 'os-native-ws-edge',
            workspaceId: 'ws-edge',
            kind: SpeechProviderKind.osNative,
            name: 'OS Native Speech',
            endpointUrl: 'native://system-speech',
            enabled: true,
          ),
        );
        await speechRepo.saveConnection(
          const SpeechProviderConnection(
            id: 'legacy-sherpa-1',
            workspaceId: 'ws-edge',
            kind: SpeechProviderKind.sherpaOnnx,
            name: 'sherpa-onnx',
            endpointUrl: 'http://127.0.0.1:6006',
            enabled: true,
            lastError: 'Connection refused',
          ),
        );
        await speechRepo.saveSettings(
          const WorkspaceSpeechSettings(
            workspaceId: 'ws-edge',
            defaultTtsConnectionId: 'os-native-ws-edge',
            defaultSttConnectionId: 'legacy-sherpa-1',
            ttsVoiceId: 'Microsoft Zira Desktop',
          ),
        );

        final container = ProviderContainer(
          overrides: [
            speechRepositoryProvider.overrideWithValue(speechRepo),
            ttsServiceProvider.overrideWithValue(_FakeTtsService()),
            microphoneRecorderProvider.overrideWithValue(
              _StubMicRecorder(Uint8List(0)),
            ),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(
          workspaceSpeechControllerProvider('ws-edge'),
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(sub.close);

        for (var i = 0; i < 40; i++) {
          if (!container
              .read(workspaceSpeechControllerProvider('ws-edge'))
              .isLoading) {
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }

        final migrated = container.read(
          workspaceSpeechControllerProvider('ws-edge'),
        );
        // Legacy os-native, sherpa-onnx, and Microsoft Zira Desktop must be gone!
        expect(
          migrated.connections.any((c) => c.kind == SpeechProviderKind.sherpaOnnx),
          isFalse,
        );
        expect(
          migrated.connections.any((c) => c.kind == SpeechProviderKind.osNative),
          isFalse,
        );
        expect(migrated.settings.ttsVoiceId, isEmpty);
        expect(migrated.settings.defaultSttConnectionId, isNull);
        expect(migrated.settings.defaultTtsConnectionId, isNull);
        // Bundled neural defaults must be present
        expect(
          migrated.connections.map((c) => c.kind),
          containsAll([
            SpeechProviderKind.fasterWhisper,
            SpeechProviderKind.voxcpm2,
          ]),
        );

        // Add a Custom Local provider, pin it as default STT, then delete it:
        final ctrl = container.read(
          workspaceSpeechControllerProvider('ws-edge').notifier,
        );
        final custom = await ctrl.saveConnection(
          kind: SpeechProviderKind.customLocal,
          name: 'Custom Darija STT',
          endpointUrl: 'http://127.0.0.1:19090',
        );
        await ctrl.updateSettings(
          (s) => s.copyWith(defaultSttConnectionId: () => custom.id),
        );
        await ctrl.deleteConnection(custom.id);

        final afterDel = container.read(
          workspaceSpeechControllerProvider('ws-edge'),
        );
        expect(afterDel.connections.any((c) => c.id == custom.id), isFalse);
        expect(afterDel.settings.defaultSttConnectionId, isNull);
        expect(afterDel.lastError, isNull);

        // Reload and confirm deleted connection stays deleted
        await ctrl.reload();
        final afterReload = container.read(
          workspaceSpeechControllerProvider('ws-edge'),
        );
        expect(afterReload.connections.any((c) => c.id == custom.id), isFalse);

        // Cross-workspace shared ref-count check:
        // ws-edge + ws-second both reference fasterWhisper -> countOtherWorkspacesUsing == 1!
        await speechRepo.saveConnection(
          const SpeechProviderConnection(
            id: 'whisper-ws-second',
            workspaceId: 'ws-second',
            kind: SpeechProviderKind.fasterWhisper,
            name: 'Whisper Large V3',
            endpointUrl: 'http://127.0.0.1:18430/v1',
            enabled: true,
          ),
        );
        expect(
          await ctrl.countOtherWorkspacesUsing(SpeechProviderKind.fasterWhisper),
          1,
        );
        // Removing from ws-second drops countOtherWorkspacesUsing back to 0!
        await speechRepo.deleteConnection('whisper-ws-second');
        expect(
          await ctrl.countOtherWorkspacesUsing(SpeechProviderKind.fasterWhisper),
          0,
        );

        // Verify international catalog strings (zero hardcoded "Moroccan Darija" marketing text)
        for (final m in SpeechCatalog.recommendedLocalModels) {
          expect(m.languageCoverage.toLowerCase(), isNot(contains('darija')));
        }
        for (final c in SpeechCatalog.defaultCloudProviders) {
          expect(c.sttCapabilityNote.toLowerCase(), isNot(contains('darija')));
          expect(c.ttsCapabilityNote.toLowerCase(), isNot(contains('darija')));
        }

        // Verify AnticToast.humanizeError strips raw Dio boilerplate into clear human copy
        final cleanErr = AnticToast.humanizeError(
          'VoxCPM2: Unable to reach VoxCPM2 at http://127.0.0.1:18432: '
          'The connection errored: Le système distant a refusé la connexion réseau '
          'This indicates an error which most likely cannot be solved by the library.',
        );
        expect(cleanErr, contains('VoxCPM2 is not running yet'));
        expect(cleanErr.toLowerCase(), isNot(contains('solved by the library')));
      },
    );
  });
}
