import '../media/media_generation.dart';
import '../runtime/model_compatibility_registry.dart';
import 'model_capabilities.dart';
import 'model_entities.dart';
import 'model_types.dart';

/// Verification status distinguishing documented claims from implemented and
/// verified runtime behavior.
enum CapabilityVerificationLevel {
  implementedVerified('Implemented & Verified'),
  documented('Documented'),
  unverifiedUnknown('Unverified / Unknown'),
  unsupported('Unsupported');

  const CapabilityVerificationLevel(this.label);
  final String label;
}

/// A single capability entry (Input, Output, or Task) with explicit status.
class ModelCapabilityEntry {
  const ModelCapabilityEntry({
    required this.name,
    required this.category,
    required this.status,
    this.notes = '',
  });

  final String name;
  final String category; // 'Input', 'Output', 'Task'
  final CapabilityVerificationLevel status;
  final String notes;
}

/// Describes one model-specific generation parameter, its bounds, and validation.
class ModelParameterSpec {
  const ModelParameterSpec({
    required this.name,
    required this.label,
    required this.description,
    required this.dataType,
    required this.defaultValue,
    this.minValue,
    this.maxValue,
    this.recommendedRange,
    this.required = false,
    this.userConfigurable = true,
    this.allowedValues,
  });

  final String name;
  final String label;
  final String description;
  final String dataType;
  final String defaultValue;
  final num? minValue;
  final num? maxValue;
  final String? recommendedRange;
  final bool required;
  final bool userConfigurable;
  final List<String>? allowedValues;

  /// Validates [value] without silently clamping. Returns null if valid, or a
  /// clear user-facing error explaining the limitation and valid range.
  String? validate(dynamic value, {required String modelName}) {
    if (value == null) {
      if (required) {
        return '$label is required for $modelName.';
      }
      return null;
    }
    if (value is num) {
      if (minValue != null && value < minValue!) {
        final rangeText = maxValue != null ? '$minValue–$maxValue' : '≥ $minValue';
        return '$label ($value) is below $modelName\'s supported minimum of $minValue (valid range: $rangeText).';
      }
      if (maxValue != null && value > maxValue!) {
        final rangeText = minValue != null ? '$minValue–$maxValue' : '≤ $maxValue';
        return '$label ($value) exceeds $modelName\'s supported maximum of $maxValue (valid range: $rangeText).';
      }
    }
    if (allowedValues != null &&
        allowedValues!.isNotEmpty &&
        value is String &&
        value.isNotEmpty &&
        !allowedValues!.contains(value)) {
      return '$label ("$value") is not supported by $modelName. Allowed values: ${allowedValues!.join(', ')}.';
    }
    return null;
  }
}

/// Source link to official model documentation, model card, or engine docs.
class ModelDocumentationLink {
  const ModelDocumentationLink({
    required this.label,
    required this.url,
    required this.sourceKind,
    this.verified = true,
  });

  final String label;
  final String url;
  final String sourceKind;
  final bool verified;
}

/// Complete, honest specification for a [WorkspaceModel] derived from its
/// metadata, repository provenance, compatibility registry, and active runtime.
class ModelSpecification {
  const ModelSpecification({
    required this.modelName,
    required this.modelIdentifier,
    required this.architecture,
    required this.publisher,
    required this.repositoryId,
    required this.versionOrRevision,
    required this.description,
    required this.primaryModalityLabel,
    required this.inputModalities,
    required this.outputModalities,
    required this.supportedTasks,
    required this.unsupportedCapabilities,
    required this.sizeLabel,
    required this.formatLabel,
    required this.precisionOrQuantization,
    required this.requiredEngine,
    required this.hardwareRequirements,
    required this.knownLimitations,
    required this.license,
    required this.parameters,
    required this.documentationLinks,
    this.documentationNotice,
    this.isImageGenerationModel = false,
    this.isVideoGenerationModel = false,
    this.imageInputRole = ModelImageInputRole.unsupported,
    this.supportsAudioInput = false,
    this.supportsDocumentInput = false,
  });

