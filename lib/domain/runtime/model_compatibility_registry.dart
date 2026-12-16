import '../media/media_generation.dart';
import 'hardware_profile.dart';

enum ModelSupportStatus {
  verifiedOperational('verified_operational', 'Verified & Operational'),
  compatiblePendingValidation(
    'pending_validation',
    'Compatibility Detected (Pending Pipeline Validation)',
  ),
  experimental('experimental', 'Experimental'),
  unsupported('unsupported', 'Unsupported');

  const ModelSupportStatus(this.wireName, this.label);
  final String wireName;
  final String label;

  bool get isExecutableNow =>
      this == ModelSupportStatus.verifiedOperational ||
      this == ModelSupportStatus.experimental;
}

class ModelCompatibilitySpec {
  const ModelCompatibilitySpec({
    required this.id,
    required this.displayName,
    required this.repoId,
    required this.architecture,
    required this.supportedTasks,
    required this.requiredPipeline,
    required this.supportedBackends,
    required this.supportedOs,
    required this.minVramGb,
    required this.recommendedVramGb,
    required this.minRamGb,
    required this.estimatedWeightBytes,
    required this.precisionOptions,
    required this.requiredDependencies,
    required this.fileRoles,
    required this.license,
    required this.supportStatus,
    this.accessRestricted = false,
    this.supportsNegativePrompt = true,
    this.supportsGuidanceScale = true,
    this.supportsImageToImage = false,
    this.defaultSteps = 20,
    this.defaultGuidanceScale = 7.0,
    this.defaultWidth = 1024,
    this.defaultHeight = 1024,
    this.knownLimitations = const [],
  });

  final String id;
  final String displayName;
  final String repoId;
  final String architecture;
  final Set<ModelModalityCapability> supportedTasks;
  final String requiredPipeline;
  final List<ExecutionBackendKind> supportedBackends;
  final List<String> supportedOs;
  final double minVramGb;
  final double recommendedVramGb;
  final double minRamGb;
  final int estimatedWeightBytes;
  final List<String> precisionOptions;
  final List<String> requiredDependencies;
  final Map<String, String> fileRoles;
  final String license;
  final ModelSupportStatus supportStatus;
  final bool accessRestricted;
  final bool supportsNegativePrompt;
  final bool supportsGuidanceScale;
  final bool supportsImageToImage;
  final int defaultSteps;
  final double defaultGuidanceScale;
  final int defaultWidth;
  final int defaultHeight;
  final List<String> knownLimitations;

  bool get isVideoModel =>
      supportedTasks.contains(ModelModalityCapability.textToVideo) ||
      supportedTasks.contains(ModelModalityCapability.imageToVideo);

  bool get isImageModel =>
      supportedTasks.contains(ModelModalityCapability.imageGeneration) ||
      supportedTasks.contains(ModelModalityCapability.imageEditing);
}

class ModelCompatibilityEvaluation {
  const ModelCompatibilityEvaluation({
    required this.compatible,
    required this.executableNow,
    required this.spec,
    required this.summary,
    this.warnings = const [],
    this.blockingIssues = const [],
    this.requiresCpuOffload = false,
  });

  final bool compatible;
  final bool executableNow;
  final ModelCompatibilitySpec? spec;
  final String summary;
  final List<String> warnings;
  final List<String> blockingIssues;
  final bool requiresCpuOffload;
}

/// Capability-based compatibility registry for ANTIC's managed local PyTorch +
/// Diffusers inference runtime.
///
/// Validates architecture, required Diffusers pipeline, hardware VRAM/RAM,
/// disk space, and operational status BEFORE downloading large model weights.
class ModelCompatibilityRegistry {
  const ModelCompatibilityRegistry._();

  static const Set<String> verifiedImagePipelines = {
    'ZImagePipeline',
    'FluxPipeline',
    'Flux2KleinPipeline',
    'FluxImg2ImgPipeline',
    'StableDiffusionXLPipeline',
    'StableDiffusionXLImg2ImgPipeline',
    'StableDiffusionPipeline',
    'StableDiffusionImg2ImgPipeline',
    'StableDiffusion3Pipeline',
    'AutoPipelineForText2Image',
    'AutoPipelineForImage2Image',
  };

