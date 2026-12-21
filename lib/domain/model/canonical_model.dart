import '../media/media_generation.dart';
import '../runtime/hardware_profile.dart';
import '../runtime/model_compatibility_registry.dart';
import 'model_entities.dart';
import 'model_types.dart';

/// Distinct lifecycle statuses separating repository inspection, acquisition,
/// runtime compatibility, validation, and operational readiness.
/// Never disables inspection for pending validation, and never marks a model
/// Ready solely because its files finished downloading.
enum ModelLifecycleStatus {
  repositoryInspected('repository_inspected', 'Repository Inspected'),
  acquisitionAvailable('acquisition_available', 'Acquisition Available'),
  downloading('downloading', 'Downloading'),
  acquired('acquired', 'Acquired'),
  runtimeCompatible('runtime_compatible', 'Runtime Compatible'),
  validationPending('validation_pending', 'Validation Pending'),
  ready('ready', 'Ready'),
  unsupported('unsupported', 'Unsupported');

  const ModelLifecycleStatus(this.wireName, this.label);
  final String wireName;
  final String label;
}

/// Explicit input modalities a model can genuinely accept.
enum ModelInputModality {
  text('text', 'Text'),
  image('image', 'Image'),
  audio('audio', 'Audio'),
  video('video', 'Video');

  const ModelInputModality(this.wireName, this.label);
  final String wireName;
  final String label;
}

/// Explicit output modalities a model can genuinely generate.
/// Understanding an input modality NEVER implies generating that modality.
enum ModelOutputModality {
  text('text', 'Text'),
  image('image', 'Image'),
  audio('audio', 'Audio'),
  video('video', 'Video'),
  structuredOutput('structured_output', 'Structured Output'),
  toolCalling('tool_calling', 'Tool Calling');

  const ModelOutputModality(this.wireName, this.label);
  final String wireName;
  final String label;
}

/// Distinguishes complete runnable models from partial/supporting HF artifacts
/// (LoRAs, adapters, VAEs, encoders, tokenizers) before downloading.
enum ModelArtifactRole {
  standaloneModel('standalone_model', 'Standalone Model'),
  loraAdapter('lora_adapter', 'LoRA / Adapter (Not Standalone)'),
  vaeComponent('vae_component', 'VAE Component (Not Standalone)'),
  textEncoder('text_encoder', 'Text Encoder Component'),
  controlNet('controlnet', 'ControlNet / Auxiliary Module'),
  tokenizerOnly('tokenizer_only', 'Tokenizer / Config Only'),
  unknown('unknown', 'Unverified Artifact');

  const ModelArtifactRole(this.wireName, this.label);
  final String wireName;
  final String label;

  bool get isStandalone => this == ModelArtifactRole.standaloneModel;
}

/// Canonical capability profile separating Input vs Output modalities and
/// artifact role. Never conflates vision/video understanding with generation.
class ModelCapabilityProfile {
  const ModelCapabilityProfile({
    required this.inputs,
    required this.outputs,
    required this.artifactRole,
    required this.verifiedFromMetadata,
    required this.classificationReason,
  });

  final Set<ModelInputModality> inputs;
  final Set<ModelOutputModality> outputs;
  final ModelArtifactRole artifactRole;
  final bool verifiedFromMetadata;
  final String classificationReason;

  ModelCapabilityProfile copyWith({
    Set<ModelInputModality>? inputs,
    Set<ModelOutputModality>? outputs,
    ModelArtifactRole? artifactRole,
    bool? verifiedFromMetadata,
    String? classificationReason,
  }) => ModelCapabilityProfile(
    inputs: inputs ?? this.inputs,
    outputs: outputs ?? this.outputs,
    artifactRole: artifactRole ?? this.artifactRole,
    verifiedFromMetadata: verifiedFromMetadata ?? this.verifiedFromMetadata,
    classificationReason: classificationReason ?? this.classificationReason,
  );

  bool get isMultimodal =>
      inputs.length > 1 ||
      outputs
              .where(
                (o) =>
                    o == ModelOutputModality.text ||
                    o == ModelOutputModality.image ||
                    o == ModelOutputModality.audio ||
                    o == ModelOutputModality.video,
              )
              .length >
          1;