  final String modelName;
  final String modelIdentifier;
  final String architecture;
  final String publisher;
  final String repositoryId;
  final String versionOrRevision;
  final String description;
  final String primaryModalityLabel;
  final List<ModelCapabilityEntry> inputModalities;
  final List<ModelCapabilityEntry> outputModalities;
  final List<ModelCapabilityEntry> supportedTasks;
  final List<String> unsupportedCapabilities;
  final String sizeLabel;
  final String formatLabel;
  final String precisionOrQuantization;
  final String requiredEngine;
  final String? hardwareRequirements;
  final List<String> knownLimitations;
  final String license;
  final List<ModelParameterSpec> parameters;
  final List<ModelDocumentationLink> documentationLinks;
  final String? documentationNotice;
  final bool isImageGenerationModel;
  final bool isVideoGenerationModel;
  final ModelImageInputRole imageInputRole;
  final bool supportsAudioInput;
  final bool supportsDocumentInput;

  /// Compact hover tooltip summary: name, modality, and verified capabilities.
  String get shortHoverSummary {
    final ins = inputModalities
        .where((e) => e.status != CapabilityVerificationLevel.unsupported)
        .map((e) => e.name)
        .join(', ');
    final outs = outputModalities
        .where((e) => e.status != CapabilityVerificationLevel.unsupported)
        .map((e) => e.name)
        .join(', ');
    final io = (ins.isNotEmpty && outs.isNotEmpty)
        ? '$ins → $outs'
        : primaryModalityLabel;
    return '$modelName · $primaryModalityLabel ($io)\nClick for full specs, parameters & docs';
  }
}

/// Resolves [ModelSpecification] and validates model-specific parameters from
/// real model metadata, compatibility specs, and active inference adapters.
class ModelSpecificationResolver {
  const ModelSpecificationResolver._();

