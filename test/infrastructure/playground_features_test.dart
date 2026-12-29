import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:antic/application/model/model_hub_controller.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_capabilities.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/platform/tts_service.dart';
import 'package:antic/domain/playground/playground_tools.dart';
import 'package:antic/infrastructure/model/attachment_processor.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_acquisition_service.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingOllamaAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = options.data is Map<String, dynamic>
        ? Map<String, dynamic>.from(options.data as Map<String, dynamic>)
        : jsonDecode(options.data.toString()) as Map<String, dynamic>;
    requests.add(body);

    final model = body['model']?.toString() ?? 'unknown';
    final ndjson = [
      jsonEncode({
        'model': model,
        'message': {'role': 'assistant', 'content': 'Reply from $model'},
        'done': false,
      }),
      jsonEncode({
        'model': model,
        'message': {'role': 'assistant', 'content': ''},
        'done': true,
        'done_reason': 'stop',
      }),
    ].join('\n');

    return ResponseBody(
      Stream.value(Uint8List.fromList(utf8.encode('$ndjson\n'))),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/x-ndjson'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeTtsService implements TtsService {
  final _ctrl = StreamController<TtsPlaybackState>.broadcast();
  TtsPlaybackState _state = const TtsPlaybackState();

  @override
  bool get isSupported => true;

  @override
  TtsPlaybackState get state => _state;

  @override
  Stream<TtsPlaybackState> get stateStream => _ctrl.stream;

  void _emit(TtsPlaybackState next) {
    _state = next;
    _ctrl.add(next);
  }

  @override
  Future<List<TtsVoice>> listVoices() async => const [
    TtsVoice(id: 'v1', name: 'Microsoft David', locale: 'en-US'),
    TtsVoice(id: 'v2', name: 'Microsoft Zira', locale: 'en-US'),
  ];

  @override
  Future<void> speak({
    required String messageId,
    required String text,
    String? voiceId,
    double rate = 1.0,
  }) async {
    _emit(
      TtsPlaybackState(
        status: TtsPlaybackStatus.playing,
        activeMessageId: messageId,
        selectedVoiceId: voiceId,
        rate: rate,
      ),
    );
  }

  @override
  Future<void> pause() async =>
      _emit(_state.copyWith(status: TtsPlaybackStatus.paused));

  @override
  Future<void> resume() async =>
      _emit(_state.copyWith(status: TtsPlaybackStatus.playing));

  @override
  Future<void> stop() async => _emit(
    _state.copyWith(
      status: TtsPlaybackStatus.idle,
      activeMessageId: () => null,
    ),
  );

  @override
  void dispose() => _ctrl.close();
}

