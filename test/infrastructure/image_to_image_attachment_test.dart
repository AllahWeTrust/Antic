import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/model/model_hub_controller.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/model/model_capabilities.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/runtime/managed_runtime.dart';
import 'package:antic/domain/runtime/model_compatibility_registry.dart';
import 'package:antic/infrastructure/media/managed_diffusers_adapter.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_acquisition_service.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/runtime/hardware_detector.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

class _CapturingWorkerAdapter implements HttpClientAdapter {
  _CapturingWorkerAdapter(this.outImagePath);

  final String outImagePath;
  final List<Map<String, dynamic>> generatePayloads = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path.endsWith('/generate') && options.method == 'POST') {
      final body = Map<String, dynamic>.from(options.data as Map);
      generatePayloads.add(body);
      return ResponseBody.fromString(
        jsonEncode({'job_id': 'job-1'}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.path.endsWith('/jobs/job-1') && options.method == 'GET') {
      final last = generatePayloads.last;
      final isImg2Img = last['task'] == 'image_to_image';
      return ResponseBody.fromString(
        jsonEncode({
          'status': 'completed',
          'progress': 1.0,
          'stage': 'Completed',
          'output_paths': [outImagePath],
          'diagnostics': {
            'operation': isImg2Img ? 'image_to_image' : 'text_to_image',
            'reference_image_used': isImg2Img,
            'input_image_path': last['input_image_path'] ?? '',
            'input_image_format': isImg2Img ? 'PNG' : '',
            'input_image_dimensions': isImg2Img ? '600x800' : '',
            'output_image_dimensions': isImg2Img ? '512x680' : '512x512',
            'pipeline_class': isImg2Img
                ? 'StableDiffusionXLImg2ImgPipeline'
                : 'StableDiffusionPipeline',
            'denoise_strength': isImg2Img ? last['denoise_strength'] : null,
          },
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString('{}', 404);
  }

  @override
  void close({bool force = false}) {}
}

WorkspaceModel _makeModel({
  required String id,
  required String name,
  required String identifier,
  ModelCategory category = ModelCategory.localArtifact,
  ModelAcquisitionSource source = ModelAcquisitionSource.huggingFace,
  ModelFormat format = ModelFormat.safetensors,
  String capabilitiesJson = '["image_generation"]',
}) {
  return WorkspaceModel(
    id: id,
    workspaceId: 'ws-test',
    name: name,
    modelIdentifier: identifier,
    category: category,
    source: source,
    format: format,
    localPath: '/tmp/models/$id',
    capabilitiesJson: capabilitiesJson,
    createdAt: DateTime(2026),
  );
}

void main() {
  late Directory tempDir;
  late File samplePhoto;
  late File generatedOut;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('antic_img2img_test_');
    samplePhoto = File('${tempDir.path}/photo.png')
      ..writeAsBytesSync(const [137, 80, 78, 71, 13, 10, 26, 10]);
    generatedOut = File('${tempDir.path}/out_0.png')
      ..writeAsBytesSync(const [137, 80, 78, 71, 13, 10, 26, 10]);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Image Attachment Capability & Image-to-Image Acceptance Tests', () {
    test('1 & 6. Tiny-SD is Text-to-Image only and blocks image attachments before generation', () async {
      final tinySd = _makeModel(
        id: 'm-tiny-sd',
        name: 'tiny-sd',
        identifier: 'segmind/tiny-sd',
      );
      final photoAttachment = PlaygroundAttachment(
        id: 'att-1',
        name: 'photo.png',
        path: samplePhoto.path,
        kind: PlaygroundAttachmentKind.image,
        mimeType: 'image/png',
        sizeBytes: 8,
      );

      // Capability separation check
      final spec = ModelCompatibilityRegistry.resolveImageSpecForModel(
        repoOrId: tinySd.modelIdentifier,
      );
      expect(spec.supportsImageToImage, isFalse);
      expect(
        ModelCapabilitiesResolver.resolveImageInputRole(model: tinySd),
        ModelImageInputRole.unsupported,
      );

      final issues = ModelCapabilitiesResolver.checkAttachmentCompatibility(
        model: tinySd,
        attachments: [photoAttachment],
      );
      expect(issues, isNotEmpty);
      expect(issues.first, contains('text-to-image'));
      expect(issues.first.toLowerCase(), contains('reference-image'));

      // End-to-end controller check: zero calls to managed runtime worker
      final db = AppDatabase(NativeDatabase.memory());
      final repo = DriftModelRepository(db);
      final stubRuntime = _StubRuntimeManager();
      final workerStub = _CapturingWorkerAdapter(generatedOut.path);
      final dio = Dio()..httpClientAdapter = workerStub;
      final adapter = ManagedDiffusersMediaAdapter(dio, stubRuntime);

      final container = ProviderContainer(
        overrides: [
          modelRepositoryProvider.overrideWithValue(repo),
          appPrefsStoreProvider.overrideWithValue(_MemPrefs()),
          modelAcquisitionServiceProvider.overrideWithValue(
            ModelAcquisitionService(dio),
          ),
          managedRuntimeManagerProvider.overrideWithValue(stubRuntime),
          managedDiffusersMediaAdapterProvider.overrideWithValue(adapter),
        ],
      );
      final sub = container.listen(
        modelHubControllerProvider('ws-test'),
        (_, _) {},
      );
      addTearDown(() async {
        sub.close();
        container.dispose();
        await db.close();
      });

      final ctrl = container.read(modelHubControllerProvider('ws-test').notifier);
      await ctrl.sendPlaygroundPrompt(
        model: tinySd,
        prompt: 'Make me drink coffee in this photo',
        systemPrompt: '',
        temperature: 0.7,
        attachments: [photoAttachment],
        workspaceRootPath: tempDir.path,
      );

      expect(workerStub.generatePayloads, isEmpty);
      expect(stubRuntime.startCalls, 0);

      final msgs = container.read(modelHubControllerProvider('ws-test')).activePlaygroundMessages;
      final errorMsg = msgs.where((m) => m.role == 'error').firstOrNull;
      expect(errorMsg, isNotNull);
      expect(errorMsg!.content, contains('text-to-image'));
    });

    test('2 & 3. Compatible image-to-image model receives reference image and confirms diagnostics', () async {
      final sdxlTurbo = _makeModel(
        id: 'm-sdxl-turbo',
        name: 'sdxl-turbo',
        identifier: 'stabilityai/sdxl-turbo',
      );
      final photoAttachment = PlaygroundAttachment(
        id: 'att-2',
        name: 'photo.png',
        path: samplePhoto.path,
        kind: PlaygroundAttachmentKind.image,
        mimeType: 'image/png',
        sizeBytes: 8,
      );

      expect(
        ModelCapabilitiesResolver.resolveImageInputRole(model: sdxlTurbo),
        ModelImageInputRole.imageToImage,
      );
      expect(
        ModelCapabilitiesResolver.checkAttachmentCompatibility(
          model: sdxlTurbo,
          attachments: [photoAttachment],
        ),
        isEmpty,
      );

      final db = AppDatabase(NativeDatabase.memory());
      final repo = DriftModelRepository(db);
      final stubRuntime = _StubRuntimeManager();
      final workerStub = _CapturingWorkerAdapter(generatedOut.path);
      final dio = Dio()..httpClientAdapter = workerStub;
      final adapter = ManagedDiffusersMediaAdapter(dio, stubRuntime);

      final container = ProviderContainer(
        overrides: [
          modelRepositoryProvider.overrideWithValue(repo),
          appPrefsStoreProvider.overrideWithValue(_MemPrefs()),
          modelAcquisitionServiceProvider.overrideWithValue(
            ModelAcquisitionService(dio),
          ),
          managedRuntimeManagerProvider.overrideWithValue(stubRuntime),
          managedDiffusersMediaAdapterProvider.overrideWithValue(adapter),
        ],
      );
      final sub = container.listen(
        modelHubControllerProvider('ws-test'),
        (_, _) {},
      );
      addTearDown(() async {
        sub.close();
        container.dispose();
        await db.close();
      });

      final ctrl = container.read(modelHubControllerProvider('ws-test').notifier);
      await ctrl.sendPlaygroundPrompt(
        model: sdxlTurbo,
        prompt: 'Turn this portrait into a watercolor painting',
        systemPrompt: '',
        temperature: 0.7,
        attachments: [photoAttachment],
        workspaceRootPath: tempDir.path,
        imageParams: const PlaygroundImageParams(
          width: 512,
          height: 512,
          steps: 4,
          cfgScale: 0.0,
          denoiseStrength: 0.65,
        ),
      );

      // Verify actual image-to-image payload reached the worker
      expect(workerStub.generatePayloads.length, 1);
      final payload = workerStub.generatePayloads.first;
      expect(payload['task'], 'image_to_image');
      expect(payload['input_image_path'], samplePhoto.path);
      expect(payload['denoise_strength'], 0.65);

      // Verify assistant reply transparently confirms Image-to-Image + reference applied
      final msgs = container.read(modelHubControllerProvider('ws-test')).activePlaygroundMessages;
      final reply = msgs.where((m) => m.role == 'assistant').firstOrNull;
      expect(reply, isNotNull);
      expect(reply!.content, contains('Image-to-Image'));
      expect(reply.content, contains('reference image applied'));
      expect(reply.content, contains('512×680'));
      expect(reply.attachments.length, 1);

      // Verify developer diagnostics persisted in GeneratedMediaItem.paramsJson
      final savedMedia = await repo.listGeneratedMedia('ws-test');
      expect(savedMedia, isNotEmpty);
      final paramsMap = jsonDecode(savedMedia.first.paramsJson) as Map<String, dynamic>;
      final diag = paramsMap['diagnostics'] as Map<String, dynamic>;
      expect(diag['operation'], 'image_to_image');
      expect(diag['reference_image_used'], isTrue);
      expect(diag['input_image_path'], samplePhoto.path);
      expect(diag['output_image_dimensions'], '512x680');
      expect(diag['pipeline_class'], 'StableDiffusionXLImg2ImgPipeline');
    });

    test('4. Vision-language models resolve Image Understanding separately from Image-to-Image and non-vision LLMs', () {
      final visionLlm = _makeModel(
        id: 'm-vlm',
        name: 'llama3.2-vision',
        identifier: 'llama3.2-vision:11b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        capabilitiesJson: '["text_generation","image_input"]',
      );
      final textOnlyLlm = _makeModel(
        id: 'm-text',
        name: 'llama3.2:3b',
        identifier: 'llama3.2:3b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        capabilitiesJson: '["text_generation"]',
      );
      final photoAttachment = PlaygroundAttachment(
        id: 'att-3',
        name: 'photo.png',
        path: samplePhoto.path,
        kind: PlaygroundAttachmentKind.image,
        mimeType: 'image/png',
        sizeBytes: 8,
      );

      expect(
        ModelCapabilitiesResolver.resolveImageInputRole(model: visionLlm),
        ModelImageInputRole.imageUnderstanding,
      );
      expect(
        ModelCapabilitiesResolver.checkAttachmentCompatibility(
          model: visionLlm,
          attachments: [photoAttachment],
        ),
        isEmpty,
      );

      expect(
        ModelCapabilitiesResolver.resolveImageInputRole(model: textOnlyLlm),
        ModelImageInputRole.unsupported,
      );
      final textIssues = ModelCapabilitiesResolver.checkAttachmentCompatibility(
        model: textOnlyLlm,
        attachments: [photoAttachment],
      );
      expect(textIssues, isNotEmpty);
      expect(textIssues.first, contains('vision-capable'));
    });

    test('5. Text-to-image generation without attachments still succeeds on Tiny-SD', () async {
      final tinySd = _makeModel(
        id: 'm-tiny-sd-t2i',
        name: 'tiny-sd',
        identifier: 'segmind/tiny-sd',
      );

      final db = AppDatabase(NativeDatabase.memory());
      final repo = DriftModelRepository(db);
      final stubRuntime = _StubRuntimeManager();
      final workerStub = _CapturingWorkerAdapter(generatedOut.path);
      final dio = Dio()..httpClientAdapter = workerStub;
      final adapter = ManagedDiffusersMediaAdapter(dio, stubRuntime);

      final container = ProviderContainer(
        overrides: [
          modelRepositoryProvider.overrideWithValue(repo),
          appPrefsStoreProvider.overrideWithValue(_MemPrefs()),
          modelAcquisitionServiceProvider.overrideWithValue(
            ModelAcquisitionService(dio),
          ),
          managedRuntimeManagerProvider.overrideWithValue(stubRuntime),
          managedDiffusersMediaAdapterProvider.overrideWithValue(adapter),
        ],
      );
      final sub = container.listen(
        modelHubControllerProvider('ws-test'),
        (_, _) {},
      );
      addTearDown(() async {
        sub.close();
        container.dispose();
        await db.close();
      });

      final ctrl = container.read(modelHubControllerProvider('ws-test').notifier);
      await ctrl.sendPlaygroundPrompt(
        model: tinySd,
        prompt: 'A minimalist emerald teapot on dark stone',
        systemPrompt: '',
        temperature: 0.7,
        workspaceRootPath: tempDir.path,
        imageParams: const PlaygroundImageParams(
          width: 512,
          height: 512,
          steps: 20,
          cfgScale: 7.5,
        ),
      );

      expect(workerStub.generatePayloads.length, 1);
      final payload = workerStub.generatePayloads.first;
      expect(payload['task'], 'text_to_image');
      expect(payload['input_image_path'], isNull);

      final msgs = container.read(modelHubControllerProvider('ws-test')).activePlaygroundMessages;
      final reply = msgs.where((m) => m.role == 'assistant').firstOrNull;
      expect(reply, isNotNull);
      expect(reply!.content, contains('Text-to-Image'));
      expect(reply.content, isNot(contains('reference image applied')));
    });
  });
}