  static ModelSpecification resolve(
    WorkspaceModel model, {
    ProviderConnection? connection,
  }) {
    final caps = ModelCapabilitiesResolver.resolve(
      model,
      connection: connection,
    );
    final imgRole = ModelCapabilitiesResolver.resolveImageInputRole(
      model: model,
      connection: connection,
    );
    final isImageGen = caps.supports(ModelModalityCapability.imageGeneration);
    final isVideoGen =
        !isImageGen &&
        (caps.supports(ModelModalityCapability.textToVideo) ||
            caps.supports(ModelModalityCapability.imageToVideo));

    final repoOrId = model.sourceRepo.trim().isNotEmpty
        ? model.sourceRepo.trim()
        : model.modelIdentifier.trim();

    final ModelCompatibilitySpec? compatSpec = (isImageGen || isVideoGen)
        ? ModelCompatibilityRegistry.resolveImageSpecForModel(
            repoOrId: repoOrId,
            architecture: model.architecture,
          )
        : null;
    final catalogMatch = ModelCompatibilityRegistry.findByRepoOrId(repoOrId);

    final isVerifiedExecution =
        model.inferenceStatus == InferenceConfigStatus.ready ||
        model.validationStatus == 'verified';
    final execLevel = isVerifiedExecution
        ? CapabilityVerificationLevel.implementedVerified
        : (catalogMatch != null || model.metadataVerified)
            ? CapabilityVerificationLevel.documented
            : CapabilityVerificationLevel.unverifiedUnknown;

    // Publisher & Repository
    String publisher = 'Unknown';
    if (repoOrId.contains('/')) {
      publisher = repoOrId.split('/').first;
    } else if (model.source == ModelAcquisitionSource.ollamaLibrary ||
        model.format == ModelFormat.ollamaBlob) {
      publisher = _inferPublisherFromName(model.modelIdentifier);
    } else if (connection != null) {
      publisher = connection.kind.label;
    }

    final versionOrRevision = model.revision.trim().isNotEmpty
        ? model.revision.trim()
        : (model.variant.trim().isNotEmpty
            ? model.variant.trim()
            : (model.modelIdentifier.contains(':')
                ? model.modelIdentifier.split(':').last
                : 'Unspecified'));

    final architecture = model.architecture.trim().isNotEmpty
        ? model.architecture.trim()
        : (compatSpec?.architecture ??
            (model.format == ModelFormat.ollamaBlob
                ? 'GGUF / Ollama LLM'
                : 'Unknown / Not provided by metadata'));

    // Required inference engine
    final String requiredEngine;
    if (connection != null) {
      requiredEngine = '${connection.name} (${connection.kind.label})';
    } else if (model.format == ModelFormat.ollamaBlob ||
        model.source == ModelAcquisitionSource.ollamaLibrary) {
      requiredEngine = 'Ollama (Local API)';
    } else if (isImageGen) {
      requiredEngine =
          'ANTIC Managed Diffusers Runtime (${compatSpec?.requiredPipeline ?? 'AutoPipelineForText2Image'})';
    } else if (isVideoGen) {
      requiredEngine =
          'Diffusers Video Pipeline (${compatSpec?.requiredPipeline ?? 'Pending Validation'})';
    } else if (model.category == ModelCategory.remoteApi) {
      requiredEngine = 'Universal AI API Connector';
    } else {
      requiredEngine = 'Local Inference Runtime (Not yet bound)';
    }

    // Input / Output / Tasks / Unsupported
    final inputs = <ModelCapabilityEntry>[];
    final outputs = <ModelCapabilityEntry>[];
    final tasks = <ModelCapabilityEntry>[];
    final unsupported = <String>[];
    final limitations = <String>[];
    final parameters = <ModelParameterSpec>[];

    final String primaryModality;
    final String description;

    if (isImageGen && compatSpec != null) {
      final supportsImg2Img = compatSpec.supportsImageToImage;
      primaryModality = supportsImg2Img ? 'Image-to-Image & Text-to-Image' : 'Text-to-Image';
      description = catalogMatch != null
          ? '${catalogMatch.displayName} (${catalogMatch.architecture}) running on ${catalogMatch.requiredPipeline}.'
          : 'Local Diffusers image-generation model (${compatSpec.architecture}).';

      inputs.add(
        ModelCapabilityEntry(
          name: 'Text Prompt',
          category: 'Input',
          status: execLevel,
          notes: 'Primary conditioning prompt for image synthesis.',
        ),
      );
      if (supportsImg2Img) {
        inputs.add(
          ModelCapabilityEntry(
            name: 'Reference Image',
            category: 'Input',
            status: execLevel,
            notes: 'Passed to image-to-image pipeline with configurable denoising strength.',
          ),
        );
      } else {
        unsupported.add('Reference-image editing (Image-to-Image): unsupported by this pipeline.');
      }
      unsupported.add('Image understanding / visual Q&A: unsupported (diffusion generator, not a VLM).');
      unsupported.add('Audio & video input/output: unsupported.');

      outputs.add(
        ModelCapabilityEntry(
          name: 'Image (PNG)',
          category: 'Output',
          status: execLevel,
          notes: 'Saved directly into the workspace media directory.',
        ),
      );

      tasks.add(
        ModelCapabilityEntry(
          name: 'Text-to-Image Generation',
          category: 'Task',
          status: execLevel,
        ),
      );
      if (supportsImg2Img) {
        tasks.add(
          ModelCapabilityEntry(
            name: 'Image-to-Image Transformation',
            category: 'Task',
            status: execLevel,
          ),
        );
      }

      limitations.addAll(compatSpec.knownLimitations);
      if (!supportsImg2Img &&
          !limitations.any((l) => l.toLowerCase().contains('image-to-image'))) {
        limitations.add(
          'Text-to-image only: attaching a photograph will be blocked before generation.',
        );
      }

      // Image-specific parameters
      parameters.add(
        const ModelParameterSpec(
          name: 'prompt',
          label: 'Text Prompt',
          description: 'Natural-language description of the image to generate.',
          dataType: 'string',
          defaultValue: '',
          required: true,
        ),
      );
      parameters.add(
        ModelParameterSpec(
          name: 'steps',
          label: 'Sampling Steps',
          description: 'Number of denoising iterations executed by the diffusion scheduler.',
          dataType: 'integer',
          defaultValue: '${compatSpec.defaultSteps}',
          minValue: compatSpec.minSteps,
          maxValue: compatSpec.maxSteps,
          recommendedRange: '${compatSpec.minSteps}–${compatSpec.maxSteps} (default ${compatSpec.defaultSteps})',
        ),
      );
      parameters.add(
        ModelParameterSpec(
          name: 'dimensions',
          label: 'Aspect / Resolution',
          description: 'Supported native output dimensions for this architecture.',
          dataType: 'dimensions',
          defaultValue: '${compatSpec.defaultWidth}×${compatSpec.defaultHeight}',
          allowedValues: [for (final r in compatSpec.supportedResolutions) r.$1],
        ),
      );
      if (compatSpec.supportsGuidanceScale) {
        parameters.add(
          ModelParameterSpec(
            name: 'cfg_scale',
            label: 'Guidance Scale (CFG)',
            description: 'Controls how strictly the image adheres to the text prompt.',
            dataType: 'float',
            defaultValue: compatSpec.defaultGuidanceScale.toStringAsFixed(1),
            minValue: 0.0,
            maxValue: compatSpec.maxGuidanceScale,
            recommendedRange: '0.0–${compatSpec.maxGuidanceScale.toStringAsFixed(1)} (default ${compatSpec.defaultGuidanceScale.toStringAsFixed(1)})',
          ),
        );
      } else {
        limitations.add('Guidance Scale (CFG) is fixed/disabled for this distilled pipeline.');
      }
      if (compatSpec.supportsNegativePrompt) {
        parameters.add(
          const ModelParameterSpec(
            name: 'negative_prompt',
            label: 'Negative Prompt',
            description: 'Elements or artifacts to discourage during sampling.',
            dataType: 'string',
            defaultValue: '',
          ),
        );
      }
      parameters.add(
        const ModelParameterSpec(
          name: 'seed',
          label: 'Seed',
          description: 'Optional RNG seed for reproducible generations (blank = random).',
          dataType: 'integer',
          defaultValue: 'Random',
          minValue: 0,
        ),
      );
      parameters.add(
        const ModelParameterSpec(
          name: 'batch_size',
          label: 'Batch Size',
          description: 'Number of images to generate per request.',
          dataType: 'integer',
          defaultValue: '1',
          minValue: 1,
          maxValue: 4,
          recommendedRange: '1–4',
        ),
      );
      if (supportsImg2Img) {
        parameters.add(
          const ModelParameterSpec(
            name: 'denoise_strength',
            label: 'Image-to-Image Strength',
            description: 'How strongly to transform the reference image (0.1 subtle edit, 1.0 full redraw).',
            dataType: 'float',
            defaultValue: '0.75',
            minValue: 0.1,
            maxValue: 1.0,
            recommendedRange: '0.35–0.80',
          ),
        );
      }
    } else if (isVideoGen) {
      primaryModality = 'Video Generation (Pending Validation)';
      description =
          'Video generation architecture detected (${compatSpec?.architecture ?? architecture}). Pipeline execution is not yet validated in ANTIC Managed Runtime.';
      inputs.add(
        const ModelCapabilityEntry(
          name: 'Text Prompt',
          category: 'Input',
          status: CapabilityVerificationLevel.documented,
        ),
      );
      outputs.add(
        const ModelCapabilityEntry(
          name: 'Video',
          category: 'Output',
          status: CapabilityVerificationLevel.unverifiedUnknown,
          notes: 'Video inference pipeline is tracked but pending end-to-end validation.',
        ),
      );
      tasks.add(
        const ModelCapabilityEntry(
          name: 'Text-to-Video',
          category: 'Task',
          status: CapabilityVerificationLevel.unverifiedUnknown,
        ),
      );
      unsupported.add('Live local video execution: pending runtime validation.');
      limitations.addAll(compatSpec?.knownLimitations ?? const [
        'Video generation is not yet operational in ANTIC Managed Runtime.',
      ]);
    } else {
      // Text / Vision-Language / Multimodal LLM
      final isVlm = caps.supportsVision;
      primaryModality = isVlm
          ? 'Vision-Language (Multimodal)'
          : (caps.supportsAudio ? 'Audio-Language' : 'Text Language Model');
      description = isVlm
          ? 'Vision-language model capable of understanding text and images to produce text responses.'
          : 'Text language model for chat, analysis, and structured text generation.';

      inputs.add(
        ModelCapabilityEntry(
          name: 'Text',
          category: 'Input',
          status: execLevel,
        ),
      );
      inputs.add(
        ModelCapabilityEntry(
          name: 'Documents (Text / Code)',
          category: 'Input',
          status: execLevel,
          notes: 'Attached text files are injected into prompt context.',
        ),
      );
      if (isVlm) {
        inputs.add(
          ModelCapabilityEntry(
            name: 'Images (Vision Understanding)',
            category: 'Input',
            status: isVerifiedExecution
                ? CapabilityVerificationLevel.implementedVerified
                : CapabilityVerificationLevel.documented,
            notes: 'Analyzes uploaded images for visual Q&A and description.',
          ),
        );
      } else {
        unsupported.add('Image input / vision understanding: unsupported by this text-only model.');
      }
      if (caps.supportsAudio) {
        inputs.add(
          const ModelCapabilityEntry(
            name: 'Audio',
            category: 'Input',
            status: CapabilityVerificationLevel.documented,
          ),
        );
      } else {
        unsupported.add('Audio input: unsupported.');
      }

      outputs.add(
        ModelCapabilityEntry(
          name: 'Text',
          category: 'Output',
          status: execLevel,
        ),
      );
      if (caps.supportsReasoning) {
        outputs.add(
          ModelCapabilityEntry(
            name: 'Reasoning / Thinking Trace',
            category: 'Output',
            status: CapabilityVerificationLevel.documented,
            notes: 'Supports configurable thinking effort (${caps.supportedReasoningEfforts.join(', ')}).',
          ),
        );
      }
      if (caps.supportsNativeTools) {
        outputs.add(
          ModelCapabilityEntry(
            name: 'Structured Tool Calls',
            category: 'Output',
            status: execLevel,
          ),
        );
      }
      unsupported.add('Image generation: unsupported (language model outputs text, not generated images).');
      unsupported.add('Video generation: unsupported.');

      tasks.add(
        ModelCapabilityEntry(
          name: 'Text Generation & Chat',
          category: 'Task',
          status: execLevel,
        ),
      );
      if (isVlm) {
        tasks.add(
          ModelCapabilityEntry(
            name: 'Image Understanding & Visual Q&A',
            category: 'Task',
            status: isVerifiedExecution
                ? CapabilityVerificationLevel.implementedVerified
                : CapabilityVerificationLevel.documented,
          ),
        );
      }
      if (caps.supportsNativeTools) {
        tasks.add(
          ModelCapabilityEntry(
            name: 'Tool Calling / Agentic Execution',
            category: 'Task',
            status: execLevel,
          ),
        );
      }

      if (!caps.supportsNativeTools) {
        limitations.add(
          'Native tool calling is not advertised for this model; Agentic Mode uses structured JSON fallback.',
        );
      }

      // Text / VLM parameters
      parameters.add(
        ModelParameterSpec(
          name: 'temperature',
          label: 'Temperature',
          description: 'Controls sampling randomness (lower = more deterministic, higher = more creative).',
          dataType: 'float',
          defaultValue: caps.defaultTemperature.toStringAsFixed(2),
          minValue: 0.0,
          maxValue: caps.maxTemperature,
          recommendedRange: '0.0–${caps.maxTemperature.toStringAsFixed(1)} (default ${caps.defaultTemperature.toStringAsFixed(2)})',
        ),
      );
      if (caps.supportsTopP) {
        parameters.add(
          ModelParameterSpec(
            name: 'top_p',
            label: 'Top-P (Nucleus Sampling)',
            description: 'Limits sampling to the smallest token set whose cumulative probability reaches Top-P.',
            dataType: 'float',
            defaultValue: caps.defaultTopP.toStringAsFixed(2),
            minValue: 0.05,
            maxValue: 1.0,
            recommendedRange: '0.80–1.00',
          ),
        );
      }
      parameters.add(
        ModelParameterSpec(
          name: 'max_tokens',
          label: 'Max Output Tokens',
          description: 'Upper bound on generated response tokens per turn.',
          dataType: 'integer',
          defaultValue: '${caps.defaultMaxTokens}',
          minValue: 1,
          maxValue: caps.maxContextTokens,
          recommendedRange: '256–${caps.defaultMaxTokens}',
        ),
      );
      if (caps.supportsReasoning && caps.supportedReasoningEfforts.isNotEmpty) {
        parameters.add(
          ModelParameterSpec(
            name: 'reasoning_effort',
            label: 'Thinking Effort',
            description: 'Controls internal reasoning depth before answering.',
            dataType: 'enum',
            defaultValue: caps.defaultReasoningEffort.isNotEmpty
                ? caps.defaultReasoningEffort
                : 'Medium',
            allowedValues: caps.supportedReasoningEfforts,
          ),
        );
      }
    }

    // Hardware requirements (honest: only show when actually known)
    String? hardwareReq;
    if (compatSpec != null) {
      hardwareReq =
          'Min VRAM: ${compatSpec.minVramGb.toStringAsFixed(0)} GB '
          '(Recommended: ${compatSpec.recommendedVramGb.toStringAsFixed(0)} GB) · '
          'Min System RAM: ${compatSpec.minRamGb.toStringAsFixed(0)} GB';
    } else if (model.sizeBytes != null && model.sizeBytes! > 0) {
      final gb = model.sizeBytes! / (1024 * 1024 * 1024);
      final estRam = (gb * 1.35).clamp(2.0, 256.0);
      hardwareReq =
          'Estimated memory footprint: ~${estRam.toStringAsFixed(1)} GB RAM/VRAM '
          '(inferred from ${model.formattedSize} artifact size; exact vendor requirement not bundled).';
    }

    // Documentation links (in strict priority order)
    final docLinks = _resolveDocumentationLinks(
      model: model,
      repoOrId: repoOrId,
      connection: connection,
      isImageGen: isImageGen,
      isVideoGen: isVideoGen,
    );

    String? docNotice;
    if (docLinks.isEmpty) {
      docNotice =
          'No upstream repository or official model card URL is recorded for this model. '
          'Capabilities shown above are derived from local metadata and active runtime adapters.';
    } else if (!isVerifiedExecution) {
      docNotice =
          'Some capabilities are documented or inferred from model metadata and have not yet been verified by a live inference test on this machine.';
    }

    final precisionOrQuant = model.quantization.trim().isNotEmpty
        ? model.quantization.trim()
        : (compatSpec != null && compatSpec.precisionOptions.isNotEmpty
            ? compatSpec.precisionOptions.join(' / ')
            : 'Unspecified');

    final license = model.license.trim().isNotEmpty
        ? model.license.trim()
        : (compatSpec?.license ?? 'Not specified in local metadata');

    return ModelSpecification(
      modelName: model.name,
      modelIdentifier: model.modelIdentifier,
      architecture: architecture,
      publisher: publisher,
      repositoryId: repoOrId.isNotEmpty ? repoOrId : 'Local / Unspecified',
      versionOrRevision: versionOrRevision,
      description: description,
      primaryModalityLabel: primaryModality,
      inputModalities: inputs,
      outputModalities: outputs,
      supportedTasks: tasks,
      unsupportedCapabilities: unsupported,
      sizeLabel: model.sizeBytes != null
          ? model.formattedSize
          : (compatSpec != null && compatSpec.estimatedWeightBytes > 0
              ? '~${(compatSpec.estimatedWeightBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB (estimated)'
              : 'Unknown'),
      formatLabel: model.format.label,
      precisionOrQuantization: precisionOrQuant,
      requiredEngine: requiredEngine,
      hardwareRequirements: hardwareReq,
      knownLimitations: limitations,
      license: license,
      parameters: parameters,
      documentationLinks: docLinks,
      documentationNotice: docNotice,
      isImageGenerationModel: isImageGen,
      isVideoGenerationModel: isVideoGen,
      imageInputRole: imgRole,
      supportsAudioInput: caps.supportsAudio,
      supportsDocumentInput: !isImageGen && !isVideoGen,
    );
  }

