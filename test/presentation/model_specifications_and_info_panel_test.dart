import 'dart:io';

import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/model/model_hub_controller.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_specification.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/runtime/managed_runtime.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/media/managed_diffusers_adapter.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_acquisition_service.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/runtime/hardware_detector.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:antic/presentation/studio/widgets/model_info_panel.dart';
import 'package:antic/presentation/studio/widgets/model_playground_view.dart';
import 'package:antic/presentation/studio/widgets/models_hub_view.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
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

class _StubRuntimeManager extends ManagedRuntimeManager {
  _StubRuntimeManager()
      : super(
          dio: Dio(),
          prefsStore: _MemPrefs(),
          hardwareDetector: HardwareDetector(
            commandRunner: (exe, args, {timeout = const Duration(seconds: 8)}) async =>
                const CommandExecResult(exitCode: 1, stdout: '', stderr: ''),
          ),
        );

  int startCalls = 0;

  @override
  ManagedRuntimeState get state => const ManagedRuntimeState(
        status: ManagedRuntimeStatus.runningHealthy,
        endpointUrl: 'http://127.0.0.1:18420',
      );

  @override
  Future<ManagedRuntimeHealth> start() async {
    startCalls++;
    return const ManagedRuntimeHealth(
      healthy: true,
      torchVersion: '2.5.1',
      diffusersVersion: '0.32.2',
      device: 'cpu',
      message: 'Stub worker healthy',
    );
  }
}

Workspace _makeWorkspace() => Workspace(
      id: 'ws-specs',
      name: 'Specs Workspace',
      deployment: DeploymentType.local,
      location: Directory.systemTemp.path,
      status: ConnectionStatus.ready,
      lastUsedAt: DateTime(2026),
      createdAt: DateTime(2026),
    );