void main() {
  test(
    'Mid-conversation model switching preserves history, records per-message modelRef, and persists settings across restart',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final adapter = _RecordingOllamaAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final repo = DriftModelRepository(db);
      const wsId = 'ws-pg-switch';

      const ollamaConn = ProviderConnection(
        id: 'conn-ollama',
        workspaceId: wsId,
        kind: ProviderKind.ollama,
        name: 'Ollama (127.0.0.1)',
        endpointUrl: 'http://127.0.0.1:11434',
        requestTemplate: ProviderRequestTemplateKind.ollamaChat,
        isConnected: true,
      );
      await repo.saveProvider(ollamaConn);

      final llama = WorkspaceModel(
        id: 'm-llama',
        workspaceId: wsId,
        name: 'llama3.2:3b',
        modelIdentifier: 'llama3.2:3b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        providerConnectionId: ollamaConn.id,
        createdAt: DateTime.now(),
      );
      final llava = WorkspaceModel(
        id: 'm-llava',
        workspaceId: wsId,
        name: 'llava:7b',
        modelIdentifier: 'llava:7b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        providerConnectionId: ollamaConn.id,
        createdAt: DateTime.now(),
      );
      await repo.saveModel(llama);
      await repo.saveModel(llava);

      final container = ProviderContainer(
        overrides: [
          modelRepositoryProvider.overrideWithValue(repo),
          modelAcquisitionServiceProvider.overrideWithValue(
            ModelAcquisitionService(dio),
          ),
          modelProviderGatewayProvider.overrideWithValue(
            ModelProviderGateway(dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(
        modelHubControllerProvider(wsId),
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);
      final ctrl = container.read(modelHubControllerProvider(wsId).notifier);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Turn 1 with llama3.2:3b + custom generation settings
      await ctrl.sendPlaygroundPrompt(
        model: llama,
        prompt: 'First message to llama',
        systemPrompt: 'Be helpful.',
        temperature: 0.4,
        topP: 0.85,
        maxTokens: 1024,
        mode: PlaygroundMode.rawModel,
      );

      // Turn 2: switch to llava:7b within the SAME conversation
      await ctrl.sendPlaygroundPrompt(
        model: llava,
        prompt: 'Follow-up to llava',
        systemPrompt: 'Be helpful.',
        temperature: 0.9,
        topP: 0.9,
        maxTokens: 3072,
        mode: PlaygroundMode.rawModel,
      );

      final state = container.read(modelHubControllerProvider(wsId));
      expect(state.playgroundConversations, hasLength(1));
      expect(state.activePlaygroundMessages, hasLength(4));
      // Each assistant reply records the exact model that generated it.
      expect(state.activePlaygroundMessages[1].modelRef, 'llama3.2:3b');
      expect(state.activePlaygroundMessages[3].modelRef, 'llava:7b');

      // Second request sent full prior history + updated parameters to llava:7b.
      final req2 = adapter.requests.last;
      expect(req2['model'], 'llava:7b');
      expect((req2['options'] as Map)['temperature'], 0.9);
      expect((req2['options'] as Map)['top_p'], 0.9);
      expect((req2['options'] as Map)['num_predict'], 3072);
      final msgs2 = req2['messages'] as List<dynamic>;
      expect(msgs2.length, 4); // system + user1 + assistant1 + user2

      // Simulate restart and verify conversation settings & model persisted.
      final restarted = ProviderContainer(
        overrides: [
          modelRepositoryProvider.overrideWithValue(DriftModelRepository(db)),
          modelAcquisitionServiceProvider.overrideWithValue(
            ModelAcquisitionService(dio),
          ),
          modelProviderGatewayProvider.overrideWithValue(
            ModelProviderGateway(dio),
          ),
        ],
      );
      addTearDown(restarted.dispose);
      final sub2 = restarted.listen(
        modelHubControllerProvider(wsId),
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub2.close);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final reloadedConv =
          restarted.read(modelHubControllerProvider(wsId)).playgroundConversations.first;
      expect(reloadedConv.modelId, llava.id);
      expect(reloadedConv.temperature, 0.9);
      expect(reloadedConv.topP, 0.9);
      expect(reloadedConv.maxTokens, 3072);
    },
  );

  test(
    'Attachments: document text extraction, vision capability enforcement, and real base64 image sending',
    () async {
      final tmpDir = await Directory.systemTemp.createTemp('antic_att_test_');
      addTearDown(() => tmpDir.delete(recursive: true));

      final docFile = File('${tmpDir.path}${Platform.pathSeparator}notes.txt');
      await docFile.writeAsString('ANTIC secret specification content 42.');

      final imgFile = File('${tmpDir.path}${Platform.pathSeparator}sample.png');
      // Minimal valid PNG header bytes
      await imgFile.writeAsBytes(const [137, 80, 78, 71, 13, 10, 26, 10, 0, 0]);

      final badFile = File('${tmpDir.path}${Platform.pathSeparator}bad.exe');
      await badFile.writeAsBytes(const [1, 2, 3]);

      // Reject unsupported extension
      await expectLater(
        () => AttachmentProcessor.processFile(filePath: badFile.path),
        throwsException,
      );

      final docAtt = await AttachmentProcessor.processFile(
        filePath: docFile.path,
      );
      expect(docAtt.kind, PlaygroundAttachmentKind.document);
      expect(docAtt.extractedText, contains('ANTIC secret specification content 42.'));

      final imgAtt = await AttachmentProcessor.processFile(
        filePath: imgFile.path,
      );
      expect(imgAtt.kind, PlaygroundAttachmentKind.image);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final adapter = _RecordingOllamaAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final repo = DriftModelRepository(db);
      const wsId = 'ws-pg-att';

      const conn = ProviderConnection(
        id: 'conn-ollama',
        workspaceId: wsId,
        kind: ProviderKind.ollama,
        name: 'Ollama',
        endpointUrl: 'http://127.0.0.1:11434',
        requestTemplate: ProviderRequestTemplateKind.ollamaChat,
        isConnected: true,
      );
      await repo.saveProvider(conn);

      final textOnlyModel = WorkspaceModel(
        id: 'm-text',
        workspaceId: wsId,
        name: 'llama3.2:3b',
        modelIdentifier: 'llama3.2:3b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        providerConnectionId: conn.id,
        createdAt: DateTime.now(),
      );
      final visionModel = WorkspaceModel(
        id: 'm-vision',
        workspaceId: wsId,
        name: 'llava:7b',
        modelIdentifier: 'llava:7b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        providerConnectionId: conn.id,
        createdAt: DateTime.now(),
      );
      await repo.saveModel(textOnlyModel);
      await repo.saveModel(visionModel);

      // Compatible model finder recommends visionModel for image attachments.
      final compat = ModelCapabilitiesResolver.findCompatibleModels(
        allModels: [textOnlyModel, visionModel],
        attachments: [imgAtt],
        providers: [conn],
      );
      expect(compat.map((m) => m.id), ['m-vision']);

      final container = ProviderContainer(
        overrides: [
          modelRepositoryProvider.overrideWithValue(repo),
          modelAcquisitionServiceProvider.overrideWithValue(
            ModelAcquisitionService(dio),
          ),
          modelProviderGatewayProvider.overrideWithValue(
            ModelProviderGateway(dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(
        modelHubControllerProvider(wsId),
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);
      final ctrl = container.read(modelHubControllerProvider(wsId).notifier);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Sending image to text-only model fails clearly (never silently discarded).
      await ctrl.sendPlaygroundPrompt(
        model: textOnlyModel,
        prompt: 'Describe this',
        systemPrompt: '',
        temperature: 0.7,
        attachments: [imgAtt],
        mode: PlaygroundMode.rawModel,
      );
      expect(
        container.read(modelHubControllerProvider(wsId)).playgroundError,
        contains('does not support image inputs'),
      );
      expect(adapter.requests, isEmpty);

      // Sending document + image to vision model sends BOTH extracted text and base64 image.
      await ctrl.sendPlaygroundPrompt(
        model: visionModel,
        prompt: 'Summarize both',
        systemPrompt: '',
        temperature: 0.7,
        attachments: [docAtt, imgAtt],
        mode: PlaygroundMode.rawModel,
      );
      expect(
        container.read(modelHubControllerProvider(wsId)).playgroundError,
        isNull,
      );
      final streamReqs = adapter.requests
          .where((r) => r['stream'] == true)
          .toList();
      expect(streamReqs, hasLength(1));
      final sentMsg =
          (streamReqs.first['messages'] as List<dynamic>).last
              as Map<String, dynamic>;
      expect(
        sentMsg['content'].toString(),
        contains('ANTIC secret specification content 42.'),
      );
      expect((sentMsg['images'] as List<dynamic>), hasLength(1));

      // Error spawned inline after the failed turn; attachments persist on the second turn.
      final storedMsgs = container
          .read(modelHubControllerProvider(wsId))
          .activePlaygroundMessages;
      expect(storedMsgs[1].role, 'error');
      expect(storedMsgs[2].attachments, hasLength(2));
    },
  );

  test('TTS service supports voice listing, play, pause, resume, and stop', () async {
    final tts = _FakeTtsService();
    addTearDown(tts.dispose);

    final voices = await tts.listVoices();
    expect(voices, hasLength(2));

    await tts.speak(
      messageId: 'msg-1',
      text: 'Hello from ANTIC.',
      voiceId: voices.first.id,
      rate: 1.25,
    );
    expect(tts.state.status, TtsPlaybackStatus.playing);
    expect(tts.state.activeMessageId, 'msg-1');
    expect(tts.state.rate, 1.25);

    await tts.pause();
    expect(tts.state.status, TtsPlaybackStatus.paused);

    await tts.resume();
    expect(tts.state.status, TtsPlaybackStatus.playing);

    await tts.stop();
    expect(tts.state.status, TtsPlaybackStatus.idle);
    expect(tts.state.activeMessageId, isNull);
  });
}