  String get ioSummary {
    final inStr = inputs.isEmpty
        ? 'Unknown'
        : inputs.map((e) => e.label).join(' + ');
    final outMedia = outputs.where(
      (o) =>
          o == ModelOutputModality.text ||
          o == ModelOutputModality.image ||
          o == ModelOutputModality.audio ||
          o == ModelOutputModality.video,
    );
    final outStr = outMedia.isEmpty
        ? 'Unknown'
        : outMedia.map((e) => e.label).join(' + ');
    return '$inStr → $outStr';
  }

  /// Converts to ANTIC's persisted [ModelModalityCapability] set.
  Set<ModelModalityCapability> toModalityCapabilities() {
    final out = <ModelModalityCapability>{};
    if (outputs.contains(ModelOutputModality.text)) {
      out.add(ModelModalityCapability.textGeneration);
    }
    if (inputs.contains(ModelInputModality.image) &&
        !outputs.contains(ModelOutputModality.image)) {
      out.add(ModelModalityCapability.visionUnderstanding);
    }
    if (outputs.contains(ModelOutputModality.image)) {
      out.add(ModelModalityCapability.imageGeneration);
      if (inputs.contains(ModelInputModality.image)) {
        out.add(ModelModalityCapability.imageEditing);
      }
    }
    if (inputs.contains(ModelInputModality.video) &&
        !outputs.contains(ModelOutputModality.video)) {
      out.add(ModelModalityCapability.videoUnderstanding);
    }
    if (outputs.contains(ModelOutputModality.video)) {
      if (inputs.contains(ModelInputModality.image)) {
        out.add(ModelModalityCapability.imageToVideo);
      }
      if (inputs.contains(ModelInputModality.text)) {
        out.add(ModelModalityCapability.textToVideo);
      }
    }
    if (inputs.contains(ModelInputModality.audio) &&
        outputs.contains(ModelOutputModality.text)) {
      out.add(ModelModalityCapability.audioUnderstanding);
    }
    if (outputs.contains(ModelOutputModality.audio)) {
      out.add(ModelModalityCapability.audioGeneration);
    }
    return out;
  }
}

/// Classifies model input/output capabilities and artifact role strictly from
/// verified repository metadata, pipeline class names, config.json, and file
/// manifests — never blindly assuming image/video input == generation.
class ModelCapabilityClassifier {
  const ModelCapabilityClassifier._();

  static bool _isWeightFile(String lowerPath) =>
      lowerPath.endsWith('.safetensors') ||
      lowerPath.endsWith('.gguf') ||
      lowerPath.endsWith('.onnx') ||
      lowerPath.endsWith('.bin') ||
      lowerPath.endsWith('.pt') ||
      lowerPath.endsWith('.pth') ||
      lowerPath.endsWith('.ckpt');

  static bool _isAdapterOrLoraFile(String lowerPath) {
    final norm = lowerPath.replaceAll('\\', '/');
    return norm.endsWith('adapter_config.json') ||
        norm.contains('/loras/') ||
        norm.startsWith('loras/') ||
        norm.contains('lora') ||
        norm.contains('lycoris');
  }

  static bool _isSupportingComponentOnlyFile(String lowerPath) {
    final norm = lowerPath.replaceAll('\\', '/');
    final base = norm.contains('/') ? norm.split('/').last : norm;
    return _isAdapterOrLoraFile(norm) ||
        norm.contains('/vae/') ||
        norm.startsWith('vae/') ||
        base.contains('_vae') ||
        base.startsWith('vae') ||
        norm.contains('/text_encoders/') ||
        norm.startsWith('text_encoders/') ||
        norm.contains('/clip/') ||
        norm.contains('controlnet') ||
        norm.contains('upscaler');
  }

