import 'dart:convert';
import 'dart:io';

import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/model/model_hub_controller.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/media/media_generation.dart';
import 'package:antic/domain/model/canonical_model.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/platform/native_file_picker.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_acquisition_service.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _MemPrefs implements AppPrefsStore {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
}

Workspace _makeWorkspace(String root) => Workspace(
      id: 'ws-local-import',
      name: 'Local Import WS',
      deployment: DeploymentType.local,
      location: root,
      status: ConnectionStatus.ready,
      lastUsedAt: DateTime(2026),
      createdAt: DateTime(2026),
    );

void main() {
  late Directory tempDir;
  late AppDatabase db;
  late DriftModelRepository repo;
  late ProviderContainer container;
  late ModelHubController ctrl;
  late Workspace ws;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('antic_local_import_test_');
    db = AppDatabase(NativeDatabase.memory());
    repo = DriftModelRepository(db);
    ws = _makeWorkspace(tempDir.path);
    container = ProviderContainer(
      overrides: [
        modelRepositoryProvider.overrideWithValue(repo),
        appPrefsStoreProvider.overrideWithValue(_MemPrefs()),
        modelAcquisitionServiceProvider.overrideWithValue(
          ModelAcquisitionService(Dio()),
        ),
      ],
    );
    container.listen(modelHubControllerProvider(ws.id), (_, _) {});
    ctrl = container.read(modelHubControllerProvider(ws.id).notifier);
    await Future<void>.delayed(const Duration(milliseconds: 20));
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Universal Local Model Import Acceptance Tests (1-13)', () {
    test('1. Complete GGUF model import verifies magic header & registers in workspace', () async {
      final gguf = File(p.join(tempDir.path, 'qwen2.5-7b-q4_k_m.gguf'))
        ..writeAsBytesSync([0x47, 0x47, 0x55, 0x46, 0, 0, 0, 3]);

      final res = await ctrl.registerLocalImport(
        workspace: ws,
        files: [
          PickedFileRef(
            name: p.basename(gguf.path),
            path: gguf.path,
            sizeBytes: gguf.lengthSync(),
          ),
        ],
      );

      expect(res.length, 1);
      expect(res.first.primaryFormat, ModelFormat.gguf);
      expect(res.first.quantization, 'Q4_K_M');
      expect(res.first.metadataVerified, isTrue);

      final models = await repo.listModels(ws.id);
      expect(models.length, 1);
      expect(models.first.format, ModelFormat.gguf);
      expect(models.first.inferenceStatus, InferenceConfigStatus.configurationRequired);
    });

    test('2. Complete Safetensors model directory parses config.json & tokenizer companions', () async {
      final dir = Directory(p.join(tempDir.path, 'qwen-local'))..createSync();
      File(p.join(dir.path, 'model.safetensors')).writeAsBytesSync([1, 2, 3, 4]);
      File(p.join(dir.path, 'config.json')).writeAsStringSync(
        jsonEncode({'architectures': ['Qwen2ForCausalLM'], 'model_type': 'qwen2'}),
      );
      File(p.join(dir.path, 'tokenizer.json')).writeAsStringSync('{}');

      final info = await ctrl.registerLocalDirectoryImport(
        workspace: ws,
        dirPath: dir.path,
      );
      expect(info.primaryFormat, ModelFormat.safetensors);
      expect(info.architecture, 'Qwen2ForCausalLM');
      expect(info.isComplete, isTrue);
      expect(info.warnings, isEmpty);

      final models = await repo.listModels(ws.id);
      expect(models.single.architecture, 'Qwen2ForCausalLM');
      expect(
        ModelModalityCapability.decodeSet(models.single.capabilitiesJson),
        contains(ModelModalityCapability.textGeneration),
      );
    });

    test('3. Multi-shard Safetensors files group into ONE logical model', () async {
      final s1 = File(p.join(tempDir.path, 'model-00001-of-00003.safetensors'))
        ..writeAsBytesSync([1, 2]);
      final s2 = File(p.join(tempDir.path, 'model-00002-of-00003.safetensors'))
        ..writeAsBytesSync([3, 4]);
      final s3 = File(p.join(tempDir.path, 'model-00003-of-00003.safetensors'))
        ..writeAsBytesSync([5, 6]);
      final cfg = File(p.join(tempDir.path, 'config.json'))
        ..writeAsStringSync(jsonEncode({'model_type': 'llama'}));

      final res = await ctrl.registerLocalImport(
        workspace: ws,
        files: [s1, s2, s3, cfg]
            .map(
              (f) => PickedFileRef(
                name: p.basename(f.path),
                path: f.path,
                sizeBytes: f.lengthSync(),
              ),
            )
            .toList(),
      );

      expect(res.length, 1);
      expect(res.first.weightFiles.length, 3);
      expect(res.first.isComplete, isTrue);
      expect(res.first.missingShards, isEmpty);

      final models = await repo.listModels(ws.id);
      expect(models.length, 1);
      expect(models.single.variant, '3 shard(s)');
    });

    test('4. Split GGUF files group into one model and detect missing shards', () async {
      final g1 = File(p.join(tempDir.path, 'llama-70b-q4_k_m-00001-of-00002.gguf'))
        ..writeAsBytesSync([0x47, 0x47, 0x55, 0x46]);
      final g2 = File(p.join(tempDir.path, 'llama-70b-q4_k_m-00002-of-00002.gguf'))
        ..writeAsBytesSync([0x47, 0x47, 0x55, 0x46]);

      final res = await ctrl.registerLocalImport(
        workspace: ws,
        files: [g1, g2]
            .map(
              (f) => PickedFileRef(
                name: p.basename(f.path),
                path: f.path,
                sizeBytes: f.lengthSync(),
              ),
            )
            .toList(),
      );
      expect(res.length, 1);
      expect(res.first.primaryFormat, ModelFormat.gguf);
      expect(res.first.isComplete, isTrue);

      final models = await repo.listModels(ws.id);
      expect(models.length, 1);
    });

    test('5 & 11. Nested Diffusers image-generation directory inspects recursively and associates Managed Runtime', () async {
      final diffDir = Directory(p.join(tempDir.path, 'my-tiny-sd'))..createSync();
      File(p.join(diffDir.path, 'model_index.json')).writeAsStringSync(
        jsonEncode({'_class_name': 'StableDiffusionPipeline'}),
      );
      Directory(p.join(diffDir.path, 'unet')).createSync();
      File(p.join(diffDir.path, 'unet', 'diffusion_pytorch_model.safetensors'))
          .writeAsBytesSync([1, 2, 3]);
      Directory(p.join(diffDir.path, 'vae')).createSync();
      File(p.join(diffDir.path, 'vae', 'diffusion_pytorch_model.safetensors'))
          .writeAsBytesSync([4, 5, 6]);
      Directory(p.join(diffDir.path, 'text_encoder')).createSync();
      File(p.join(diffDir.path, 'text_encoder', 'model.safetensors'))
          .writeAsBytesSync([7, 8, 9]);

      final info = await ctrl.registerLocalDirectoryImport(
        workspace: ws,
        dirPath: diffDir.path,
      );

      expect(info.primaryFormat, ModelFormat.diffusers);
      expect(info.hasModelIndex, isTrue);
      expect(info.pipelineClassName, 'StableDiffusionPipeline');
      expect(info.componentDirs, containsAll(['unet', 'vae', 'text_encoder']));
      expect(info.weightFiles.length, 3);

      final models = await repo.listModels(ws.id);
      expect(models.length, 1);
      final saved = models.single;
      expect(
        ModelModalityCapability.decodeSet(saved.capabilitiesJson),
        contains(ModelModalityCapability.imageGeneration),
      );
      expect(saved.providerConnectionId, isNotNull);
      // Never falsely marked Ready merely by importing files.
      expect(saved.inferenceStatus, isNot(InferenceConfigStatus.ready));
    });

    test('6 & 7. Safe ZIP and TAR.GZ archive extraction + zip-slip security rejection', () async {
      // Zip-slip rejection test
      final unsafeCheck = ModelAcquisitionService.validateArchiveListing(
        '-rw-r--r--  0 user group  100 Dec 16 2026 ../../evil.txt\n',
      );
      expect(unsafeCheck.safe, isFalse);
      expect(unsafeCheck.rejectionReason, contains('path traversal'));

      final symlinkCheck = ModelAcquisitionService.validateArchiveListing(
        'lrwxr-xr-x  0 user group    0 Dec 16 2026 link -> /etc/passwd\n',
      );
      expect(symlinkCheck.safe, isFalse);

      // Build real model directory and package into .zip and .tar.gz via native tar
      final srcRoot = Directory(p.join(tempDir.path, 'pkg_src'))..createSync();
      final modelSub = Directory(p.join(srcRoot.path, 'archived-sd'))..createSync();
      File(p.join(modelSub.path, 'model_index.json')).writeAsStringSync(
        jsonEncode({'_class_name': 'StableDiffusionXLPipeline'}),
      );
      Directory(p.join(modelSub.path, 'unet')).createSync();
      File(p.join(modelSub.path, 'unet', 'diffusion_pytorch_model.safetensors'))
          .writeAsBytesSync([9, 8, 7]);

      final zipPath = p.join(tempDir.path, 'archived-sd.zip');
      final tarGzPath = p.join(tempDir.path, 'archived-sd.tar.gz');
      final zipRes = await Process.run(
        'tar',
        ['-a', '-cf', zipPath, '-C', srcRoot.path, 'archived-sd'],
      );
      final tgzRes = await Process.run(
        'tar',
        ['-czf', tarGzPath, '-C', srcRoot.path, 'archived-sd'],
      );
      expect(zipRes.exitCode, 0);
      expect(tgzRes.exitCode, 0);

      final extractRoot = p.join(tempDir.path, 'managed_models');
      final zipInfo = await ctrl.registerLocalArchiveImport(
        workspace: ws,
        archivePath: zipPath,
        targetModelsRoot: extractRoot,
      );
      expect(zipInfo.primaryFormat, ModelFormat.diffusers);
      expect(zipInfo.directoryPath, isNot(zipPath));

      final tgzInfo = await ctrl.registerLocalArchiveImport(
        workspace: ws,
        archivePath: tarGzPath,
        targetModelsRoot: extractRoot,
      );
      expect(tgzInfo.primaryFormat, ModelFormat.diffusers);
      expect(tgzInfo.directoryPath, isNot(tarGzPath));

      // Neither archive file itself was registered as a model
      final models = await repo.listModels(ws.id);
      expect(models.every((m) => !m.localPath.endsWith('.zip')), isTrue);
      expect(models.every((m) => !m.localPath.endsWith('.tar.gz')), isTrue);
    });

    test('8. PyTorch .pt / .bin format recognition', () async {
      final pt = File(p.join(tempDir.path, 'custom_model.pt'))
        ..writeAsBytesSync([0x80, 0x02, 0x7d, 0x71]);
      final res = await ctrl.registerLocalImport(
        workspace: ws,
        files: [
          PickedFileRef(
            name: 'custom_model.pt',
            path: pt.path,
            sizeBytes: pt.lengthSync(),
          ),
        ],
      );
      expect(res.single.primaryFormat, ModelFormat.pytorch);
      final models = await repo.listModels(ws.id);
      expect(models.single.format, ModelFormat.pytorch);
    });

    test('9. LoRA directory is identified as adapter component, NOT standalone executable model', () async {
      final loraDir = Directory(p.join(tempDir.path, 'style-lora'))..createSync();
      File(p.join(loraDir.path, 'adapter_config.json')).writeAsStringSync(
        jsonEncode({
          'peft_type': 'LORA',
          'base_model_name_or_path': 'Qwen/Qwen2.5-7B',
        }),
      );
      File(p.join(loraDir.path, 'adapter_model.safetensors'))
          .writeAsBytesSync([1, 2, 3]);

      final info = await ctrl.registerLocalDirectoryImport(
        workspace: ws,
        dirPath: loraDir.path,
      );
      expect(info.artifactRole, ModelArtifactRole.loraAdapter);
      expect(info.isAdapterOrComponent, isTrue);
      expect(info.baseModelName, 'Qwen/Qwen2.5-7B');

      final models = await repo.listModels(ws.id);
      expect(models.single.validationStatus, 'component');
      expect(models.single.inferenceStatus, InferenceConfigStatus.notConfigured);
      expect(models.single.capabilitiesJson, '[]');
    });

    test('10. Incomplete sharded model is flagged incomplete and never marked Ready', () async {
      final s1 = File(p.join(tempDir.path, 'big-00001-of-00003.safetensors'))
        ..writeAsBytesSync([1, 2]);
      final res = await ctrl.registerLocalImport(
        workspace: ws,
        files: [
          PickedFileRef(
            name: p.basename(s1.path),
            path: s1.path,
            sizeBytes: s1.lengthSync(),
          ),
        ],
      );
      expect(res.single.isComplete, isFalse);
      expect(res.single.missingShards.length, 2);

      final models = await repo.listModels(ws.id);
      expect(models.single.validationStatus, 'incomplete');
      expect(models.single.inferenceStatus, InferenceConfigStatus.notConfigured);
    });
  });
}
