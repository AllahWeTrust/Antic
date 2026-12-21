import 'package:antic/domain/model/canonical_model.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/runtime/hardware_profile.dart';
import 'package:antic/domain/runtime/model_compatibility_registry.dart';
import 'package:antic/domain/runtime/model_workflow_resolver.dart';
import 'package:antic/infrastructure/model/model_acquisition_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const gb = 1024 * 1024 * 1024;

  group('Qwen-Image-2512 (Comfy-Org/Qwen-Image_ComfyUI)', () {
    const repoId = 'Comfy-Org/Qwen-Image_ComfyUI';
    final files = <WorkflowFileEntry>[
      const WorkflowFileEntry(
        path: 'split_files/diffusion_models/qwen_image_2512_fp8_e4m3fn.safetensors',
        sizeBytes: 20 * gb,
      ),
      const WorkflowFileEntry(
        path: 'split_files/diffusion_models/qwen_image_2512_bf16.safetensors',
        sizeBytes: 40 * gb,
      ),
      const WorkflowFileEntry(
        path: 'split_files/text_encoders/qwen_2.5_vl_7b_fp8_scaled.safetensors',
        sizeBytes: 9 * gb,
      ),
      const WorkflowFileEntry(
        path: 'split_files/text_encoders/qwen_2.5_vl_7b_bf16.safetensors',
        sizeBytes: 15 * gb,
      ),
      const WorkflowFileEntry(
        path: 'split_files/vae/qwen_image_vae.safetensors',
        sizeBytes: 1 * gb,
      ),
      const WorkflowFileEntry(
        path: 'split_files/loras/qwen_image_lightning_lora.safetensors',
        sizeBytes: 512 * 1024 * 1024,
      ),
    ];

    test('classifies as Image (Text-to-Image, Image Editing), never Text -> Text', () {
      final profile = ModelCapabilityClassifier.classify(
        repoOrIdentifier: repoId,
        filePaths: files.map((f) => f.path).toList(),
      );

      expect(profile.artifactRole, ModelArtifactRole.standaloneModel);
      expect(profile.artifactRole.isStandalone, isTrue);
      expect(profile.outputs, contains(ModelOutputModality.image));
      expect(profile.outputs, isNot(contains(ModelOutputModality.text)));
      expect(profile.inputs, contains(ModelInputModality.text));
      expect(profile.inputs, contains(ModelInputModality.image));
    });

    test('resolves FP8 mandatory dependencies and never selects BF16 by default', () {
      final plan = ModelWorkflowResolver.resolve(
        repoId: repoId,
        files: files,
        hasComfyUiConnected: false,
      );

      expect(plan.canonicalModelName, 'Qwen-Image-2512');
      expect(plan.recommendedFramework, 'ComfyUI');
      expect(plan.standalone, isTrue);
      expect(plan.selectedPrecision, 'FP8');

      final mandatoryPaths = plan.mandatoryDependencies.map((d) => d.path).toList();
      expect(
        mandatoryPaths,
        containsAll([
          'split_files/diffusion_models/qwen_image_2512_fp8_e4m3fn.safetensors',
          'split_files/text_encoders/qwen_2.5_vl_7b_fp8_scaled.safetensors',
          'split_files/vae/qwen_image_vae.safetensors',
        ]),
      );
      expect(mandatoryPaths.length, 3);
      expect(mandatoryPaths.any((p) => p.contains('bf16')), isFalse);

      // BF16 files are classified as optional variants, not mandatory.
      expect(
        plan.optionalDependencies.map((d) => d.path),
        contains('split_files/diffusion_models/qwen_image_2512_bf16.safetensors'),
      );
      // LoRA is classified separately.
      expect(
        plan.loraDependencies.map((d) => d.path),
        contains('split_files/loras/qwen_image_lightning_lora.safetensors'),
      );
      // Complete mandatory installation size = 20 + 9 + 1 = 30 GB.
      expect(plan.mandatoryInstallBytes, 30 * gb);
      // Separated runtime compatibility: recognized model, clear ComfyUI reason.
      expect(plan.runtimeExecutableNow, isFalse);
      expect(plan.runtimeCompatibilityReason.toLowerCase(), contains('comfyui'));
    });

    test('selectEssentialDiffusersFiles picks only the 3 mandatory FP8 files', () {
      final artifacts = <RemoteModelArtifact>[
        for (final f in files)
          RemoteModelArtifact(
            name: f.path.split('/').last,
            path: f.path,
            downloadUrl: 'https://huggingface.co/$repoId/resolve/main/${f.path}',
            sizeBytes: f.sizeBytes,
            format: ModelFormat.safetensors,
          ),
      ];

      final essential = ModelAcquisitionService.selectEssentialDiffusersFiles(
        artifacts,
        repoId: repoId,
      );

      expect(essential.length, 3);
      expect(
        essential.map((a) => a.path),
        containsAll([
          'split_files/diffusion_models/qwen_image_2512_fp8_e4m3fn.safetensors',
          'split_files/text_encoders/qwen_2.5_vl_7b_fp8_scaled.safetensors',
          'split_files/vae/qwen_image_vae.safetensors',
        ]),
      );
    });

    test('disk space check and Ready verification gate incomplete installs', () {
      final plan = ModelWorkflowResolver.resolve(
        repoId: repoId,
        files: files,
      );

      // 20 GB free is insufficient for 30 GB + safety margin.
      final tooSmall = plan.checkDiskSpace(20 * gb);
      expect(tooSmall.sufficient, isFalse);
      expect(tooSmall.message.toLowerCase(), contains('insufficient'));

      // 60 GB free is sufficient.
      final enough = plan.checkDiskSpace(60 * gb);
      expect(enough.sufficient, isTrue);

      // Model is NOT Ready when VAE or text encoder is missing.
      expect(
        plan.areAllMandatoryInstalled({
          'split_files/diffusion_models/qwen_image_2512_fp8_e4m3fn.safetensors',
          'split_files/text_encoders/qwen_2.5_vl_7b_fp8_scaled.safetensors',
        }),
        isFalse,
      );

      // Model IS Ready only when all 3 mandatory files exist.
      expect(
        plan.areAllMandatoryInstalled({
          'split_files/diffusion_models/qwen_image_2512_fp8_e4m3fn.safetensors',
          'split_files/text_encoders/qwen_2.5_vl_7b_fp8_scaled.safetensors',
          'split_files/vae/qwen_image_vae.safetensors',
        }),
        isTrue,
      );
    });
  });

  group('LTX-2.5 (Lightricks/LTX-2.5)', () {
    const repoId = 'Lightricks/LTX-2.5';
    final files = <WorkflowFileEntry>[
      const WorkflowFileEntry(
        path: 'ltx-2.5-distilled-fp8.safetensors',
        sizeBytes: 12 * gb,
      ),
      const WorkflowFileEntry(
        path: 'ltx-2.5-dev-bf16.safetensors',
        sizeBytes: 24 * gb,
      ),
      const WorkflowFileEntry(
        path: 'text_encoders/t5xxl_fp8_e4m3fn.safetensors',
        sizeBytes: 5 * gb,
      ),
      const WorkflowFileEntry(
        path: 'vae/ltx_video_vae.safetensors',
        sizeBytes: 1 * gb,
      ),
      const WorkflowFileEntry(
        path: 'audio/ltx_audio_vae_vocoder.safetensors',
        sizeBytes: 1 * gb,
      ),
      const WorkflowFileEntry(
        path: 'loras/ltx-2.5-camera-control-lora.safetensors',
        sizeBytes: 256 * 1024 * 1024,
      ),
      const WorkflowFileEntry(
        path: 'upscalers/ltx-2.5-spatial-upscaler-x2.safetensors',
        sizeBytes: 512 * 1024 * 1024,
      ),
    ];

    test('never classifies repo as LoRA-only when standalone weights exist', () {
      final profile = ModelCapabilityClassifier.classify(
        repoOrIdentifier: repoId,
        filePaths: files.map((f) => f.path).toList(),
      );

      expect(profile.artifactRole, ModelArtifactRole.standaloneModel);
      expect(profile.artifactRole.isStandalone, isTrue);
      expect(profile.inputs, contains(ModelInputModality.text));
      expect(profile.inputs, contains(ModelInputModality.image));
      expect(profile.outputs, contains(ModelOutputModality.video));
      expect(profile.outputs, contains(ModelOutputModality.audio));
    });

    test('distinguishes mandatory, optional, LoRA, auxiliary, auth, and ComfyUI nodes', () {
      final blockedPlan = ModelWorkflowResolver.resolve(
        repoId: repoId,
        files: files,
        isGated: true,
        hasAuthToken: false,
        hasComfyUiConnected: true,
        installedComfyUiNodes: const {'ComfyUI-LTXVideo'},
      );

      expect(blockedPlan.canonicalModelName, 'LTX-2.5');
      expect(blockedPlan.standalone, isTrue);
      expect(blockedPlan.requiresAuthentication, isTrue);
      expect(blockedPlan.authenticationReason.toLowerCase(), contains('gated'));
      expect(blockedPlan.runtimeExecutableNow, isFalse);
      expect(blockedPlan.runtimeCompatibilityReason, contains('LTXVBaseSampler'));
      expect(blockedPlan.runtimeCompatibilityReason, contains('LTXVAudioVAEDecode'));

      // Mandatory components: distilled FP8 model + text encoder + VAE + audio component.
      final mandatoryPaths =
          blockedPlan.mandatoryDependencies.map((d) => d.path).toList();
      expect(
        mandatoryPaths,
        containsAll([
          'ltx-2.5-distilled-fp8.safetensors',
          'text_encoders/t5xxl_fp8_e4m3fn.safetensors',
          'vae/ltx_video_vae.safetensors',
          'audio/ltx_audio_vae_vocoder.safetensors',
        ]),
      );
      expect(mandatoryPaths.any((p) => p.contains('lora')), isFalse);
      expect(mandatoryPaths.any((p) => p.contains('upscaler')), isFalse);
      expect(mandatoryPaths.any((p) => p.contains('dev-bf16')), isFalse);

      // Separated roles:
      expect(
        blockedPlan.optionalDependencies.map((d) => d.path),
        contains('ltx-2.5-dev-bf16.safetensors'),
      );
      expect(
        blockedPlan.loraDependencies.map((d) => d.path),
        contains('loras/ltx-2.5-camera-control-lora.safetensors'),
      );
      expect(
        blockedPlan.auxiliaryDependencies.map((d) => d.path),
        contains('upscalers/ltx-2.5-spatial-upscaler-x2.safetensors'),
      );
      // Complete mandatory size = 12 + 5 + 1 + 1 = 19 GB.
      expect(blockedPlan.mandatoryInstallBytes, 19 * gb);

      // When ComfyUI is connected with all required nodes and HF token is present:
      final readyPlan = ModelWorkflowResolver.resolve(
        repoId: repoId,
        files: files,
        isGated: true,
        hasAuthToken: true,
        hasComfyUiConnected: true,
        installedComfyUiNodes: const {
          'ComfyUI-LTXVideo',
          'LTXVBaseSampler',
          'LTXVAudioVAEDecode',
        },
      );
      expect(readyPlan.runtimeExecutableNow, isTrue);
    });
  });

  group('General classification & registry separation', () {
    test('separates model recognition from Managed Diffusers runtime support', () {
      final profile = HardwareProfile(
        osName: 'windows',
        osVersion: '11',
        cpuArch: 'x86_64',
        cpuCores: 16,
        totalRamMb: 32 * 1024,
        availableRamMb: 24 * 1024,
        availableDiskBytes: 200 * gb,
        gpus: const [
          GpuDeviceInfo(
            name: 'NVIDIA RTX 4080',
            vendor: GpuVendor.nvidia,
            vramMb: 16 * 1024,
            maxCudaVersion: '12.4',
          ),
        ],
        detectedAt: DateTime(2026, 12, 19),
      );
      final hardware = HardwareCompatibilityAnalyzer.assess(profile);

      final qwenEval = ModelCompatibilityRegistry.evaluateForManagedRuntime(
        repoId: 'Comfy-Org/Qwen-Image_ComfyUI',
        hardware: hardware,
      );
      expect(qwenEval.spec, isNotNull);
      expect(qwenEval.spec!.id, 'qwen-image-2512');
      expect(qwenEval.compatible, isFalse);
      expect(qwenEval.executableNow, isFalse);
      expect(qwenEval.blockingIssues.first.toLowerCase(), contains('comfyui'));

      final ltxEval = ModelCompatibilityRegistry.evaluateForManagedRuntime(
        repoId: 'Lightricks/LTX-2.5',
        hardware: hardware,
        isGated: true,
      );
      expect(ltxEval.spec, isNotNull);
      expect(ltxEval.spec!.id, 'ltx-2-5');
      expect(ltxEval.compatible, isFalse);
      expect(ltxEval.executableNow, isFalse);
      expect(ltxEval.blockingIssues.first.toLowerCase(), contains('comfyui'));
      expect(
        ltxEval.warnings.any((w) => w.toLowerCase().contains('gated')),
        isTrue,
      );
    });

    test('groups FP8 and BF16 variants under the same canonical identity', () {
      final fp8 = CanonicalModelResolver.resolve(
        identifier: 'qwen_image_2512_fp8_e4m3fn.safetensors',
      );
      final bf16 = CanonicalModelResolver.resolve(
        identifier: 'qwen_image_2512_bf16.safetensors',
      );
      expect(fp8.canonicalId, bf16.canonicalId);
    });

    test('passe-partout generic resolver handles unseen multimodal repos without hardcoding', () {
      const unseenRepo = 'NewLab/NovaCine-3.0_ComfyUI';
      final unseenFiles = <WorkflowFileEntry>[
        const WorkflowFileEntry(
          path: 'split_files/diffusion_models/novacine_3_distilled_fp8_e4m3fn-00001-of-00002.safetensors',
          sizeBytes: 6 * gb,
        ),
        const WorkflowFileEntry(
          path: 'split_files/diffusion_models/novacine_3_distilled_fp8_e4m3fn-00002-of-00002.safetensors',
          sizeBytes: 6 * gb,
        ),
        const WorkflowFileEntry(
          path: 'split_files/diffusion_models/novacine_3_dev_bf16.safetensors',
          sizeBytes: 24 * gb,
        ),
        const WorkflowFileEntry(
          path: 'split_files/text_encoders/umt5_xxl_fp8_scaled.safetensors',
          sizeBytes: 5 * gb,
        ),
        const WorkflowFileEntry(
          path: 'split_files/text_encoders/umt5_xxl_bf16.safetensors',
          sizeBytes: 10 * gb,
        ),
        const WorkflowFileEntry(
          path: 'split_files/vae/novacine_video_vae.safetensors',
          sizeBytes: 1 * gb,
        ),
        const WorkflowFileEntry(
          path: 'split_files/audio/novacine_audio_vocoder.safetensors',
          sizeBytes: 1 * gb,
        ),
        const WorkflowFileEntry(
          path: 'split_files/loras/novacine_style_lora.safetensors',
          sizeBytes: 200 * 1024 * 1024,
        ),
        const WorkflowFileEntry(
          path: 'split_files/upscalers/novacine_spatial_upscaler.safetensors',
          sizeBytes: 400 * 1024 * 1024,
        ),
      ];

      final plan = ModelWorkflowResolver.resolve(
        repoId: unseenRepo,
        files: unseenFiles,
        tags: const ['text-to-video', 'image-to-video'],
        hasComfyUiConnected: false,
      );

      // Recognized as standalone Video + Audio without any hardcoded repo name.
      expect(plan.standalone, isTrue);
      expect(plan.capabilityProfile.outputs, contains(ModelOutputModality.video));
      expect(plan.capabilityProfile.outputs, contains(ModelOutputModality.audio));
      expect(plan.recommendedFramework, 'ComfyUI');

      // Keeps BOTH shards of distilled FP8 + FP8 text encoder + VAE + audio vocoder;
      // excludes BF16 dev checkpoint, BF16 text encoder, LoRA, and upscaler.
      final mandatory = plan.mandatoryDependencies.map((d) => d.path).toList();
      expect(mandatory.length, 5);
      expect(
        mandatory,
        containsAll([
          'split_files/diffusion_models/novacine_3_distilled_fp8_e4m3fn-00001-of-00002.safetensors',
          'split_files/diffusion_models/novacine_3_distilled_fp8_e4m3fn-00002-of-00002.safetensors',
          'split_files/text_encoders/umt5_xxl_fp8_scaled.safetensors',
          'split_files/vae/novacine_video_vae.safetensors',
          'split_files/audio/novacine_audio_vocoder.safetensors',
        ]),
      );
      expect(mandatory.any((p) => p.contains('bf16')), isFalse);
      expect(mandatory.any((p) => p.contains('lora')), isFalse);
      expect(mandatory.any((p) => p.contains('upscaler')), isFalse);
      expect(plan.mandatoryInstallBytes, 19 * gb);
      expect(plan.runtimeExecutableNow, isFalse);
      expect(plan.runtimeCompatibilityReason.toLowerCase(), contains('comfyui'));
    });
  });
}
