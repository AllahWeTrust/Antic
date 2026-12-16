import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/runtime/hardware_profile.dart';
import 'package:antic/domain/runtime/managed_runtime.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:antic/presentation/studio/widgets/models_hub_view.dart';
import 'package:antic/presentation/studio/widgets/studio_settings_view.dart';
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

Workspace _makeWorkspace({
  String id = 'ws-test',
  DeploymentType deployment = DeploymentType.local,
  String location = 'C:/antic/workspaces/test',
}) => Workspace(
  id: id,
  name: 'Test Workspace',
  deployment: deployment,
  location: location,
  status: ConnectionStatus.ready,
  lastUsedAt: DateTime(2026),
  createdAt: DateTime(2026),
);

ManagedRuntimeState _sampleRuntimeState() {
  final hw = HardwareProfile(
    osName: 'windows',
    osVersion: 'Windows 11',
    cpuArch: 'x86_64',
    cpuCores: 16,
    totalRamMb: 32768,
    availableRamMb: 24000,
    availableDiskBytes: 120 * 1024 * 1024 * 1024,
    gpus: const [
      GpuDeviceInfo(
        name: 'NVIDIA GeForce RTX 4070',
        vendor: GpuVendor.nvidia,
        vramMb: 12288,
        driverVersion: '566.36',
        maxCudaVersion: '12.7',
      ),
    ],
    detectedAt: DateTime(2026),
  );
  return ManagedRuntimeState(
    status: ManagedRuntimeStatus.notInstalled,
    hardwareProfile: hw,
    assessment: HardwareCompatibilityAnalyzer.assess(hw),
  );
}