  /// Validates image-generation parameters against the model's real supported
  /// bounds without silently clamping. Returns a list of human-readable errors.
  static List<String> validateImageGenerationParams({
    required WorkspaceModel model,
    required int steps,
    required double cfgScale,
    required String negativePrompt,
    required int batchSize,
    required double denoiseStrength,
    required bool hasReferenceImage,
    ProviderConnection? connection,
  }) {
    final spec = resolve(model, connection: connection);
    final errors = <String>[];

    ModelParameterSpec? findParam(String name) =>
        spec.parameters.where((p) => p.name == name).firstOrNull;

    final stepsParam = findParam('steps');
    if (stepsParam != null) {
      final err = stepsParam.validate(steps, modelName: model.name);
      if (err != null) errors.add(err);
    }

    final cfgParam = findParam('cfg_scale');
    if (cfgParam != null) {
      final err = cfgParam.validate(cfgScale, modelName: model.name);
      if (err != null) errors.add(err);
    } else if (cfgScale > 0.0) {
      errors.add(
        'Guidance Scale (${cfgScale.toStringAsFixed(1)}) is not configurable for ${model.name} (distilled pipeline requires CFG 0.0).',
      );
    }

    final batchParam = findParam('batch_size');
    if (batchParam != null) {
      final err = batchParam.validate(batchSize, modelName: model.name);
      if (err != null) errors.add(err);
    }

    if (hasReferenceImage) {
      final denoiseParam = findParam('denoise_strength');
      if (denoiseParam != null) {
        final err = denoiseParam.validate(denoiseStrength, modelName: model.name);
        if (err != null) errors.add(err);
      }
    }

    return errors;
  }

