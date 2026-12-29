import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:antic/application/model/model_hub_controller.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/model/inference_compatibility.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/playground/playground_tools.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_acquisition_service.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fake Dio adapter that simulates a live Ollama server:
/// - POST /api/pull (NDJSON with multi-GB weight layer + tiny 512B manifest layer)
/// - GET  /api/tags (returns accurate total size + architecture/params/quant)
/// - POST /api/chat (NDJSON streaming response + captures request history)
class _FakeOllamaAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> chatRequests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final uri = options.uri.toString();

    if (uri.endsWith('/api/pull')) {
      final ndjson = [
        jsonEncode({'status': 'pulling manifest'}),
        jsonEncode({
          'status': 'pulling 6a0746a1ec1a',
          'total': 2019393189,
          'completed': 1009696594,
        }),
        jsonEncode({
          'status': 'pulling 6a0746a1ec1a',
          'total': 2019393189,
          'completed': 2019393189,
        }),
        // Final tiny config layer that previously caused the "0.5 KB" bug:
        jsonEncode({
          'status': 'pulling 966de95ca8a6',
          'total': 512,
          'completed': 512,
        }),
        jsonEncode({'status': 'success'}),
      ].join('\n');

      return ResponseBody(
        Stream.value(Uint8List.fromList(utf8.encode('$ndjson\n'))),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/x-ndjson'],
        },
      );
    }

    if (uri.endsWith('/api/tags')) {
      final payload = jsonEncode({
        'models': [
          {
            'name': 'llama3.2:3b',
            'model': 'llama3.2:3b',
            'size': 2019393189,
            'digest':
                'a80c4f17acd55265feec403c7aef86be0c25983ab279d83f3bcd3abbcb5b8b72',
            'details': {
              'family': 'llama',
              'parameter_size': '3.2B',
              'quantization_level': 'Q4_K_M',
            },
          },
        ],
      });
      return ResponseBody.fromString(
        payload,
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (uri.endsWith('/api/chat')) {
      final body = options.data is Map<String, dynamic>
          ? Map<String, dynamic>.from(options.data as Map<String, dynamic>)
          : jsonDecode(options.data.toString()) as Map<String, dynamic>;
      chatRequests.add(body);

      if (body['stream'] == false) {
        return ResponseBody.fromString(
          jsonEncode({
            'model': body['model'],
            'message': {'role': 'assistant', 'content': 'OK'},
            'done': true,
            'done_reason': 'stop',
            'prompt_eval_count': 6,
            'eval_count': 2,
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }

      final chunks = [
        jsonEncode({
          'model': body['model'],
          'message': {'role': 'assistant', 'content': 'Hello! '},
          'done': false,
        }),
        jsonEncode({
          'model': body['model'],
          'message': {
            'role': 'assistant',
            'content': 'I am Llama 3.2 running locally via Ollama.',
          },
          'done': false,
        }),
        jsonEncode({
          'model': body['model'],
          'message': {'role': 'assistant', 'content': ''},
          'done': true,
          'done_reason': 'stop',
          'prompt_eval_count': 18,
          'eval_count': 12,
        }),
      ].join('\n');

      return ResponseBody(
        Stream.value(Uint8List.fromList(utf8.encode('$chunks\n'))),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/x-ndjson'],
        },
      );
    }

    return ResponseBody.fromString('{"error":"not found"}', 404);
  }

  @override
  void close({bool force = false}) {}
}

Workspace _localWorkspace(String id) {
  final now = DateTime.now();
  return Workspace(
    id: id,
    name: 'Local Test',
    description: '',
    deployment: DeploymentType.local,
    location: r'C:\temp\antic-test',
    status: ConnectionStatus.ready,
    createdAt: now,
    lastUsedAt: now,
  );
}

void main() {
  test(
    'Ollama pull auto-links Ollama engine, records true size, streams Playground chat with history, and persists across restart',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final adapter = _FakeOllamaAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final acq = ModelAcquisitionService(dio);
      final gateway = ModelProviderGateway(dio);
      final repo = DriftModelRepository(db);

      const wsId = 'ws-ollama-e2e';
      final ws = _localWorkspace(wsId);

      final container = ProviderContainer(
        overrides: [
          modelRepositoryProvider.overrideWithValue(repo),
          modelAcquisitionServiceProvider.overrideWithValue(acq),
          modelProviderGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(container.dispose);

      // Keep provider alive and trigger initial async _load().
      final sub = container.listen(
        modelHubControllerProvider(wsId),
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);
      final ctrl = container.read(modelHubControllerProvider(wsId).notifier);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // 1. Pull llama3.2:3b through ANTIC.
      await ctrl.startOllamaPull(
        workspace: ws,
        endpointUrl: 'http://127.0.0.1:11434',
        modelIdentifier: 'llama3.2:3b',
      );
      for (var i = 0; i < 40; i++) {
        if (container.read(modelHubControllerProvider(wsId)).models.isNotEmpty) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }

      final stateAfterPull = container.read(modelHubControllerProvider(wsId));
      expect(stateAfterPull.models, hasLength(1));
      final model = stateAfterPull.models.first;
      expect(model.modelIdentifier, 'llama3.2:3b');
      expect(model.source, ModelAcquisitionSource.ollamaLibrary);
      expect(model.format, ModelFormat.ollamaBlob);
      // Must NOT be 512 bytes (0.5 KB) — must be real 2019393189 bytes (~1.88 GB).
      expect(model.sizeBytes, 2019393189);
      expect(model.architecture, 'llama');
      expect(model.parameterCount, '3.2B');
      expect(model.quantization, 'Q4_K_M');
      expect(model.metadataVerified, isTrue);

      // 2. Automatically associated Ollama inference-engine connection.
      expect(model.providerConnectionId, isNotNull);
      expect(stateAfterPull.providers, hasLength(1));
      final conn = stateAfterPull.providers.first;
      expect(conn.id, model.providerConnectionId);
      expect(conn.kind, ProviderKind.ollama);
      expect(conn.endpointUrl, 'http://127.0.0.1:11434');
      expect(conn.requestTemplate, ProviderRequestTemplateKind.ollamaChat);

      // 3. Open Model Playground and send "Hello, introduce yourself."
      await ctrl.sendPlaygroundPrompt(
        model: model,
        prompt: 'Hello, introduce yourself.',
        systemPrompt: 'Be concise.',
        temperature: 0.7,
        mode: PlaygroundMode.rawModel,
      );

      final stateAfterChat1 = container.read(modelHubControllerProvider(wsId));
      expect(stateAfterChat1.playgroundError, isNull);
      expect(stateAfterChat1.isSendingPlayground, isFalse);
      expect(stateAfterChat1.activePlaygroundMessages, hasLength(2));
      expect(
        stateAfterChat1.activePlaygroundMessages.last.content,
        'Hello! I am Llama 3.2 running locally via Ollama.',
      );

      // Verify native Ollama /api/chat payload included system + user + stream: true
      // (early Turn-1 title generation sends a separate stream: false request first).
      final streamReqs = adapter.chatRequests
          .where((r) => r['stream'] == true)
          .toList();
      expect(streamReqs, hasLength(1));
      expect(streamReqs.first['model'], 'llama3.2:3b');
      expect(streamReqs.first['stream'], isTrue);
      final firstMsgs = streamReqs.first['messages'] as List<dynamic>;
      expect(firstMsgs.first['role'], 'system');
      expect(firstMsgs.first['content'], 'Be concise.');
      expect(firstMsgs.last['role'], 'user');
      expect(firstMsgs.last['content'], 'Hello, introduce yourself.');

      // 4. Send follow-up and verify conversation history is included.
      await ctrl.sendPlaygroundPrompt(
        model: model,
        prompt: 'What model are you?',
        systemPrompt: 'Be concise.',
        temperature: 0.7,
        mode: PlaygroundMode.rawModel,
      );
      final stateAfterChat2 = container.read(modelHubControllerProvider(wsId));
      expect(stateAfterChat2.activePlaygroundMessages, hasLength(4));
      final secondMsgs = adapter.chatRequests.last['messages'] as List<dynamic>;
      // system + user1 + assistant1 + user2
      expect(secondMsgs.length, 4);
      expect(secondMsgs[1]['content'], 'Hello, introduce yourself.');
      expect(
        secondMsgs[2]['content'],
        'Hello! I am Llama 3.2 running locally via Ollama.',
      );
      expect(secondMsgs[3]['content'], 'What model are you?');

      // 5. Simulate ANTIC restart: brand-new ProviderContainer against same DB.
      final restarted = ProviderContainer(
        overrides: [
          modelRepositoryProvider.overrideWithValue(DriftModelRepository(db)),
          modelAcquisitionServiceProvider.overrideWithValue(acq),
          modelProviderGatewayProvider.overrideWithValue(gateway),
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

      final reloadedState = restarted.read(modelHubControllerProvider(wsId));
      expect(reloadedState.models, hasLength(1));
      expect(reloadedState.providers, hasLength(1));
      final reloaded = reloadedState.models.first;
      expect(reloaded.providerConnectionId, conn.id);

      // Usable immediately after restart without creating duplicate provider credentials.
      await restarted
          .read(modelHubControllerProvider(wsId).notifier)
          .sendPlaygroundPrompt(
            model: reloaded,
            prompt: 'Still there?',
            systemPrompt: '',
            temperature: 0.7,
            mode: PlaygroundMode.rawModel,
          );
      final finalState = restarted.read(modelHubControllerProvider(wsId));
      expect(finalState.playgroundError, isNull);
      expect(finalState.providers, hasLength(1));
    },
  );

  test(
    'Auto-heals pre-existing Ollama model missing providerConnectionId on load',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final adapter = _FakeOllamaAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final repo = DriftModelRepository(db);
      const wsId = 'ws-heal';

      // Insert a legacy unlinked Ollama model (simulating the user's prior pull).
      await repo.saveModel(
        WorkspaceModel(
          id: 'legacy-llama',
          workspaceId: wsId,
          name: 'llama3.2:3b',
          modelIdentifier: 'llama3.2:3b',
          category: ModelCategory.endpointExposed,
          source: ModelAcquisitionSource.ollamaLibrary,
          format: ModelFormat.ollamaBlob,
          localPath: 'ollama://http://127.0.0.1:11434/llama3.2:3b',
          sizeBytes: 512,
          providerConnectionId: null,
          createdAt: DateTime.now(),
        ),
      );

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

      for (var i = 0; i < 40; i++) {
        final s = container.read(modelHubControllerProvider(wsId));
        if (s.models.isNotEmpty && s.models.first.providerConnectionId != null) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }

      final healedState = container.read(modelHubControllerProvider(wsId));
      final healed = healedState.models.first;
      expect(healed.providerConnectionId, isNotNull);
      expect(healed.sizeBytes, 2019393189);
      expect(healed.architecture, 'llama');
      expect(healed.parameterCount, '3.2B');
      expect(healed.quantization, 'Q4_K_M');

      await container
          .read(modelHubControllerProvider(wsId).notifier)
          .sendPlaygroundPrompt(
            model: healed,
            prompt: 'Hello, introduce yourself.',
            systemPrompt: '',
            temperature: 0.7,
            mode: PlaygroundMode.rawModel,
          );
      final afterChat = container.read(modelHubControllerProvider(wsId));
      expect(afterChat.playgroundError, isNull);
      expect(
        afterChat.activePlaygroundMessages.last.content,
        'Hello! I am Llama 3.2 running locally via Ollama.',
      );
    },
  );

  test(
    'Post-acquisition inference workflow: compatibility recommendations, explicit statuses, and real inference verification',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final adapter = _FakeOllamaAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final repo = DriftModelRepository(db);
      const wsId = 'ws-post-acq';
      final ws = _localWorkspace(wsId);

      // 1. Compatibility analyzer recommendations by format & source.
      final onnxModel = WorkspaceModel(
        id: 'm-onnx',
        workspaceId: wsId,
        name: 'phi-3-onnx',
        modelIdentifier: 'phi-3-onnx',
        category: ModelCategory.localArtifact,
        source: ModelAcquisitionSource.huggingFace,
        format: ModelFormat.onnx,
        architecture: 'phi3',
        createdAt: DateTime.now(),
      );
      final onnxReport = InferenceCompatibilityAnalyzer.analyze(onnxModel);
      expect(onnxReport.autoPreselectedBySource, isFalse);
      expect(onnxReport.recommendedKind, ProviderKind.openaiCompatible);
      expect(onnxReport.isCompatibleWith(ProviderKind.ollama), isFalse);
      expect(onnxReport.isCompatibleWith(ProviderKind.openaiCompatible), isTrue);

      final ggufModel = WorkspaceModel(
        id: 'm-gguf',
        workspaceId: wsId,
        name: 'qwen2.5-coder.gguf',
        modelIdentifier: 'qwen2.5-coder.gguf',
        category: ModelCategory.localArtifact,
        source: ModelAcquisitionSource.localImport,
        format: ModelFormat.gguf,
        architecture: 'qwen2',
        createdAt: DateTime.now(),
      );
      final ggufReport = InferenceCompatibilityAnalyzer.analyze(ggufModel);
      expect(ggufReport.autoPreselectedBySource, isFalse);
      expect(ggufReport.recommendedKind, ProviderKind.ollama);
      expect(ggufReport.isCompatibleWith(ProviderKind.lmStudio), isTrue);

      await repo.saveModel(onnxModel);
      await repo.saveModel(ggufModel);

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

      // 2. Pull Ollama model -> pendingInferenceConfigModelId set, NOT yet Ready until tested.
      await ctrl.startOllamaPull(
        workspace: ws,
        endpointUrl: 'http://127.0.0.1:11434',
        modelIdentifier: 'llama3.2:3b',
      );
      for (var i = 0; i < 40; i++) {
        final s = container.read(modelHubControllerProvider(wsId));
        if (s.models.any((m) => m.modelIdentifier == 'llama3.2:3b')) break;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }

      final hub = container.read(modelHubControllerProvider(wsId));
      final ollamaModel = hub.models.firstWhere(
        (m) => m.modelIdentifier == 'llama3.2:3b',
      );
      expect(hub.pendingInferenceConfigModelId, ollamaModel.id);
      expect(
        ollamaModel.inferenceStatus,
        InferenceConfigStatus.configurationRequired,
      );

      // 3. Real inference test succeeds -> marks Ready.
      final tested = await ctrl.testModelInference(ollamaModel);
      expect(tested.inferenceStatus, InferenceConfigStatus.ready);

      // 4. Assigning incompatible engine (Ollama) to ONNX model -> Incompatible.
      final ollamaConn = container
          .read(modelHubControllerProvider(wsId))
          .providers
          .firstWhere((p) => p.kind == ProviderKind.ollama);
      final incompat = await ctrl.assignInferenceEngine(
        model: onnxModel,
        providerConnectionId: ollamaConn.id,
      );
      expect(incompat.inferenceStatus, InferenceConfigStatus.incompatible);

      // 5. Inline local engine setup for GGUF -> unreachable endpoint marks Unavailable (never fakes Ready).
      final unavail = await ctrl.configureLocalInferenceEngine(
        model: ggufModel,
        engineKind: ProviderKind.lmStudio,
        endpointUrl: 'http://127.0.0.1:9999/v1',
        runTest: true,
      );
      expect(unavail.inferenceStatus, InferenceConfigStatus.unavailable);
    },
  );
}