  static ModelArtifactRole detectArtifactRole({
    required String repoId,
    required List<String> filePaths,
    List<String> tags = const [],
    String pipelineClassName = '',
  }) {
    final lowerRepo = repoId.toLowerCase();
    final lowerFiles = filePaths
        .map((f) => f.replaceAll('\\', '/').toLowerCase())
        .toList();
    final lowerTags = tags.map((t) => t.toLowerCase()).toSet();

    final weightFiles = lowerFiles.where(_isWeightFile).toList();
    final hasFullPipeline =
        pipelineClassName.isNotEmpty ||
        lowerFiles.any(
          (f) =>
              f == 'model_index.json' ||
              f.endsWith('/model_index.json') ||
              f.startsWith('unet/') ||
              f.startsWith('transformer/') ||
              f.contains('/diffusion_models/') ||
              f.startsWith('diffusion_models/') ||
              f.contains('/checkpoints/') ||
              f.startsWith('checkpoints/'),
        );

    // Standalone base weights: weight files that are NOT LoRAs/adapters/VAEs/
    // upscalers/text-encoders-only. Presence of optional LoRA files alongside
    // standalone model weights MUST NOT mark the repository as LoRA-only.
    final hasStandaloneBaseWeights =
        hasFullPipeline ||
        weightFiles.any((f) => !_isSupportingComponentOnlyFile(f));

    final hasAdapterConfig = lowerFiles.any(_isAdapterOrLoraFile);
    final repoExplicitlyLora =
        lowerRepo.contains('lora') ||
        lowerTags.contains('lora') ||
        lowerTags.contains('peft');
    if (!hasStandaloneBaseWeights &&
        (hasAdapterConfig || repoExplicitlyLora)) {
      return ModelArtifactRole.loraAdapter;
    }

    if (!hasFullPipeline &&
        !hasStandaloneBaseWeights &&
        (lowerRepo.contains('-vae') ||
            lowerRepo.endsWith('vae') ||
            (lowerFiles.every(
                  (f) =>
                      f.contains('vae') ||
                      f.endsWith('.json') ||
                      f.endsWith('.md'),
                ) &&
                lowerFiles.any((f) => f.contains('vae'))))) {
      return ModelArtifactRole.vaeComponent;
    }

    if (!hasStandaloneBaseWeights &&
        (lowerRepo.contains('controlnet') ||
            lowerTags.contains('controlnet'))) {
      return ModelArtifactRole.controlNet;
    }

    final hasWeights = weightFiles.isNotEmpty;
    if (filePaths.isNotEmpty && !hasWeights) {
      return ModelArtifactRole.tokenizerOnly;
    }

    if (hasStandaloneBaseWeights || hasWeights || pipelineClassName.isNotEmpty) {
      return ModelArtifactRole.standaloneModel;
    }
    return ModelArtifactRole.unknown;
  }