  /// Video pipelines whose compatibility metadata is tracked, but which are
  /// explicitly NOT marked operational until a real video pipeline test passes.
  static const Set<String> trackedVideoPipelines = {
    'WanPipeline',
    'WanImageToVideoPipeline',
    'LTXPipeline',
    'LTXImageToVideoPipeline',
  };

  static const List<ModelCompatibilitySpec> catalog = [
    ModelCompatibilitySpec(
      id: 'z-image-turbo',
      displayName: 'Z-Image Turbo',
      repoId: 'Tongyi-MAI/Z-Image-Turbo',
      architecture: 'Z-Image DiT (Turbo Distilled)',
      supportedTasks: {ModelModalityCapability.imageGeneration},
      requiredPipeline: 'ZImagePipeline',
      supportedBackends: [
        ExecutionBackendKind.cuda124,
        ExecutionBackendKind.cuda121,
        ExecutionBackendKind.cuda118,
        ExecutionBackendKind.mps,
        ExecutionBackendKind.cpu,
      ],
      supportedOs: ['windows', 'linux', 'macos'],
      minVramGb: 6.0,
      recommendedVramGb: 12.0,
      minRamGb: 16.0,
      estimatedWeightBytes: 12 * 1024 * 1024 * 1024, // ~12 GB
      precisionOptions: ['bf16', 'fp16', 'fp8_offload'],
      requiredDependencies: [
        'torch>=2.5.1',
        'diffusers>=0.32.2',
        'transformers>=4.48.3',
        'accelerate>=1.3.0',
        'safetensors>=0.5.2',
      ],
      fileRoles: {
        'model_index.json': 'Diffusers pipeline manifest',
        'transformer/*.safetensors': 'DiT image generator weights',
        'text_encoder/*.safetensors': 'Prompt text encoder weights',
        'vae/*.safetensors': 'Latent image VAE decoder',
        'tokenizer/*': 'Prompt tokenizer',
      },
      license: 'Apache-2.0',
      supportStatus: ModelSupportStatus.verifiedOperational,
      supportsNegativePrompt: false,
      supportsGuidanceScale: false,
      supportsImageToImage: false,
      defaultSteps: 8,
      defaultGuidanceScale: 0.0,
      defaultWidth: 1024,
      defaultHeight: 1024,
      knownLimitations: [
        'Distilled turbo model: guidance scale is fixed at 0.0 (CFG disabled) and optimal at 8 steps.',
        '6–8 GB VRAM GPUs require sequential CPU offload.',
      ],
    ),
    ModelCompatibilitySpec(
      id: 'flux-2-klein-4b',
      displayName: 'FLUX.2 Klein 4B',
      repoId: 'black-forest-labs/FLUX.2-klein-4B',
      architecture: 'FLUX.2 Klein 4B DiT',
      supportedTasks: {
        ModelModalityCapability.imageGeneration,
        ModelModalityCapability.imageEditing,
      },
      requiredPipeline: 'Flux2KleinPipeline',
      supportedBackends: [
        ExecutionBackendKind.cuda124,
        ExecutionBackendKind.cuda121,
        ExecutionBackendKind.cuda118,
        ExecutionBackendKind.mps,
        ExecutionBackendKind.cpu,
      ],
      supportedOs: ['windows', 'linux', 'macos'],
      minVramGb: 6.0,
      recommendedVramGb: 8.0,
      minRamGb: 16.0,
      estimatedWeightBytes: 8500 * 1024 * 1024, // ~8.5 GB
      precisionOptions: ['bf16', 'fp16'],
      requiredDependencies: [
        'torch>=2.5.1',
        'diffusers>=0.32.2',
        'transformers>=4.48.3',
        'accelerate>=1.3.0',
        'safetensors>=0.5.2',
      ],
      fileRoles: {
        'model_index.json': 'Diffusers pipeline manifest',
        'transformer/*.safetensors': 'FLUX.2 Klein 4B transformer weights',
        'text_encoder/*.safetensors': 'Text encoder weights',
        'vae/*.safetensors': 'VAE encoder/decoder',
        'tokenizer/*': 'Tokenizer files',
      },
      license: 'Apache-2.0',
      supportStatus: ModelSupportStatus.verifiedOperational,
      supportsNegativePrompt: false,
      supportsGuidanceScale: true,
      supportsImageToImage: true,
      defaultSteps: 4,
      defaultGuidanceScale: 1.0,
      defaultWidth: 1024,
      defaultHeight: 1024,
      knownLimitations: [
        'Compact 4B distilled architecture; negative prompts are ignored by the FLUX.2 Klein pipeline.',
      ],
    ),
    ModelCompatibilitySpec(
      id: 'sdxl-turbo',
      displayName: 'SDXL Turbo',
      repoId: 'stabilityai/sdxl-turbo',
      architecture: 'Stable Diffusion XL (Distilled)',
      supportedTasks: {
        ModelModalityCapability.imageGeneration,
        ModelModalityCapability.imageEditing,
      },
      requiredPipeline: 'StableDiffusionXLPipeline',
      supportedBackends: [
        ExecutionBackendKind.cuda124,
        ExecutionBackendKind.cuda121,
        ExecutionBackendKind.cuda118,
        ExecutionBackendKind.mps,
        ExecutionBackendKind.cpu,
      ],
      supportedOs: ['windows', 'linux', 'macos'],
      minVramGb: 4.0,
      recommendedVramGb: 8.0,
      minRamGb: 12.0,
      estimatedWeightBytes: 6800 * 1024 * 1024,
      precisionOptions: ['fp16', 'fp32'],
      requiredDependencies: [
        'torch>=2.5.1',
        'diffusers>=0.32.2',
        'transformers>=4.48.3',
        'accelerate>=1.3.0',
        'safetensors>=0.5.2',
      ],
      fileRoles: {
        'model_index.json': 'Diffusers pipeline manifest',
        'unet/*.safetensors': 'SDXL UNet weights',
        'text_encoder/*.safetensors': 'CLIP ViT-L text encoder',
        'text_encoder_2/*.safetensors': 'OpenCLIP ViT-G text encoder',
        'vae/*.safetensors': 'SDXL VAE',
      },
      license: 'Stability AI Non-Commercial Research Community License',
      supportStatus: ModelSupportStatus.verifiedOperational,
      supportsNegativePrompt: true,
      supportsGuidanceScale: false,
      supportsImageToImage: true,
      defaultSteps: 4,
      defaultGuidanceScale: 0.0,
      defaultWidth: 512,
      defaultHeight: 512,
      knownLimitations: [
        'Trained for 512×512 at 1–4 steps with guidance scale 0.0.',
      ],
    ),
    ModelCompatibilitySpec(
      id: 'wan-2-2',
      displayName: 'Wan 2.2 (Video)',
      repoId: 'Wan-AI/Wan2.2-T2V-A14B-Diffusers',
      architecture: 'Wan 2.2 MoE Video DiT',
      supportedTasks: {
        ModelModalityCapability.textToVideo,
        ModelModalityCapability.imageToVideo,
      },
      requiredPipeline: 'WanPipeline',
      supportedBackends: [
        ExecutionBackendKind.cuda124,
        ExecutionBackendKind.cuda121,
      ],
      supportedOs: ['windows', 'linux'],
      minVramGb: 16.0,
      recommendedVramGb: 24.0,
      minRamGb: 32.0,
      estimatedWeightBytes: 28 * 1024 * 1024 * 1024,
      precisionOptions: ['bf16', 'fp8'],
      requiredDependencies: [
        'torch>=2.5.1',
        'diffusers>=0.33.0',
        'transformers>=4.48.3',
        'accelerate>=1.3.0',
        'imageio-ffmpeg>=0.5.1',
      ],
      fileRoles: {
        'model_index.json': 'Diffusers video pipeline manifest',
        'transformer/*.safetensors': 'Wan 2.2 MoE video transformer weights',
        'vae/*.safetensors': '3D causal video VAE',
        'text_encoder/*.safetensors': 'UMT5 text encoder',
      },
      license: 'Apache-2.0',
      supportStatus: ModelSupportStatus.compatiblePendingValidation,
      supportsNegativePrompt: true,
      supportsGuidanceScale: true,
      supportsImageToImage: false,
      defaultSteps: 30,
      defaultGuidanceScale: 5.0,
      defaultWidth: 832,
      defaultHeight: 480,
      knownLimitations: [
        'Video generation pipeline is recognized in the compatibility registry but NOT YET operational until end-to-end video output validation passes.',
        'Requires >= 16 GB NVIDIA VRAM and FFmpeg video encoding dependencies.',
      ],
    ),
    ModelCompatibilitySpec(
      id: 'ltx-video',
      displayName: 'LTX-Video',
      repoId: 'Lightricks/LTX-Video',
      architecture: 'LTX-Video DiT',
      supportedTasks: {
        ModelModalityCapability.textToVideo,
        ModelModalityCapability.imageToVideo,
      },
      requiredPipeline: 'LTXPipeline',
      supportedBackends: [
        ExecutionBackendKind.cuda124,
        ExecutionBackendKind.cuda121,
      ],
      supportedOs: ['windows', 'linux'],
      minVramGb: 12.0,
      recommendedVramGb: 16.0,
      minRamGb: 24.0,
      estimatedWeightBytes: 11 * 1024 * 1024 * 1024,
      precisionOptions: ['bf16', 'fp16'],
      requiredDependencies: [
        'torch>=2.5.1',
        'diffusers>=0.32.2',
        'transformers>=4.48.3',
        'accelerate>=1.3.0',
        'imageio-ffmpeg>=0.5.1',
      ],
      fileRoles: {
        'model_index.json': 'Diffusers video pipeline manifest',
        'transformer/*.safetensors': 'LTX-Video DiT weights',
        'vae/*.safetensors': 'Video VAE',
        'text_encoder/*.safetensors': 'T5 text encoder',
      },
      license: 'LTX-Video Open Weights License',
      supportStatus: ModelSupportStatus.compatiblePendingValidation,
      supportsNegativePrompt: true,
      supportsGuidanceScale: true,
      supportsImageToImage: false,
      defaultSteps: 30,
      defaultGuidanceScale: 3.5,
      defaultWidth: 768,
      defaultHeight: 512,
      knownLimitations: [
        'Video generation pipeline is recognized in the compatibility registry but NOT YET operational until end-to-end video output validation passes.',
        'Requires >= 12 GB NVIDIA VRAM and FFmpeg video encoding dependencies.',
      ],
    ),
  ];