void main() {
  final tinySd = WorkspaceModel(
    id: 'm-tiny-sd',
    workspaceId: 'ws-specs',
    name: 'tiny-sd',
    modelIdentifier: 'segmind/tiny-sd',
    sourceRepo: 'segmind/tiny-sd',
    category: ModelCategory.localArtifact,
    source: ModelAcquisitionSource.huggingFace,
    format: ModelFormat.safetensors,
    capabilitiesJson: '["image_generation"]',
    inferenceStatus: InferenceConfigStatus.ready,
    validationStatus: 'verified',
    createdAt: DateTime(2026),
  );

  final visionLlm = WorkspaceModel(
    id: 'm-vlm',
    workspaceId: 'ws-specs',
    name: 'llama3.2-vision:11b',
    modelIdentifier: 'llama3.2-vision:11b',
    category: ModelCategory.endpointExposed,
    source: ModelAcquisitionSource.ollamaLibrary,
    format: ModelFormat.ollamaBlob,
    capabilitiesJson: '["text_generation","image_input"]',
    inferenceStatus: InferenceConfigStatus.ready,
    validationStatus: 'verified',
    createdAt: DateTime(2026),
  );

  final zImageTurbo = WorkspaceModel(
    id: 'm-z-turbo',
    workspaceId: 'ws-specs',
    name: 'Z-Image-Turbo',
    modelIdentifier: 'Tongyi-MAI/Z-Image-Turbo',
    sourceRepo: 'Tongyi-MAI/Z-Image-Turbo',
    category: ModelCategory.localArtifact,
    source: ModelAcquisitionSource.huggingFace,
    format: ModelFormat.safetensors,
    capabilitiesJson: '["image_generation"]',
    createdAt: DateTime(2026),
  );

  final undocumentedLocal = WorkspaceModel(
    id: 'm-local-raw',
    workspaceId: 'ws-specs',
    name: 'custom-weights.gguf',
    modelIdentifier: 'custom-weights.gguf',
    category: ModelCategory.localArtifact,
    source: ModelAcquisitionSource.localImport,
    format: ModelFormat.gguf,
    capabilitiesJson: '["text_generation"]',
    createdAt: DateTime(2026),
  );

  group('Model Capabilities, Specifications & Parameter Validation', () {
    test('1. Tiny-SD exposes actual capabilities and 1-20 sampling step range', () {
      final spec = ModelSpecificationResolver.resolve(tinySd);
      expect(spec.architecture, contains('Tiny-SD'));
      expect(spec.publisher, 'segmind');
      expect(spec.inputModalities.map((e) => e.name), contains('Text Prompt'));
      expect(spec.outputModalities.map((e) => e.name), contains('Image (PNG)'));
      expect(
        spec.unsupportedCapabilities.any((u) => u.contains('Image-to-Image')),
        isTrue,
      );
      expect(
        spec.unsupportedCapabilities.any((u) => u.contains('Image understanding')),
        isTrue,
      );

      final stepsParam = spec.parameters.firstWhere((p) => p.name == 'steps');
      expect(stepsParam.minValue, 1);
      expect(stepsParam.maxValue, 20);
      expect(stepsParam.defaultValue, '20');

      // No image-to-image strength parameter exposed for Tiny-SD
      expect(spec.parameters.where((p) => p.name == 'denoise_strength'), isEmpty);

      // Official HF model card link resolved
      expect(
        spec.documentationLinks.any(
          (l) => l.url == 'https://huggingface.co/segmind/tiny-sd',
        ),
        isTrue,
      );
    });

    test('2. Exceeding Tiny-SD max steps (60 > 20) fails validation without silent clamping', () async {
      final errors = ModelSpecificationResolver.validateImageGenerationParams(
        model: tinySd,
        steps: 60,
        cfgScale: 7.5,
        negativePrompt: '',
        batchSize: 1,
        denoiseStrength: 0.75,
        hasReferenceImage: false,
      );
      expect(errors, isNotEmpty);
      expect(errors.first, contains('60'));
      expect(errors.first, contains('20'));
      expect(errors.first, contains('1–20'));

      // Controller rejects before starting runtime
      final db = AppDatabase(NativeDatabase.memory());
      final repo = DriftModelRepository(db);
      final stubRuntime = _StubRuntimeManager();
      final dio = Dio();
      final container = ProviderContainer(
        overrides: [
          modelRepositoryProvider.overrideWithValue(repo),
          appPrefsStoreProvider.overrideWithValue(_MemPrefs()),
          modelAcquisitionServiceProvider.overrideWithValue(
            ModelAcquisitionService(dio),
          ),
          managedRuntimeManagerProvider.overrideWithValue(stubRuntime),
          managedDiffusersMediaAdapterProvider.overrideWithValue(
            ManagedDiffusersMediaAdapter(dio, stubRuntime),
          ),
        ],
      );
      final sub = container.listen(
        modelHubControllerProvider('ws-specs'),
        (_, _) {},
      );
      addTearDown(() async {
        sub.close();
        container.dispose();
        await db.close();
      });

      final ctrl = container.read(modelHubControllerProvider('ws-specs').notifier);
      await ctrl.sendPlaygroundPrompt(
        model: tinySd,
        prompt: 'A quiet forest',
        systemPrompt: '',
        temperature: 0.7,
        imageParams: const PlaygroundImageParams(
          width: 512,
          height: 512,
          steps: 60,
          cfgScale: 7.5,
        ),
      );

      expect(stubRuntime.startCalls, 0);
      final msgs = container
          .read(modelHubControllerProvider('ws-specs'))
          .activePlaygroundMessages;
      final errMsg = msgs.where((m) => m.role == 'error').firstOrNull;
      expect(errMsg, isNotNull);
      expect(errMsg!.content, contains('exceeds'));
      expect(errMsg.content, contains('1–20'));
    });

    test('3. Vision-language model distinguishes image input from image generation', () {
      final spec = ModelSpecificationResolver.resolve(visionLlm);
      expect(
        spec.inputModalities.any((e) => e.name.contains('Images')),
        isTrue,
      );
      expect(spec.outputModalities.map((e) => e.name), contains('Text'));
      expect(
        spec.outputModalities.any((e) => e.name.contains('Image (PNG)')),
        isFalse,
      );
      expect(
        spec.unsupportedCapabilities.any((u) => u.contains('Image generation')),
        isTrue,
      );
      expect(
        spec.documentationLinks.any(
          (l) => l.url == 'https://ollama.com/library/llama3.2-vision',
        ),
        isTrue,
      );
    });

    test('4 & 5. Z-Image-Turbo exposes only its actual parameters (no negative prompt, no CFG)', () {
      final spec = ModelSpecificationResolver.resolve(zImageTurbo);
      final paramNames = spec.parameters.map((p) => p.name).toSet();
      expect(paramNames, contains('steps'));
      expect(paramNames, isNot(contains('negative_prompt')));
      expect(paramNames, isNot(contains('cfg_scale')));
      expect(paramNames, isNot(contains('denoise_strength')));

      final stepsParam = spec.parameters.firstWhere((p) => p.name == 'steps');
      expect(stepsParam.maxValue, 16);
      expect(stepsParam.defaultValue, '8');
    });

    test('8. Missing documentation is represented honestly without fabricating URLs', () {
      final spec = ModelSpecificationResolver.resolve(undocumentedLocal);
      expect(spec.documentationLinks, isEmpty);
      expect(spec.documentationNotice, isNotNull);
      expect(spec.documentationNotice!, contains('No upstream repository'));
    });
  });

  group('Model Information Panel & UI Integration', () {
    testWidgets('6 & 8. ModelInfoPanel displays specs, opens doc URL, and shows missing-doc notice', (tester) async {
      final openedUrls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModelInfoPanel(
              model: tinySd,
              onOpenUrl: (url) async => openedUrls.add(url),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('tiny-sd'), findsOneWidget);
      expect(find.text('Text-to-Image'), findsOneWidget);
      expect(find.text('Sampling Steps'), findsOneWidget);

      final docBtn = find.byKey(
        const ValueKey('open-doc-https://huggingface.co/segmind/tiny-sd'),
      );
      await tester.ensureVisible(docBtn);
      await tester.tap(docBtn);
      await tester.pump();
      expect(openedUrls, ['https://huggingface.co/segmind/tiny-sd']);

      // Verify missing documentation notice on undocumented local model
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ModelInfoPanel(model: undocumentedLocal)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('model-info-doc-notice')), findsOneWidget);
    });

    testWidgets('7. Info panel opens from both Registry and Model Playground, and T2I hides attach button', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftModelRepository(db);
      final ws = _makeWorkspace();
      await repo.saveModel(tinySd);
      await repo.saveModel(visionLlm);

      final stubRuntime = _StubRuntimeManager();
      final dio = Dio();

      // 1) Open from Workspace Model Registry
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelRepositoryProvider.overrideWithValue(repo),
            appPrefsStoreProvider.overrideWithValue(_MemPrefs()),
            modelAcquisitionServiceProvider.overrideWithValue(
              ModelAcquisitionService(dio),
            ),
            managedRuntimeManagerProvider.overrideWithValue(stubRuntime),
            managedDiffusersMediaAdapterProvider.overrideWithValue(
              ManagedDiffusersMediaAdapter(dio, stubRuntime),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: ModelsHubView(workspace: ws)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final regInfoBtn = find.byKey(const ValueKey('registry-model-info-m-tiny-sd'));
      expect(regInfoBtn, findsOneWidget);
      await tester.ensureVisible(regInfoBtn);
      await tester.tap(regInfoBtn);
      await tester.pumpAndSettle();
      expect(find.text('Sampling Steps'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('model-info-close')));
      await tester.pumpAndSettle();

      // 2) Open from Model Playground header & verify T2I hides attach button
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelRepositoryProvider.overrideWithValue(repo),
            appPrefsStoreProvider.overrideWithValue(_MemPrefs()),
            modelAcquisitionServiceProvider.overrideWithValue(
              ModelAcquisitionService(dio),
            ),
            managedRuntimeManagerProvider.overrideWithValue(stubRuntime),
            managedDiffusersMediaAdapterProvider.overrideWithValue(
              ManagedDiffusersMediaAdapter(dio, stubRuntime),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (ctx, ref, _) {
                  final hub = ref.watch(modelHubControllerProvider(ws.id));
                  final ctrl = ref.read(modelHubControllerProvider(ws.id).notifier);
                  return ModelPlaygroundView(
                    workspace: ws,
                    hub: hub,
                    controller: ctrl,
                    initialModelId: tinySd.id,
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tiny-SD is Text-to-Image only -> attach button must NOT be exposed
      expect(find.byKey(const ValueKey('playground-attach')), findsNothing);

      // Header info button opens ModelInfoPanel
      final pgInfoBtn = find.byKey(const ValueKey('pg-model-info-btn'));
      expect(pgInfoBtn, findsOneWidget);
      await tester.tap(pgInfoBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('OFFICIAL DOCUMENTATION & MODEL CARD'),
        findsOneWidget,
      );
    });
  });
}