  static ModelCapabilityProfile classify({
    required String repoOrIdentifier,
    String pipelineTag = '',
    String pipelineClassName = '',
    String architecture = '',
    List<String> tags = const [],
    List<String> filePaths = const [],
    String modelCardExcerpt = '',
  }) {
    final role = detectArtifactRole(
      repoId: repoOrIdentifier,
      filePaths: filePaths,
      tags: tags,
      pipelineClassName: pipelineClassName,
    );

    final tag = pipelineTag.trim().toLowerCase();
    final arch = architecture.trim().toLowerCase();
    final cls = pipelineClassName.trim().isNotEmpty
        ? pipelineClassName.trim().toLowerCase()
        : arch;
    final lowerId = repoOrIdentifier.trim().toLowerCase();
    final lowerTags = tags.map((t) => t.toLowerCase()).toSet();
    final lowerFiles = filePaths
        .map((f) => f.replaceAll('\\', '/').toLowerCase())
        .toList();
    final lowerCard = modelCardExcerpt.toLowerCase();

    // 1. LTX-2 / LTX-2.5 (Synchronized Video + Audio generation, T2V + I2V)
    final isLtx2Family =
        lowerId.contains('ltx-2') ||
        lowerId.contains('ltx2') ||
        cls.contains('ltx2') ||
        lowerFiles.any((f) => f.contains('ltx-2') || f.contains('ltx2'));
    if (isLtx2Family) {
      return ModelCapabilityProfile(
        inputs: const {ModelInputModality.text, ModelInputModality.image},
        outputs: const {ModelOutputModality.video, ModelOutputModality.audio},
        artifactRole: role,
        verifiedFromMetadata: true,
        classificationReason:
            'LTX-2.x multimodal video + audio generation model (Text/Image → Video + Audio).',
      );
    }

    // 2. Verified Diffusers / ComfyUI Video Generation pipelines (NEVER video-understanding)
    final hasAudioComponent =
        lowerCard.contains('video with audio') ||
        lowerCard.contains('audio-video') ||
        lowerCard.contains('synchronized audio') ||
        lowerTags.contains('audio-video') ||
        lowerFiles.any(
          (f) =>
              f.contains('/audio/') ||
              f.startsWith('audio/') ||
              f.contains('audio_vae') ||
              f.contains('vocoder'),
        );
    final isGenericVideoGen =
        tag == 'text-to-video' ||
        tag == 'image-to-video' ||
        lowerTags.contains('text-to-video') ||
        lowerTags.contains('image-to-video') ||
        lowerTags.contains('video-generation') ||
        lowerCard.contains('text-to-video') ||
        lowerCard.contains('image-to-video') ||
        (lowerFiles.any(
              (f) =>
                  f.contains('diffusion_models/') ||
                  f.contains('split_files/') ||
                  f.endsWith('video_vae.safetensors'),
            ) &&
            (lowerId.contains('video') ||
                lowerId.contains('t2v') ||
                lowerId.contains('i2v') ||
                lowerFiles.any((f) => f.contains('video'))));
    if (isGenericVideoGen ||
        cls.contains('wanpipeline') ||
        cls.contains('ltxpipeline') ||
        cls.contains('cogvideopipeline') ||
        cls.contains('hunyuanvideopipeline') ||
        cls.contains('stablevideodiffusion') ||
        lowerId.contains('ltx-video') ||
        lowerId.contains('wan2.') ||
        lowerId.contains('hunyuanvideo')) {
      final inputs = <ModelInputModality>{ModelInputModality.text};
      if (tag == 'image-to-video' ||
          lowerTags.contains('image-to-video') ||
          lowerCard.contains('image-to-video') ||
          cls.contains('imagetovideo') ||
          lowerId.contains('i2v') ||
          lowerId.contains('ltx')) {
        inputs.add(ModelInputModality.image);
      }
      final outputs = <ModelOutputModality>{ModelOutputModality.video};
      if (hasAudioComponent) {
        outputs.add(ModelOutputModality.audio);
      }
      return ModelCapabilityProfile(
        inputs: inputs,
        outputs: outputs,
        artifactRole: role,
        verifiedFromMetadata: cls.isNotEmpty || tag.isNotEmpty || isGenericVideoGen,
        classificationReason:
            'Video generation pipeline (${pipelineClassName.isNotEmpty ? pipelineClassName : (tag.isNotEmpty ? tag : repoOrIdentifier)}).',
      );
    }

    // 3. Video Understanding (Input: Video + Text -> Output: Text ONLY!)
    if (tag == 'video-text-to-text' ||
        tag == 'video-classification' ||
        (lowerId.contains('video') &&
            (arch.contains('forconditionalgeneration') ||
                arch.contains('forcausallm') ||
                lowerTags.contains('video-text-to-text')))) {
      return ModelCapabilityProfile(
        inputs: const {ModelInputModality.text, ModelInputModality.video},
        outputs: const {ModelOutputModality.text},
        artifactRole: role,
        verifiedFromMetadata: true,
        classificationReason:
            'Video understanding model (Video + Text → Text; does NOT generate video).',
      );
    }

    // 4. Qwen-Image & ComfyUI Image Generation / Editing repositories
    final isQwenImage =
        lowerId.contains('qwen-image') ||
        lowerId.contains('qwen_image') ||
        cls.contains('qwenimage') ||
        lowerFiles.any((f) => f.contains('qwen_image'));
    if (isQwenImage) {
      return ModelCapabilityProfile(
        inputs: const {ModelInputModality.text, ModelInputModality.image},
        outputs: const {ModelOutputModality.image},
        artifactRole: role,
        verifiedFromMetadata: true,
        classificationReason:
            'Qwen-Image generation & editing model (Text / Image → Image; ComfyUI compatible).',
      );
    }

    // 5. Verified Image Generation / Image Editing pipelines (generic + ComfyUI)
    final hasComfyImageLayout =
        (lowerFiles.any(
              (f) =>
                  f.contains('diffusion_models/') ||
                  f.contains('split_files/'),
            ) ||
            lowerId.contains('comfyui')) &&
        !lowerId.contains('video') &&
        !lowerId.contains('wan') &&
        !lowerId.contains('audio') &&
        !lowerId.contains('tts');
    final isGenericImageGen =
        tag == 'text-to-image' ||
        tag == 'image-to-image' ||
        lowerTags.contains('text-to-image') ||
        lowerTags.contains('image-to-image') ||
        lowerTags.contains('image-generation') ||
        lowerCard.contains('text-to-image') ||
        lowerCard.contains('image editing') ||
        hasComfyImageLayout;
    if (isGenericImageGen ||
        cls.contains('stablediffusion') ||
        cls.contains('flux') ||
        cls.contains('zimage') ||
        cls.contains('kandinsky') ||
        cls.contains('pixart') ||
        lowerId.contains('flux') ||
        lowerId.contains('z-image')) {
      final inputs = <ModelInputModality>{ModelInputModality.text};
      if (tag == 'image-to-image' ||
          lowerTags.contains('image-to-image') ||
          lowerCard.contains('image editing') ||
          lowerCard.contains('image-to-image') ||
          cls.contains('img2img') ||
          cls.contains('inpaint') ||
          cls.contains('edit') ||
          lowerId.contains('klein') ||
          lowerId.contains('edit') ||
          lowerId.contains('kontext')) {
        inputs.add(ModelInputModality.image);
      }
      return ModelCapabilityProfile(
        inputs: inputs,
        outputs: const {ModelOutputModality.image},
        artifactRole: role,
        verifiedFromMetadata:
            cls.isNotEmpty || tag.isNotEmpty || isGenericImageGen,
        classificationReason:
            'Image generation pipeline (${pipelineClassName.isNotEmpty ? pipelineClassName : (tag.isNotEmpty ? tag : 'ComfyUI / Diffusion')}).',
      );
    }

    // 4. Audio Generation / Text-to-Speech (Text -> Audio)
    if (tag == 'text-to-speech' ||
        tag == 'text-to-audio' ||
        arch.contains('bark') ||
        arch.contains('vits') ||
        arch.contains('kokoro') ||
        arch.contains('piper') ||
        arch.contains('parler') ||
        lowerId.contains('kokoro') ||
        lowerId.contains('piper') ||
        lowerId.contains('bark') ||
        lowerId.contains('xtts')) {
      return ModelCapabilityProfile(
        inputs: const {ModelInputModality.text},
        outputs: const {ModelOutputModality.audio},
        artifactRole: role,
        verifiedFromMetadata: tag.isNotEmpty || arch.isNotEmpty,
        classificationReason: 'Audio / speech generation model (Text → Audio).',
      );
    }

    // 5. Speech-to-Text / Automatic Speech Recognition (Audio -> Text)
    if (tag == 'automatic-speech-recognition' ||
        tag == 'audio-classification' ||
        arch.contains('whisper') ||
        arch.contains('wav2vec') ||
        lowerId.contains('whisper')) {
      return ModelCapabilityProfile(
        inputs: const {ModelInputModality.audio},
        outputs: const {ModelOutputModality.text},
        artifactRole: role,
        verifiedFromMetadata: tag.isNotEmpty || arch.isNotEmpty,
        classificationReason:
            'Speech-to-text / audio understanding model (Audio → Text).',
      );
    }

    // 6. Vision-Language / Image-Text-to-Text (Input: Text + Image -> Output: Text ONLY!)
    if (tag == 'image-text-to-text' ||
        tag == 'visual-question-answering' ||
        arch.contains('vl') ||
        arch.contains('llava') ||
        arch.contains('vision') ||
        lowerId.contains('-vl') ||
        lowerId.contains('llava') ||
        lowerId.contains('pixtral') ||
        lowerId.contains('minicpm-v')) {
      return ModelCapabilityProfile(
        inputs: const {ModelInputModality.text, ModelInputModality.image},
        outputs: const {
          ModelOutputModality.text,
          ModelOutputModality.structuredOutput,
          ModelOutputModality.toolCalling,
        },
        artifactRole: role,
        verifiedFromMetadata: tag.isNotEmpty || arch.isNotEmpty,
        classificationReason:
            'Vision-language understanding model (Text + Image → Text; does NOT generate images).',
      );
    }

    // 7. Embeddings / Reranking
    if (tag == 'feature-extraction' ||
        tag == 'sentence-similarity' ||
        lowerId.contains('embed') ||
        lowerId.contains('bge-') ||
        lowerId.contains('rerank')) {
      return ModelCapabilityProfile(
        inputs: const {ModelInputModality.text},
        outputs: const {ModelOutputModality.structuredOutput},
        artifactRole: role,
        verifiedFromMetadata: tag.isNotEmpty,
        classificationReason: 'Text embedding / reranking model.',
      );
    }

    // 8. Default: Text Generation LLM (Text -> Text + Tools + Structured Output)
    final isQwen35OrOmni = lowerId.contains('omni') || lowerId.contains('qwen2.5-omni');
    return ModelCapabilityProfile(
      inputs: isQwen35OrOmni
          ? const {
              ModelInputModality.text,
              ModelInputModality.image,
              ModelInputModality.audio,
            }
          : const {ModelInputModality.text},
      outputs: const {
        ModelOutputModality.text,
        ModelOutputModality.structuredOutput,
        ModelOutputModality.toolCalling,
      },
      artifactRole: role,
      verifiedFromMetadata: tag.isNotEmpty || arch.isNotEmpty,
      classificationReason:
          'Text generation model (${arch.isNotEmpty ? architecture : "LLM"}).',
    );
  }
}

