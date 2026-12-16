import 'dart:convert';
import 'dart:io';

import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/model/model_hub_controller.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/media/media_generation.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/media/managed_diffusers_adapter.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_acquisition_service.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/persistence/drift_app_prefs_store.dart';
import 'package:antic/infrastructure/runtime/hardware_detector.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:antic/presentation/studio/widgets/model_playground_view.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

class _StubRuntimeEnv extends DefaultManagedRuntimeEnvironment {
  _StubRuntimeEnv(super.dio, this._baseDir);
  final String _baseDir;

  @override
  Future<String> defaultBaseDirectory() async => _baseDir;
}

void main() {
  late Directory tempRoot;
  late AppDatabase db;
  late HttpServer server;

  setUp(() async {
    HttpOverrides.global = null;
    tempRoot = await Directory.systemTemp.createTemp('antic_img_e2e_');
    db = AppDatabase(NativeDatabase.memory());

    // Local HTTP server acting as BOTH HF file host AND ANTIC Managed Diffusers worker
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final jobs = <String, Map<String, dynamic>>{};

    server.listen((HttpRequest req) async {
      final path = req.uri.path;
      if (path.startsWith('/hf/')) {
        final content = path.endsWith('model_index.json')
            ? '{"_class_name": "ZImagePipeline"}'
            : 'fake-safetensors-weights';
        req.response
          ..headers.contentType = ContentType.binary
          ..add(utf8.encode(content));
        await req.response.close();
        return;
      }
      if (path == '/health') {
        req.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'ok': true,
            'status': 'healthy',
            'torch_version': '2.5.1+cu124',
            'diffusers_version': '0.32.2',
            'device': 'cuda',
            'cuda_available': true,
          }));
        await req.response.close();
        return;
      }
      if (path == '/load' || path == '/health-inference') {
        req.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'ok': true, 'device': 'cuda'}));
        await req.response.close();
        return;
      }
      if (path == '/generate') {
        final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
        final outDir = body['output_dir'] as String;
        final outFile = File(p.join(outDir, 'z_image_out.png'));
        await outFile.parent.create(recursive: true);
        // 1x1 valid PNG
        await outFile.writeAsBytes(base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        ));
        jobs['job-img-1'] = {
          'job_id': 'job-img-1',
          'status': 'completed',
          'stage': 'Completed',
          'progress': 1.0,
          'output_paths': [outFile.path],
        };
        req.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'ok': true, 'job_id': 'job-img-1'}));
        await req.response.close();
        return;
      }
      if (path.startsWith('/jobs/')) {
        req.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(jobs['job-img-1']));
        await req.response.close();
        return;
      }
      req.response.statusCode = 404;
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await db.close();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('1-5 & 8-10: Acquire multi-file image model -> register -> load -> generate in chat -> survive restart', () async {
    final baseUrl = 'http://127.0.0.1:${server.port}';
    final wsDir = await Directory(p.join(tempRoot.path, 'ws_test')).create(recursive: true);
    final modelsDir = await Directory(p.join(wsDir.path, 'models')).create(recursive: true);
    final ws = Workspace(
      id: 'ws-1',
      name: 'Test Workspace',
      deployment: DeploymentType.local,
      location: wsDir.path,
      status: ConnectionStatus.ready,
      createdAt: DateTime(2026),
      lastUsedAt: DateTime(2026),
    );

    final dio = Dio();
    final repo = DriftModelRepository(db);
    final prefs = DriftAppPrefsStore(db);

    // Pre-seed intact managed runtime manifest on disk pointing to loopback test server
    final rtDir = await Directory(p.join(tempRoot.path, 'runtimes', 'antic-diffusers-v1')).create(recursive: true);
    final pyFile = File(p.join(rtDir.path, 'python.exe'))..writeAsStringSync('py');
    final wkFile = File(p.join(rtDir.path, 'worker.py'))..writeAsStringSync('wk');
    File(p.join(rtDir.path, 'runtime_manifest.json')).writeAsStringSync('{}');
    await prefs.write(
      'managed_runtime_state_v1',
      jsonEncode({
        'runtimeId': 'antic-diffusers-v1',
        'version': '1.0.0',
        'status': 'installed_stopped',
        'backend': 'cuda124',
        'installPath': rtDir.path,
        'pythonExecutable': pyFile.path,
        'workerScriptPath': wkFile.path,
        'endpointUrl': baseUrl,
        'port': server.port,
      }),
    );

    final rtMgr = ManagedRuntimeManager(
      dio: dio,
      prefsStore: prefs,
      hardwareDetector: HardwareDetector(
        commandRunner: (exe, args, {timeout = const Duration(seconds: 8)}) async =>
            const CommandExecResult(exitCode: 1, stdout: '', stderr: ''),
      ),
      environment: _StubRuntimeEnv(dio, tempRoot.path),
      port: server.port,
    );
    await rtMgr.initialize();

    final container = ProviderContainer(
      overrides: [
        appPrefsStoreProvider.overrideWithValue(prefs),
        modelRepositoryProvider.overrideWithValue(repo),
        modelAcquisitionServiceProvider.overrideWithValue(ModelAcquisitionService(dio)),
        managedRuntimeManagerProvider.overrideWithValue(rtMgr),
        managedDiffusersMediaAdapterProvider.overrideWithValue(
          ManagedDiffusersMediaAdapter(dio, rtMgr),
        ),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(modelHubControllerProvider(ws.id).notifier);
    // Allow initial _load microtask to complete
    await Future<void>.delayed(const Duration(milliseconds: 30));

    // Also register a normal text model to verify both coexist in the registry
    await repo.saveModel(
      WorkspaceModel(
        id: 'text-qwen',
        workspaceId: ws.id,
        name: 'qwen3.5:4b',
        modelIdentifier: 'qwen3.5:4b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        inferenceStatus: InferenceConfigStatus.ready,
        createdAt: DateTime(2026),
      ),
    );

    // 1 & 2. Acquire multi-file image model repository preserving nested layout
    final acquired = await ctrl.acquireHuggingFaceRepository(
      workspace: ws,
      repoId: 'Tongyi-MAI/Z-Image-Turbo',
      targetDirectory: modelsDir.path,
      metadata: const HfRepoMetadata(
        repoId: 'Tongyi-MAI/Z-Image-Turbo',
        pipelineTag: 'text-to-image',
        pipelineClassName: 'ZImagePipeline',
        architecture: 'ZImagePipeline',
        hasModelIndex: true,
        verified: true,
      ),
      files: [
        RemoteModelArtifact(
          name: 'model_index.json',
          path: 'model_index.json',
          downloadUrl: '$baseUrl/hf/model_index.json',
          sizeBytes: 34,
          format: ModelFormat.other,
          isCompanion: true,
        ),
        RemoteModelArtifact(
          name: 'model.safetensors',
          path: 'transformer/model.safetensors',
          downloadUrl: '$baseUrl/hf/transformer/model.safetensors',
          sizeBytes: 24,
          format: ModelFormat.safetensors,
        ),
      ],
    );
    expect(acquired, isNotNull);
    expect(acquired!.name, 'Z-Image-Turbo');
    expect(File(p.join(acquired.localPath, 'model_index.json')).existsSync(), isTrue);
    expect(File(p.join(acquired.localPath, 'transformer', 'model.safetensors')).existsSync(), isTrue);
    expect(
      ModelModalityCapability.decodeSet(acquired.capabilitiesJson),
      contains(ModelModalityCapability.imageGeneration),
    );
    // 3. Automatically linked to ANTIC Managed Runtime under the hood
    expect(acquired.providerConnectionId, isNotNull);
    // Honest initial status (not prematurely Ready until loaded/validated)
    expect(acquired.inferenceStatus, InferenceConfigStatus.configurationRequired);

    // 4. Load & validate image model -> becomes Ready
    final readyModel = await ctrl.loadAndValidateImageModel(acquired);
    expect(readyModel.inferenceStatus, InferenceConfigStatus.ready);

    // 5. Appears in regular Model Registry alongside text model
    final regModels = await repo.listModels(ws.id);
    expect(regModels.map((m) => m.name), containsAll(['qwen3.5:4b', 'Z-Image-Turbo']));

    // 8 & 9. Generate actual image directly in Model Playground chat conversation
    await ctrl.sendPlaygroundPrompt(
      model: readyModel,
      prompt: 'Emerald geometric tower at dusk',
      systemPrompt: '',
      temperature: 0.7,
      workspaceRootPath: wsDir.path,
      imageParams: const PlaygroundImageParams(
        width: 1024,
        height: 1024,
        steps: 8,
        cfgScale: 0.0,
        seed: 42,
        supportsNegativePrompt: false,
      ),
    );

    final hubState = container.read(modelHubControllerProvider(ws.id));
    final assistantMsg = hubState.activePlaygroundMessages
        .where((m) => m.role == 'assistant')
        .lastOrNull;
    expect(assistantMsg, isNotNull);
    expect(assistantMsg!.modelRef, 'Z-Image-Turbo');
    expect(assistantMsg.attachments.length, 1);
    expect(assistantMsg.attachments.first.kind, PlaygroundAttachmentKind.image);
    expect(File(assistantMsg.attachments.first.path).existsSync(), isTrue);

    // 10. Simulate ANTIC restart -> image model & generated conversation persist
    final freshRepo = DriftModelRepository(db);
    final persistedModels = await freshRepo.listModels(ws.id);
    final persistedImg = persistedModels.firstWhere((m) => m.name == 'Z-Image-Turbo');
    expect(persistedImg.inferenceStatus, InferenceConfigStatus.ready);
    expect(persistedImg.providerConnectionId, isNotNull);
  });

  testWidgets('6 & 7: Selecting image model shows adaptive image controls in chat; selecting text model hides them', (tester) async {
    final ws = Workspace(
      id: 'ws-ui',
      name: 'UI Test',
      deployment: DeploymentType.local,
      location: tempRoot.path,
      status: ConnectionStatus.ready,
      createdAt: DateTime(2026),
      lastUsedAt: DateTime(2026),
    );
    final textModel = WorkspaceModel(
      id: 'm-text',
      workspaceId: ws.id,
      name: 'qwen3.5:4b',
      modelIdentifier: 'qwen3.5:4b',
      category: ModelCategory.endpointExposed,
      source: ModelAcquisitionSource.ollamaLibrary,
      format: ModelFormat.ollamaBlob,
      providerConnectionId: 'p-ollama',
      capabilitiesJson: ModelModalityCapability.encodeSet(const {
        ModelModalityCapability.textGeneration,
      }),
      inferenceStatus: InferenceConfigStatus.ready,
      createdAt: DateTime(2026),
    );
    final imageModel = WorkspaceModel(
      id: 'm-img',
      workspaceId: ws.id,
      name: 'Z-Image-Turbo',
      modelIdentifier: 'Tongyi-MAI/Z-Image-Turbo',
      sourceRepo: 'Tongyi-MAI/Z-Image-Turbo',
      category: ModelCategory.localArtifact,
      source: ModelAcquisitionSource.huggingFace,
      format: ModelFormat.safetensors,
      architecture: 'ZImagePipeline',
      capabilitiesJson: ModelModalityCapability.encodeSet(const {
        ModelModalityCapability.imageGeneration,
      }),
      inferenceStatus: InferenceConfigStatus.ready,
      createdAt: DateTime(2026),
    );

    final repo = DriftModelRepository(db);
    await repo.saveModel(textModel);
    await repo.saveModel(imageModel);

    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [modelRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final hub = ref.watch(modelHubControllerProvider(ws.id));
                final ctrl = ref.read(modelHubControllerProvider(ws.id).notifier);
                return ModelPlaygroundView(
                  workspace: ws,
                  hub: hub,
                  controller: ctrl,
                  initialModelId: imageModel.id,
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pumpAndSettle();

    // Image model selected -> Image Generation badge appears inside chat!
    expect(find.byKey(const ValueKey('pg-image-mode-badge')), findsOneWidget);

    // Open contextual settings popup -> Image Generation Settings appear,
    // and Z-Image Turbo hides unsupported Guidance Scale & Negative prompt!
    await tester.tap(find.byKey(const ValueKey('playground-settings-trigger')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pg-image-controls')), findsOneWidget);
    expect(find.text('Guidance Scale'), findsNothing);
    expect(find.text('Negative prompt'), findsNothing);

    // Switch to text model -> Image Generation badge & controls disappear!
    await tester.tap(find.text('qwen3.5:4b'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pg-image-mode-badge')), findsNothing);
    expect(find.byKey(const ValueKey('pg-image-controls')), findsNothing);
    expect(find.text('Temperature'), findsOneWidget);
  });
}