  /// Validates text/VLM generation parameters without silently clamping.
  static List<String> validateTextGenerationParams({
    required WorkspaceModel model,
    required double temperature,
    double? topP,
    int? maxTokens,
    ProviderConnection? connection,
  }) {
    final spec = resolve(model, connection: connection);
    final errors = <String>[];

    ModelParameterSpec? findParam(String name) =>
        spec.parameters.where((p) => p.name == name).firstOrNull;

    final tempParam = findParam('temperature');
    if (tempParam != null) {
      final err = tempParam.validate(temperature, modelName: model.name);
      if (err != null) errors.add(err);
    }
    if (topP != null) {
      final topPParam = findParam('top_p');
      if (topPParam != null) {
        final err = topPParam.validate(topP, modelName: model.name);
        if (err != null) errors.add(err);
      }
    }
    if (maxTokens != null) {
      final maxTokParam = findParam('max_tokens');
      if (maxTokParam != null) {
        final err = maxTokParam.validate(maxTokens, modelName: model.name);
        if (err != null) errors.add(err);
      }
    }

    return errors;
  }

  static List<ModelDocumentationLink> _resolveDocumentationLinks({
    required WorkspaceModel model,
    required String repoOrId,
    required ProviderConnection? connection,
    required bool isImageGen,
    required bool isVideoGen,
  }) {
    final links = <ModelDocumentationLink>[];

    // 1. Original model repository & model card
    if (model.source == ModelAcquisitionSource.huggingFace ||
        (repoOrId.contains('/') &&
            !repoOrId.startsWith('http://') &&
            !repoOrId.startsWith('https://') &&
            model.source != ModelAcquisitionSource.github)) {
      final cleanRepo = repoOrId.replaceFirst(RegExp(r'^/+'), '');
      if (cleanRepo.contains('/')) {
        links.add(
          ModelDocumentationLink(
            label: 'Hugging Face Model Card ($cleanRepo)',
            url: 'https://huggingface.co/$cleanRepo',
            sourceKind: 'Repository / Model Card',
          ),
        );
      }
    } else if (model.source == ModelAcquisitionSource.ollamaLibrary ||
        model.format == ModelFormat.ollamaBlob) {
      final family = model.modelIdentifier.split(':').first.trim();
      if (family.isNotEmpty) {
        links.add(
          ModelDocumentationLink(
            label: 'Ollama Library ($family)',
            url: 'https://ollama.com/library/$family',
            sourceKind: 'Repository / Model Card',
          ),
        );
      }
    } else if (model.source == ModelAcquisitionSource.github &&
        repoOrId.contains('/')) {
      links.add(
        ModelDocumentationLink(
          label: 'GitHub Repository ($repoOrId)',
          url: 'https://github.com/$repoOrId',
          sourceKind: 'Repository / Model Card',
        ),
      );
    } else if (model.source == ModelAcquisitionSource.directUrl &&
        (repoOrId.startsWith('https://') || repoOrId.startsWith('http://'))) {
      links.add(
        ModelDocumentationLink(
          label: 'Original Source URL',
          url: repoOrId,
          sourceKind: 'Repository / Model Card',
        ),
      );
    }

    // 2. Official architecture / inference engine documentation
    if (isImageGen || isVideoGen) {
      links.add(
        const ModelDocumentationLink(
          label: 'Hugging Face Diffusers Documentation',
          url: 'https://huggingface.co/docs/diffusers/index',
          sourceKind: 'Official Architecture Docs',
        ),
      );
    } else if (model.format == ModelFormat.ollamaBlob ||
        connection?.kind == ProviderKind.ollama) {
      links.add(
        const ModelDocumentationLink(
          label: 'Ollama API Documentation',
          url: 'https://github.com/ollama/ollama/blob/main/docs/api.md',
          sourceKind: 'Inference Engine Docs',
        ),
      );
    } else if (connection?.kind == ProviderKind.openai) {
      links.add(
        const ModelDocumentationLink(
          label: 'OpenAI Models Documentation',
          url: 'https://platform.openai.com/docs/models',
          sourceKind: 'Official Architecture Docs',
        ),
      );
    } else if (connection?.kind == ProviderKind.anthropic) {
      links.add(
        const ModelDocumentationLink(
          label: 'Anthropic Claude Models Documentation',
          url: 'https://docs.anthropic.com/en/docs/about-claude/models/overview',
          sourceKind: 'Official Architecture Docs',
        ),
      );
    } else if (connection?.kind == ProviderKind.googleGemini) {
      links.add(
        const ModelDocumentationLink(
          label: 'Google Gemini Models Documentation',
          url: 'https://ai.google.dev/gemini-api/docs/models',
          sourceKind: 'Official Architecture Docs',
        ),
      );
    }

    return links;
  }

  static String _inferPublisherFromName(String id) {
    final lower = id.toLowerCase();
    if (lower.startsWith('llama')) return 'Meta';
    if (lower.startsWith('qwen') || lower.startsWith('qwq')) return 'Alibaba / Qwen';
    if (lower.startsWith('gemma')) return 'Google';
    if (lower.startsWith('deepseek')) return 'DeepSeek';
    if (lower.startsWith('mistral') || lower.startsWith('pixtral')) return 'Mistral AI';
    if (lower.startsWith('phi')) return 'Microsoft';
    if (lower.startsWith('llava')) return 'LLaVA';
    return 'Ollama Library';
  }
}