void main() {
  testWidgets(
    'ModelsHubView preserves all 5 acquisition sources, removes runtime card from acquisition, and shows all modalities in one scrollable registry without modality filter chips',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftModelRepository(db);
      final ws = _makeWorkspace();
      final now = DateTime(2026);

      // Register models across ALL modalities & acquisition sources:
      // 1. Ollama Text model (native ollama:// storage preserved)
      await repo.saveModel(
        WorkspaceModel(
          id: 'm-text',
          workspaceId: ws.id,
          name: 'qwen3.5:4b',
          modelIdentifier: 'qwen3.5:4b',
          category: ModelCategory.endpointExposed,
          source: ModelAcquisitionSource.ollamaLibrary,
          format: ModelFormat.ollamaBlob,
          quantization: 'Q4_K_M',
          localPath: 'ollama://http://127.0.0.1:11434/qwen3.5:4b',
          capabilitiesJson: '["text_generation","tool_calling"]',
          inferenceStatus: InferenceConfigStatus.ready,
          validationStatus: 'verified',
          createdAt: now,
        ),
      );
      // 2. Hugging Face Image Generation model (installed/unvalidated -> not falsely Ready)
      await repo.saveModel(
        WorkspaceModel(
          id: 'm-image',
          workspaceId: ws.id,
          name: 'Tongyi-MAI/Z-Image-Turbo',
          modelIdentifier: 'Tongyi-MAI/Z-Image-Turbo',
          category: ModelCategory.localArtifact,
          source: ModelAcquisitionSource.huggingFace,
          format: ModelFormat.safetensors,
          sourceRepo: 'Tongyi-MAI/Z-Image-Turbo',
          localPath: 'C:/antic/models/z-image-turbo',
          capabilitiesJson: '["image_generation"]',
          inferenceStatus: InferenceConfigStatus.notConfigured,
          validationStatus: 'acquired',
          createdAt: now,
        ),
      );
      // 3. Hugging Face Video Generation model
      await repo.saveModel(
        WorkspaceModel(
          id: 'm-video',
          workspaceId: ws.id,
          name: 'Lightricks/LTX-Video',
          modelIdentifier: 'Lightricks/LTX-Video',
          category: ModelCategory.localArtifact,
          source: ModelAcquisitionSource.huggingFace,
          format: ModelFormat.safetensors,
          sourceRepo: 'Lightricks/LTX-Video',
          localPath: 'C:/antic/models/ltx-video',
          capabilitiesJson: '["text_to_video"]',
          inferenceStatus: InferenceConfigStatus.notConfigured,
          validationStatus: 'acquired',
          createdAt: now,
        ),
      );
      // 4. Direct URL Audio model
      await repo.saveModel(
        WorkspaceModel(
          id: 'm-audio',
          workspaceId: ws.id,
          name: 'whisper-large-v3',
          modelIdentifier: 'whisper-large-v3',
          category: ModelCategory.localArtifact,
          source: ModelAcquisitionSource.directUrl,
          format: ModelFormat.gguf,
          sourceRepo: 'https://example.com/whisper-large-v3.bin',
          localPath: 'C:/antic/models/whisper-large-v3.bin',
          capabilitiesJson: '["audio_understanding"]',
          inferenceStatus: InferenceConfigStatus.ready,
          validationStatus: 'verified',
          createdAt: now,
        ),
      );

      final mgr = ManagedRuntimeManager(dio: Dio(), prefsStore: _MemPrefs());
      final rtState = _sampleRuntimeState();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelRepositoryProvider.overrideWithValue(repo),
            managedRuntimeManagerProvider.overrideWithValue(mgr),
            managedRuntimeStateProvider.overrideWith(
              (ref) => Stream.value(rtState),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: ModelsHubView(workspace: ws)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1 & 2: All 5 acquisition sources preserved in Local acquisition tab
      expect(find.text('Ollama'), findsWidgets);
      expect(find.text('Hugging Face'), findsWidgets);
      expect(find.text('GitHub'), findsWidgets);
      expect(find.text('Direct URL'), findsWidgets);
      expect(find.text('Local Import'), findsWidgets);

      // 6: No runtime management card appears in acquisition
      expect(find.byKey(const ValueKey('managed-runtime-panel')), findsNothing);

      // 5: No modality filter buttons remain in Workspace Model Registry
      expect(find.byKey(const ValueKey('registry-filter-all')), findsNothing);
      expect(find.byKey(const ValueKey('registry-filter-text')), findsNothing);
      expect(find.byKey(const ValueKey('registry-filter-image')), findsNothing);
      expect(find.byKey(const ValueKey('registry-filter-audio')), findsNothing);
      expect(find.byKey(const ValueKey('registry-filter-video')), findsNothing);

      // 3 & 4: All registered models (text, image, video, audio) appear in one
      // continuous scrollable registry list
      final registryCard = find.byKey(
        const ValueKey('workspace-model-registry-card'),
      );
      expect(registryCard, findsOneWidget);
      expect(
        find.descendant(of: registryCard, matching: find.text('4 registered')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: registryCard, matching: find.text('qwen3.5:4b')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: registryCard,
          matching: find.text('Tongyi-MAI/Z-Image-Turbo'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: registryCard,
          matching: find.text('Lightricks/LTX-Video'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: registryCard,
          matching: find.text('whisper-large-v3'),
        ),
        findsOneWidget,
      );

      // 9 & 10: Persistence across restart + Ollama storage preserved +
      // unvalidated models not falsely marked Ready
      final restartedRepo = DriftModelRepository(db);
      final persisted = await restartedRepo.listModels(ws.id);
      expect(persisted.length, 4);
      final persistedOllama = persisted.firstWhere((m) => m.id == 'm-text');
      expect(
        persistedOllama.localPath,
        'ollama://http://127.0.0.1:11434/qwen3.5:4b',
      );
      final persistedImage = persisted.firstWhere((m) => m.id == 'm-image');
      expect(persistedImage.inferenceStatus, InferenceConfigStatus.notConfigured);
      final persistedVideo = persisted.firstWhere((m) => m.id == 'm-video');
      expect(persistedVideo.inferenceStatus, InferenceConfigStatus.notConfigured);
    },
  );

  testWidgets(
    'StudioSettingsView exposes runtime management & diagnostics and respects Local vs Self-Hosted deployment boundaries',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final mgr = ManagedRuntimeManager(dio: Dio(), prefsStore: _MemPrefs());
      final rtState = _sampleRuntimeState();
      final localWs = _makeWorkspace(deployment: DeploymentType.local);

      // Local workspace -> local host runtime controls & diagnostics
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPrefsStoreProvider.overrideWithValue(_MemPrefs()),
            managedRuntimeManagerProvider.overrideWithValue(mgr),
            managedRuntimeStateProvider.overrideWith(
              (ref) => Stream.value(rtState),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: StudioSettingsView(workspace: localWs)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Inference Runtimes & Diagnostics'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('managed-runtime-panel')),
        findsOneWidget,
      );
      expect(find.text('Diagnostics'), findsOneWidget);

      // Self-hosted workspace -> remote server boundary notice, no local install button
      final remoteWs = _makeWorkspace(
        id: 'ws-remote',
        deployment: DeploymentType.custom,
        location: 'https://ai.internal.corp',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPrefsStoreProvider.overrideWithValue(_MemPrefs()),
            managedRuntimeManagerProvider.overrideWithValue(mgr),
            managedRuntimeStateProvider.overrideWith(
              (ref) => Stream.value(rtState),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: StudioSettingsView(workspace: remoteWs)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('managed-runtime-panel')),
        findsOneWidget,
      );
      expect(
        find.text('Self-Hosted Server Inference Runtimes'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('managed-rt-install-btn')), findsNothing);
      expect(find.textContaining('https://ai.internal.corp'), findsOneWidget);
    },
  );
}