/// Canonical model identity independent of acquisition source (e.g. Ollama
/// `qwen3.5:4b` and Hugging Face `Qwen/Qwen3.5-4B` share canonical identity
/// `qwen-3.5-4b` while retaining distinct formats, quantizations, and storage).
class CanonicalModelIdentity {
  const CanonicalModelIdentity({
    required this.canonicalId,
    required this.displayName,
    required this.family,
    required this.version,
    required this.parameterScale,
  });

  final String canonicalId;
  final String displayName;
  final String family;
  final String version;
  final String parameterScale;

  @override
  bool operator ==(Object other) =>
      other is CanonicalModelIdentity && other.canonicalId == canonicalId;

  @override
  int get hashCode => canonicalId.hashCode;
}

class CanonicalModelResolver {
  const CanonicalModelResolver._();

  static CanonicalModelIdentity resolveForModel(WorkspaceModel model) {
    final primaryId = model.sourceRepo.isNotEmpty
        ? model.sourceRepo
        : (model.modelIdentifier.isNotEmpty ? model.modelIdentifier : model.name);
    return resolve(
      identifier: primaryId,
      fallbackName: model.name,
      parameterCount: model.parameterCount,
    );
  }

  /// Resolves an Ollama tag (e.g. `qwen3.5:4b`), Hugging Face repo ID
  /// (e.g. `Qwen/Qwen3.5-4B-Instruct-GGUF`), or artifact filename into a
  /// normalized [CanonicalModelIdentity].
  static CanonicalModelIdentity resolve({
    required String identifier,
    String fallbackName = '',
    String parameterCount = '',
  }) {
    // Strip HF org prefix if present ("Qwen/Qwen3.5-4B" -> "Qwen3.5-4B")
    var core = identifier.trim();
    if (core.contains('/')) {
      core = core.split('/').last;
    }
    // Strip file extensions and quantization/format/packaging suffixes
    const suffixPattern =
        r'[-_](gguf|fp16|bf16|fp8|fp32|e4m3fn|e5m2|scaled|int4|int8|awq|gptq|mlx|diffusers|comfyui|repackaged|instruct|chat|base|it|q[0-9][a-z0-9_]*)$';
    core = core
        .replaceAll(
          RegExp(r'\.(gguf|safetensors|onnx|bin|pt|pth|ckpt)$', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(suffixPattern, caseSensitive: false), '');
    // Repeatedly strip stacked suffixes like "-fp8_e4m3fn" or "-Instruct-GGUF"
    for (var i = 0; i < 4; i++) {
      final next = core.replaceAll(
        RegExp(suffixPattern, caseSensitive: false),
        '',
      );
      if (next == core) break;
      core = next;
    }

    // Normalize Ollama colon separator ("qwen3.5:4b" -> "qwen3.5 4b")
    final norm = core.replaceAll(':', ' ').replaceAll(RegExp(r'[-_]+'), ' ').trim();
    final lower = norm.toLowerCase();

    // Extract parameter scale (e.g. 4b, 3b, 7b, 14b, 70b, 1.5b)
    final paramMatch = RegExp(r'\b(\d+(?:\.\d+)?[bm])\b', caseSensitive: false)
        .firstMatch(lower);
    final scale = (paramMatch?.group(1) ?? parameterCount).toLowerCase();

    // Split letters + version numbers ("qwen3.5" -> "qwen 3.5", "llama3.2" -> "llama 3.2")
    final spaced = lower
        .replaceAllMapped(
          RegExp(r'([a-z])(\d)'),
          (m) => '${m.group(1)} ${m.group(2)}',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final parts = spaced.split(' ').where((p) => p.isNotEmpty).toList();
    final family = parts.isNotEmpty ? parts.first : 'model';
    final versionMatch = RegExp(r'\b(\d+(?:\.\d+)?)\b').firstMatch(spaced);
    final version = versionMatch?.group(1) ?? '';

    final canonicalSlug = parts.join('-').replaceAll(RegExp(r'[^a-z0-9.\-]'), '');
    final display = parts.map((tok) {
      if (RegExp(r'^\d+(?:\.\d+)?[bm]$').hasMatch(tok)) {
        return tok.toUpperCase();
      }
      if (RegExp(r'^\d').hasMatch(tok)) return tok;
      if (tok == 'sdxl' || tok == 'flux' || tok == 'ltx') return tok.toUpperCase();
      return '${tok[0].toUpperCase()}${tok.substring(1)}';
    }).join(' ');

    return CanonicalModelIdentity(
      canonicalId: canonicalSlug.isNotEmpty
          ? canonicalSlug
          : fallbackName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
      displayName: display.isNotEmpty ? display : fallbackName,
      family: family,
      version: version,
      parameterScale: scale,
    );
  }

  /// Groups workspace models by canonical model identity so multiple
  /// acquisition records (e.g. Ollama + Hugging Face) appear as variants under
  /// one unified model entry instead of visual duplicates.
  static List<CanonicalModelGroup> groupByCanonicalIdentity(
    List<WorkspaceModel> models,
  ) {
    final byId = <String, List<WorkspaceModel>>{};
    final identityById = <String, CanonicalModelIdentity>{};
    for (final m in models) {
      final id = resolveForModel(m);
      identityById[id.canonicalId] = id;
      (byId[id.canonicalId] ??= []).add(m);
    }
    return [
      for (final entry in byId.entries)
        CanonicalModelGroup(
          identity: identityById[entry.key]!,
          variants: entry.value,
        ),
    ];
  }
}

class CanonicalModelGroup {
  const CanonicalModelGroup({
    required this.identity,
    required this.variants,
  });

  final CanonicalModelIdentity identity;
  final List<WorkspaceModel> variants;

  WorkspaceModel get primary => variants.first;
  int get variantCount => variants.length;
}

/// Evaluates compatible runtimes across ALL modalities (Text, Image, Audio,
/// Video, Speech) and explicitly rejects mismatched combinations before download.
class MultimodalRuntimeMatrix {
  const MultimodalRuntimeMatrix._();

  static ({
    List<String> compatibleEngines,
    List<String> rejectedEngines,
    bool hardwareCompatible,
    String summary,
  }) evaluate({
    required ModelCapabilityProfile capabilities,
    required ModelFormat format,
    required HardwareCompatibilityAssessment hardware,
    String repoId = '',
  }) {
    if (!capabilities.artifactRole.isStandalone) {
      return (
        compatibleEngines: const [],
        rejectedEngines: const ['All standalone runtimes'],
        hardwareCompatible: false,
        summary:
            '${capabilities.artifactRole.label} — requires a compatible base model and cannot run standalone.',
      );
    }

    // Video generation
    if (capabilities.outputs.contains(ModelOutputModality.video)) {
      final spec = ModelCompatibilityRegistry.findByRepoOrId(repoId);
      final hasGpu = hardware.canRunGpuAccelerated;
      return (
        compatibleEngines: const [
          'Diffusers Video Pipeline (PyTorch CUDA)',
          'ComfyUI Video Workflow',
        ],
        rejectedEngines: const ['Ollama', 'llama.cpp', 'Whisper'],
        hardwareCompatible: hasGpu,
        summary: hasGpu
            ? 'Video generation (${spec?.requiredPipeline ?? "Diffusers Video"}) — requires dedicated GPU & validated video pipeline.'
            : 'Video generation requires GPU acceleration (${hardware.selectedBackend.label} is incompatible).',
      );
    }

    // Image generation / editing
    if (capabilities.outputs.contains(ModelOutputModality.image)) {
      return (
        compatibleEngines: const [
          'ANTIC Managed Runtime (PyTorch + Diffusers)',
          'ComfyUI (Optional External)',
        ],
        rejectedEngines: const ['Ollama', 'llama.cpp', 'Whisper'],
        hardwareCompatible: hardware.canRunImageGeneration,
        summary: hardware.canRunImageGeneration
            ? 'Image generation via ANTIC Managed Runtime (${hardware.selectedBackend.label}).'
            : 'Host hardware unsupported for local image generation: ${hardware.reason}',
      );
    }

    // Audio generation (TTS)
    if (capabilities.outputs.contains(ModelOutputModality.audio)) {
      return (
        compatibleEngines: const [
          'ANTIC Speech Runtime (Piper / Kokoro / Transformers Audio)',
        ],
        rejectedEngines: const ['Ollama', 'Diffusers Image Pipeline'],
        hardwareCompatible: true,
        summary: 'Audio / TTS generation via local speech inference engine.',
      );
    }

    // Speech-to-Text (ASR)
    if (capabilities.inputs.contains(ModelInputModality.audio) &&
        capabilities.outputs.contains(ModelOutputModality.text)) {
      return (
        compatibleEngines: const [
          'Whisper / whisper.cpp / faster-whisper',
          'Transformers ASR',
        ],
        rejectedEngines: const ['Ollama', 'Diffusers'],
        hardwareCompatible: true,
        summary: 'Speech recognition via Whisper-compatible local runtime.',
      );
    }

    // Text / Vision-Language / Video-Understanding LLMs
    if (format == ModelFormat.ollamaBlob) {
      return (
        compatibleEngines: const ['Ollama (Native)'],
        rejectedEngines: const ['Diffusers', 'ComfyUI'],
        hardwareCompatible: true,
        summary: 'Ollama-managed LLM package (${capabilities.ioSummary}).',
      );
    }
    if (format == ModelFormat.gguf) {
      return (
        compatibleEngines: const ['Ollama (Modelfile)', 'llama.cpp', 'LM Studio'],
        rejectedEngines: const ['Diffusers', 'ComfyUI'],
        hardwareCompatible: true,
        summary: 'GGUF quantized LLM (${capabilities.ioSummary}).',
      );
    }
    return (
      compatibleEngines: const [
        'Transformers / PyTorch',
        'vLLM / TGI (OpenAI-Compatible)',
      ],
      rejectedEngines: const ['Ollama (raw Safetensors unsupported)', 'Diffusers'],
      hardwareCompatible: true,
      summary: 'Safetensors LLM (${capabilities.ioSummary}).',
    );
  }
}
