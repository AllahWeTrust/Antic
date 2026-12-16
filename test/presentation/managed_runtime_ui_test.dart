import 'dart:convert';

import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/model/canonical_model.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/runtime/hardware_profile.dart';
import 'package:antic/domain/runtime/managed_runtime.dart';
import 'package:antic/infrastructure/model/model_acquisition_service.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:antic/presentation/studio/widgets/managed_runtime_section.dart';
import 'package:dio/dio.dart';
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

class _StubHfAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final url = options.uri.toString();
    if (url.startsWith('https://huggingface.co/api/models?')) {
      return ResponseBody.fromString(
        jsonEncode([
          {
            'id': 'org/custom-image-model',
            'author': 'org',
            'downloads': 5000,
            'likes': 120,
            'pipeline_tag': 'text-to-image',
            'library_name': 'diffusers',
          },
          {
            'id': 'org/custom-video-model',
            'author': 'org',
            'downloads': 3000,
            'likes': 90,
            'pipeline_tag': 'text-to-video',
            'library_name': 'diffusers',
          },
        ]),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }
    if (url == 'https://huggingface.co/api/models/org/custom-image-model') {
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'org/custom-image-model',
          'sha': 'img12345',
          'pipeline_tag': 'text-to-image',
          'library_name': 'diffusers',
          'siblings': [
            {'rfilename': 'model_index.json'},
            {'rfilename': 'unet/diffusion_pytorch_model.safetensors'},
          ],
        }),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }
    if (url == 'https://huggingface.co/api/models/org/custom-video-model') {
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'org/custom-video-model',
          'sha': 'vid98765',
          'pipeline_tag': 'text-to-video',
          'library_name': 'diffusers',
          'siblings': [
            {'rfilename': 'model_index.json'},
            {'rfilename': 'transformer/model.safetensors'},
          ],
        }),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }
    if (url == 'https://huggingface.co/api/models/org/only-lora') {
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'org/only-lora',
          'sha': 'lora0001',
          'pipeline_tag': 'text-to-image',
          'tags': ['lora'],
          'siblings': [
            {'rfilename': 'adapter_config.json'},
            {'rfilename': 'lora.safetensors'},
          ],
        }),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }
    if (url.endsWith('/model_index.json')) {
      final isVid = url.contains('video');
      return ResponseBody.fromString(
        jsonEncode({
          '_class_name': isVid ? 'WanPipeline' : 'StableDiffusionXLPipeline',
        }),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }
    return ResponseBody.fromString('{}', 404);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('1 & 8: Runtime panel has zero model recommendations and focuses strictly on runtime infrastructure', (tester) async {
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
    final assessment = HardwareCompatibilityAnalyzer.assess(hw);
    final rtState = ManagedRuntimeState(
      status: ManagedRuntimeStatus.notInstalled,
      hardwareProfile: hw,
      assessment: assessment,
    );

    final mgr = ManagedRuntimeManager(dio: Dio(), prefsStore: _MemPrefs());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          managedRuntimeManagerProvider.overrideWithValue(mgr),
          managedRuntimeStateProvider.overrideWith((ref) => Stream.value(rtState)),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ManagedRuntimeSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Infrastructure controls present
    expect(find.byKey(const ValueKey('managed-runtime-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('managed-rt-install-btn')), findsOneWidget);
    expect(find.text('Diagnostics'), findsOneWidget);

    // Zero hardcoded model recommendations
    expect(find.textContaining('Compatible Image/Video Models'), findsNothing);
    expect(find.textContaining('Z-Image'), findsNothing);
    expect(find.textContaining('FLUX'), findsNothing);
    expect(find.textContaining('SDXL'), findsNothing);
    expect(find.textContaining('Wan 2.2'), findsNothing);
    expect(find.textContaining('LTX-Video'), findsNothing);
  });

  test('2-7: HF search, equal inspection of image, video (pending validation), and unsupported repos', () async {
    final dio = Dio()..httpClientAdapter = _StubHfAdapter();
    final acq = ModelAcquisitionService(dio);

    // 2. Search operational
    final results = await acq.searchHuggingFace(
      'custom',
      filter: const HfSearchFilter(query: 'custom'),
    );
    expect(results.length, 2);

    // 3. Image repo inspectable
    final imgMeta = await acq.inspectHuggingFaceRepo('org/custom-image-model');
    expect(imgMeta.verified, isTrue);
    expect(imgMeta.pipelineClassName, 'StableDiffusionXLPipeline');
    expect(imgMeta.capabilityProfile!.outputs, {ModelOutputModality.image});
    expect(imgMeta.capabilityProfile!.artifactRole.isStandalone, isTrue);

    // 4 & 5. Video repo (pending validation) is equally inspectable!
    final vidMeta = await acq.inspectHuggingFaceRepo('org/custom-video-model');
    expect(vidMeta.verified, isTrue);
    expect(vidMeta.pipelineClassName, 'WanPipeline');
    expect(vidMeta.capabilityProfile!.outputs, {ModelOutputModality.video});
    expect(vidMeta.capabilityProfile!.artifactRole.isStandalone, isTrue);

    // 7. Unsupported (non-standalone LoRA) is inspectable with clear explanation
    final loraMeta = await acq.inspectHuggingFaceRepo('org/only-lora');
    expect(loraMeta.verified, isTrue);
    expect(loraMeta.capabilityProfile!.artifactRole, ModelArtifactRole.loraAdapter);
    expect(loraMeta.capabilityProfile!.artifactRole.isStandalone, isFalse);
  });
}