  static ModelCompatibilitySpec? findByRepoOrId(String repoOrId) {
    final needle = repoOrId.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final spec in catalog) {
      if (spec.id.toLowerCase() == needle ||
          spec.repoId.toLowerCase() == needle ||
          spec.displayName.toLowerCase() == needle) {
        return spec;
      }
    }
    return null;
  }

  /// Validates a Hugging Face repository (using its `model_index.json` class
  /// name, pipeline tag, and file list) against ANTIC's managed Diffusers
  /// runtime and the host's [HardwareCompatibilityAssessment] BEFORE any large
  /// weight download begins.
  static ModelCompatibilityEvaluation evaluateForManagedRuntime({
    required String repoId,
    required HardwareCompatibilityAssessment hardware,
    String? pipelineClassName,
    String? pipelineTag,
    List<String> repoFiles = const [],
    bool isGated = false,
  }) {
    final warnings = <String>[];
    final blocking = <String>[];

    // 1. Check curated catalog first.
    ModelCompatibilitySpec? spec = findByRepoOrId(repoId);

    // 2. If not in catalog, infer strictly from verified Diffusers metadata.
    if (spec == null) {
      final hasModelIndex = repoFiles.any(
        (f) => f.toLowerCase() == 'model_index.json',
      );
      final hasSafetensors = repoFiles.any(
        (f) => f.toLowerCase().endsWith('.safetensors'),
      );
      final cls = (pipelineClassName ?? '').trim();

      if (cls.isEmpty && !hasModelIndex) {
        return ModelCompatibilityEvaluation(
          compatible: false,
          executableNow: false,
          spec: null,
          summary: 'Incompatible with ANTIC Managed Diffusers Runtime',
          blockingIssues: [
            'Repository "$repoId" does not expose a Diffusers model_index.json '
            'or a verified Diffusers pipeline class. Refusing to download '
            'unverified weights as a Diffusers media model.',
          ],
        );
      }

      if (trackedVideoPipelines.contains(cls) ||
          (pipelineTag ?? '').toLowerCase().contains('video')) {
        spec = ModelCompatibilitySpec(
          id: repoId.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
          displayName: repoId.split('/').last,
          repoId: repoId,
          architecture: cls.isNotEmpty ? cls : 'Diffusers Video Pipeline',
          supportedTasks: const {ModelModalityCapability.textToVideo},
          requiredPipeline: cls.isNotEmpty ? cls : 'UnknownVideoPipeline',
          supportedBackends: const [
            ExecutionBackendKind.cuda124,
            ExecutionBackendKind.cuda121,
          ],
          supportedOs: const ['windows', 'linux'],
          minVramGb: 12.0,
          recommendedVramGb: 24.0,
          minRamGb: 24.0,
          estimatedWeightBytes: 12 * 1024 * 1024 * 1024,
          precisionOptions: const ['bf16', 'fp16'],
          requiredDependencies: const ['torch>=2.5.1', 'diffusers>=0.32.2'],
          fileRoles: const {'model_index.json': 'Diffusers pipeline manifest'},
          license: 'See repository license',
          supportStatus: ModelSupportStatus.compatiblePendingValidation,
          accessRestricted: isGated,
          knownLimitations: const [
            'Video generation pipeline is not yet validated for execution in ANTIC Managed Runtime.',
          ],
        );
      } else if (verifiedImagePipelines.contains(cls) ||
          (hasModelIndex &&
              hasSafetensors &&
              (pipelineTag == 'text-to-image' ||
                  pipelineTag == 'image-to-image'))) {
        spec = ModelCompatibilitySpec(
          id: repoId.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
          displayName: repoId.split('/').last,
          repoId: repoId,
          architecture: cls.isNotEmpty ? cls : 'Diffusers Image Pipeline',
          supportedTasks: const {ModelModalityCapability.imageGeneration},
          requiredPipeline: cls.isNotEmpty ? cls : 'AutoPipelineForText2Image',
          supportedBackends: const [
            ExecutionBackendKind.cuda124,
            ExecutionBackendKind.cuda121,
            ExecutionBackendKind.cuda118,
            ExecutionBackendKind.mps,
            ExecutionBackendKind.cpu,
          ],
          supportedOs: const ['windows', 'linux', 'macos'],
          minVramGb: 6.0,
          recommendedVramGb: 8.0,
          minRamGb: 16.0,
          estimatedWeightBytes: 6 * 1024 * 1024 * 1024,
          precisionOptions: const ['fp16', 'bf16'],
          requiredDependencies: const [
            'torch>=2.5.1',
            'diffusers>=0.32.2',
            'transformers>=4.48.3',
            'accelerate>=1.3.0',
            'safetensors>=0.5.2',
          ],
          fileRoles: const {'model_index.json': 'Diffusers pipeline manifest'},
          license: 'See repository license',
          supportStatus: ModelSupportStatus.experimental,
          accessRestricted: isGated,
        );
      } else {
        return ModelCompatibilityEvaluation(
          compatible: false,
          executableNow: false,
          spec: null,
          summary: 'Unsupported Diffusers Pipeline: ${cls.isEmpty ? "unknown" : cls}',
          blockingIssues: [
            'Pipeline "${cls.isEmpty ? "unknown" : cls}" in "$repoId" is not '
            'supported by ANTIC Managed Diffusers Runtime. Download blocked to '
            'prevent wasted bandwidth.',
          ],
        );
      }
    }

    // 3. Video models: recognize compatibility metadata honestly, but NEVER
    // claim video generation is operational before pipeline validation!
    if (spec.supportStatus == ModelSupportStatus.compatiblePendingValidation) {
      warnings.addAll(spec.knownLimitations);
      return ModelCompatibilityEvaluation(
        compatible: true,
        executableNow: false,
        spec: spec,
        summary:
            '${spec.displayName} detected (${spec.requiredPipeline}) — video '
            'execution is pending pipeline validation.',
        warnings: warnings,
        blockingIssues: [
          'Video generation for ${spec.displayName} (${spec.requiredPipeline}) '
          'is registered for compatibility inspection only and is NOT yet '
          'operational in ANTIC Managed Runtime.',
        ],
      );
    }

    // 4. Check OS, backend, VRAM, RAM, and disk space.
    if (!spec.supportedOs.contains(hardware.profile.osName)) {
      blocking.add(
        '${spec.displayName} is not supported on ${hardware.profile.osName}.',
      );
    }
    if (!hardware.canRunImageGeneration ||
        !spec.supportedBackends.contains(hardware.selectedBackend)) {
      blocking.add(
        'Selected host backend (${hardware.selectedBackend.label}) is not '
        'supported by ${spec.displayName}. ${hardware.reason}',
      );
    }

    var requiresCpuOffload = false;
    final gpu = hardware.profile.primaryGpu;
    if (hardware.canRunGpuAccelerated && gpu != null) {
      if (gpu.vramGb < spec.minVramGb) {
        if (hardware.profile.totalRamGb >= spec.minRamGb) {
          requiresCpuOffload = true;
          warnings.add(
            'GPU VRAM (${gpu.vramGb.toStringAsFixed(1)} GB) is below '
            '${spec.minVramGb.toStringAsFixed(0)} GB minimum; ANTIC will enable '
            'sequential CPU offload (slower generation).',
          );
        } else {
          blocking.add(
            'Insufficient VRAM (${gpu.vramGb.toStringAsFixed(1)} GB < '
            '${spec.minVramGb.toStringAsFixed(0)} GB) and insufficient system RAM '
            '(${hardware.profile.totalRamGb.toStringAsFixed(0)} GB < '
            '${spec.minRamGb.toStringAsFixed(0)} GB) for CPU offload.',
          );
        }
      } else if (gpu.vramGb < spec.recommendedVramGb) {
        requiresCpuOffload = true;
        warnings.add(
          'Model CPU offload enabled (${gpu.vramGb.toStringAsFixed(1)} GB VRAM '
          '< ${spec.recommendedVramGb.toStringAsFixed(0)} GB recommended).',
        );
      }
    }

    if (hardware.profile.availableDiskBytes > 0 &&
        hardware.profile.availableDiskBytes < spec.estimatedWeightBytes) {
      final freeGb = hardware.profile.availableDiskGb.toStringAsFixed(1);
      final reqGb =
          (spec.estimatedWeightBytes / (1024 * 1024 * 1024)).toStringAsFixed(1);
      blocking.add(
        'Insufficient disk space: $freeGb GB free, but ${spec.displayName} '
        'requires approximately $reqGb GB.',
      );
    }

    if (spec.accessRestricted) {
      warnings.add(
        'This repository is gated on Hugging Face. A valid HF access token with '
        'accepted license terms is required.',
      );
    }

    warnings.addAll(spec.knownLimitations);

    return ModelCompatibilityEvaluation(
      compatible: blocking.isEmpty,
      executableNow: blocking.isEmpty && spec.supportStatus.isExecutableNow,
      spec: spec,
      summary: blocking.isEmpty
          ? '${spec.displayName} compatible with ${hardware.selectedBackend.label}'
          : '${spec.displayName} cannot run on this host (${blocking.first})',
      warnings: warnings,
      blockingIssues: blocking,
      requiresCpuOffload: requiresCpuOffload,
    );
  }
}
