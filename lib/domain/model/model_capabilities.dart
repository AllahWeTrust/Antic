import '../media/media_generation.dart';
import '../runtime/model_compatibility_registry.dart';
import 'model_entities.dart';
import 'model_types.dart';
import 'universal_connector.dart';

/// Explicit classification of how a model consumes an attached image.
enum ModelImageInputRole {
  unsupported('Unsupported'),
  imageUnderstanding('Image Understanding'),
  imageToImage('Image-to-Image Reference');

  const ModelImageInputRole(this.label);
  final String label;
}

/// Describes verified/inferred runtime capabilities for a [WorkspaceModel].
/// Used to gate UI controls (such as reasoning effort, tool calling, and
/// image/video generation) and validate attachments before sending requests.
class ModelCapabilities {
  const ModelCapabilities({
    this.supportsVision = false,
    this.supportsAudio = false,
    this.supportsReasoning = false,
    this.supportsNativeTools = false,
    this.modalities = const {ModelModalityCapability.textGeneration},
    this.supportedReasoningEfforts = const [],
    this.defaultReasoningEffort = '',
    this.supportsTopP = true,
    this.defaultTemperature = 0.7,
    this.maxTemperature = 2.0,
    this.defaultTopP = 0.95,
    this.defaultMaxTokens = 2048,
    this.maxContextTokens = 8192,
  });

  final bool supportsVision;
  final bool supportsAudio;
  final bool supportsReasoning;
  final bool supportsNativeTools;
  final Set<ModelModalityCapability> modalities;
  final List<String> supportedReasoningEfforts;
  final String defaultReasoningEffort;
  final bool supportsTopP;
  final double defaultTemperature;
  final double maxTemperature;
  final double defaultTopP;
  final int defaultMaxTokens;
  final int maxContextTokens;

  bool supports(ModelModalityCapability cap) => modalities.contains(cap);
}

class ModelCapabilitiesResolver {
  const ModelCapabilitiesResolver._();

  static ModelCapabilities resolve(
    WorkspaceModel model, {
    ProviderConnection? connection,
  }) {
    final id = '${model.modelIdentifier} ${model.name} ${model.architecture}'
        .toLowerCase();

    final connectorDef = connection == null
        ? null
        : UniversalConnectorDefinition.tryParse(connection.templateConfigJson);

    final isVision =
        (connectorDef?.supportsVision ?? false) ||
        id.contains('vision') ||
        id.contains('llava') ||
        id.contains('vl') ||
        id.contains('pixtral') ||
        id.contains('gemma3') ||
        id.contains('gemma-3') ||
        id.contains('minicpm-v') ||
        id.contains('gpt-4o') ||
        id.contains('gpt-4.1') ||
        id.contains('gpt-5') ||
        id.contains('claude-3') ||
        id.contains('claude-4') ||
        id.contains('claude-sonnet-4') ||
        id.contains('claude-opus-4') ||
        id.contains('gemini-1.5') ||
        id.contains('gemini-2') ||
        id.contains('gemini-3');

    final isAudio =
        (connectorDef?.supportsAudio ?? false) ||
        id.contains('gemini-1.5') ||
        id.contains('gemini-2') ||
        id.contains('gemini-3') ||
        id.contains('gpt-4o-audio') ||
        id.contains('audio');

    final isReasoning =
        (connectorDef?.supportsReasoning ?? false) ||
        id.contains('o1') ||
        id.contains('o3') ||
        id.contains('o4') ||
        id.contains('gpt-5') ||
        id.contains('deepseek-r1') ||
        id.contains('qwq') ||
        id.contains('qwen3') ||
        id.contains('thinking') ||
        id.contains('claude-3.7') ||
        id.contains('claude-4') ||
        id.contains('claude-sonnet-4') ||
        id.contains('claude-opus-4') ||
        id.contains('gemini-2.5') ||
        id.contains('gemini-3');

    final efforts = isReasoning
        ? const ['Auto', 'Low', 'Medium', 'High']
        : const <String>[];

    final isOllama =
        model.format == ModelFormat.ollamaBlob ||
        connection?.kind == ProviderKind.ollama;
    final isComfyUi = connection?.kind == ProviderKind.comfyUi;
    final isAnticManaged =
        connection?.kind == ProviderKind.anticManagedRuntime;

    final explicitModalities = ModelModalityCapability.decodeSet(
      model.capabilitiesJson,
    );
    final modalities = <ModelModalityCapability>{...explicitModalities};
    if (modalities.isEmpty) {
      if (isComfyUi || isAnticManaged) {
        final isVideoCheckpoint =
            id.contains('svd') ||
            id.contains('animatediff') ||
            id.contains('wan') ||
            id.contains('cogvideo') ||
            id.contains('ltx') ||
            id.contains('hunyuan') ||
            id.contains('video');
        if (isVideoCheckpoint) {
          modalities.add(ModelModalityCapability.textToVideo);
          modalities.add(ModelModalityCapability.imageToVideo);
        } else {
          modalities.add(ModelModalityCapability.imageGeneration);
          modalities.add(ModelModalityCapability.imageEditing);
        }
      } else {
        modalities.add(ModelModalityCapability.textGeneration);
        if (isVision) modalities.add(ModelModalityCapability.visionUnderstanding);
        if (isAudio) modalities.add(ModelModalityCapability.audioUnderstanding);
        if (id.contains('gemini-2') || id.contains('gemini-3')) {
          modalities.add(ModelModalityCapability.videoUnderstanding);
        }
      }
    }
    // Never advertise unsupported Ollama image/video generation capabilities.
    if (isOllama) {
      modalities.remove(ModelModalityCapability.imageGeneration);
      modalities.remove(ModelModalityCapability.imageEditing);
      modalities.remove(ModelModalityCapability.textToVideo);
      modalities.remove(ModelModalityCapability.imageToVideo);
    }

    // Native tool calling: only true for models/connectors that genuinely support it.
    final bool supportsNativeTools;
    if (isComfyUi) {
      supportsNativeTools = false;
    } else if (connectorDef != null) {
      supportsNativeTools = connectorDef.supportsTools;
    } else if (id.contains('tinyllama') ||
        id.contains('phi-2') ||
        id.contains('phi2') ||
        id.contains('gemma:2b') ||
        id.contains('gemma2:2b') ||
        id.contains('orca-mini')) {
      supportsNativeTools = false;
    } else {
      supportsNativeTools =
          id.contains('gpt-4') ||
          id.contains('gpt-5') ||
          id.contains('o1') ||
          id.contains('o3') ||
          id.contains('o4') ||
          id.contains('claude-3') ||
          id.contains('claude-4') ||
          id.contains('gemini') ||
          id.contains('llama3.1') ||
          id.contains('llama3.2') ||
          id.contains('llama3.3') ||
          id.contains('llama-3.1') ||
          id.contains('llama-3.2') ||
          id.contains('llama-3.3') ||
          id.contains('qwen2.5') ||
          id.contains('qwen3') ||
          id.contains('mistral') ||
          id.contains('mixtral') ||
          id.contains('deepseek');
    }

    // Model-family-specific recommended default temperature & top_p.
    final bool isCodeModel =
        id.contains('coder') ||
        id.contains('codellama') ||
        id.contains('codestral') ||
        id.contains('starcoder') ||
        id.contains('devstral');

    final double defaultTemp;
    final double defaultTopP;
    final double maxTemp;
    if (isCodeModel) {
      defaultTemp = 0.2;
      defaultTopP = 0.95;
      maxTemp = 2.0;
    } else if (id.contains('deepseek-r1') ||
        id.contains('qwq') ||
        id.contains('qwen3')) {
      defaultTemp = 0.6;
      defaultTopP = 0.95;
      maxTemp = 2.0;
    } else if (id.contains('claude')) {
      defaultTemp = 1.0;
      defaultTopP = 0.99;
      maxTemp = 1.0;
    } else if (id.contains('gemini') || id.contains('gemma')) {
      defaultTemp = 1.0;
      defaultTopP = 0.95;
      maxTemp = 2.0;
    } else if (id.contains('llama3') || id.contains('llama-3')) {
      defaultTemp = 0.6;
      defaultTopP = 0.9;
      maxTemp = 2.0;
    } else if (isReasoning) {
      defaultTemp = 1.0;
      defaultTopP = 0.95;
      maxTemp = 2.0;
    } else {
      defaultTemp = 0.7;
      defaultTopP = 0.95;
      maxTemp = 2.0;
    }

    // True native model context window sizing (tiny legacy models keep their
    // real hardware/RoPE caps so they compact safely; modern models get their
    // full native context window while Ollama scales num_ctx dynamically).
    final int resolvedContextTokens;
    if (id.contains('tinyllama') ||
        id.contains('phi-2') ||
        id.contains('phi2') ||
        id.contains('orca-mini')) {
      resolvedContextTokens = 2048;
    } else if (id.contains('smollm:135m') ||
        id.contains('smollm:360m') ||
        id.contains('smollm2:135m') ||
        id.contains('smollm2:360m') ||
        id.contains('llama2') ||
        id.contains('vicuna') ||
        id.contains('stablelm')) {
      resolvedContextTokens = 4096;
    } else if (id.contains('gemma:2b') ||
        id.contains('gemma2:2b') ||
        id.contains('smollm')) {
      resolvedContextTokens = 8192;
    } else if (id.contains('gemini-1.5') ||
        id.contains('gemini-2') ||
        id.contains('gemini-3') ||
        id.contains('gpt-4.1')) {
      resolvedContextTokens = 1000000;
    } else if (id.contains('gpt-5')) {
      resolvedContextTokens = 400000;
    } else if (id.contains('qwen3.5') || id.contains('qwen3-coder')) {
      resolvedContextTokens = 262144;
    } else if (id.contains('claude-3') ||
        id.contains('claude-4') ||
        id.contains('o3') ||
        id.contains('o4') ||
        id.contains('o1')) {
      resolvedContextTokens = 200000;
    } else if (id.contains('qwen2.5:0.5b') ||
        id.contains('qwen2.5:1.5b') ||
        id.contains('qwen3:0.6b') ||
        id.contains('qwen3:1.7b')) {
      resolvedContextTokens = 32768;
    } else if (id.contains('qwen3') ||
        id.contains('qwen2.5') ||
        id.contains('llama3.1') ||
        id.contains('llama3.2') ||
        id.contains('llama3.3') ||
        id.contains('llama-3.1') ||
        id.contains('llama-3.2') ||
        id.contains('llama-3.3') ||
        id.contains('deepseek') ||
        id.contains('gemma3') ||
        id.contains('gemma-3') ||
        id.contains('mistral') ||
        id.contains('mixtral') ||
        id.contains('gpt-4o')) {
      resolvedContextTokens = 131072;
    } else if (isOllama) {
      resolvedContextTokens = 32768;
    } else {
      resolvedContextTokens = 128000;
    }

    final int resolvedDefaultMaxTokens = resolvedContextTokens <= 2048
        ? 512
        : (resolvedContextTokens <= 4096
              ? 1024
              : (isOllama ? 2048 : 4096));

    return ModelCapabilities(
      supportsVision:
          isVision ||
          modalities.contains(ModelModalityCapability.visionUnderstanding),
      supportsAudio:
          isAudio ||
          modalities.contains(ModelModalityCapability.audioUnderstanding),
      supportsReasoning: isReasoning,
      supportsNativeTools: supportsNativeTools,
      modalities: Set.unmodifiable(modalities),
      supportedReasoningEfforts: efforts,
      defaultReasoningEffort: isReasoning ? 'Medium' : '',
      supportsTopP: true,
      defaultTemperature: defaultTemp,
      maxTemperature: maxTemp,
      defaultTopP: defaultTopP,
      defaultMaxTokens: resolvedDefaultMaxTokens,
      maxContextTokens: resolvedContextTokens,
    );
  }

    /// Determines how [model] handles an attached image (strictly separating
  /// image understanding for VLMs from image-to-image conditioning for
  /// diffusion models).
  static ModelImageInputRole resolveImageInputRole({
    required WorkspaceModel model,
    ProviderConnection? connection,
  }) {
    final caps = resolve(model, connection: connection);
    if (caps.supports(ModelModalityCapability.imageGeneration)) {
      final spec = ModelCompatibilityRegistry.resolveImageSpecForModel(
        repoOrId: model.sourceRepo.isNotEmpty
            ? model.sourceRepo
            : model.modelIdentifier,
        architecture: model.architecture,
      );
      return spec.supportsImageToImage
          ? ModelImageInputRole.imageToImage
          : ModelImageInputRole.unsupported;
    }
    if (caps.supportsVision) {
      return ModelImageInputRole.imageUnderstanding;
    }
    return ModelImageInputRole.unsupported;
  }

  /// Checks whether [attachments] can be processed by [model].
  /// Returns a list of human-readable incompatibility reasons (empty if valid).
  static List<String> checkAttachmentCompatibility({
    required WorkspaceModel model,
    required List<PlaygroundAttachment> attachments,
    ProviderConnection? connection,
  }) {
    if (attachments.isEmpty) return const [];
    final caps = resolve(model, connection: connection);
    final issues = <String>[];
    final hasImages = attachments.any(
      (a) => a.kind == PlaygroundAttachmentKind.image,
    );
    final hasAudio = attachments.any(
      (a) => a.kind == PlaygroundAttachmentKind.audio,
    );

    if (hasImages) {
      final role = resolveImageInputRole(model: model, connection: connection);
      if (role == ModelImageInputRole.unsupported) {
        if (caps.supports(ModelModalityCapability.imageGeneration)) {
          issues.add(
            '"${model.name}" supports text-to-image generation but does not support reference-image editing. Select an image-to-image model (e.g. FLUX.2 Klein, SDXL Turbo, or SD Turbo) to modify your uploaded photograph.',
          );
        } else {
          issues.add(
            '"${model.name}" does not support image inputs. Switch to a vision-capable model (e.g. llama3.2-vision, llava, gemma3, gpt-4o, claude, or gemini).',
          );
        }
      }
    }
    if (hasAudio && !caps.supportsAudio) {
      issues.add(
        '"${model.name}" does not support direct audio inputs. Switch to an audio-capable model (e.g. Gemini 2.5 or GPT-4o Audio).',
      );
    }
    return issues;
  }

  /// Finds registered workspace models compatible with [attachments].
  static List<WorkspaceModel> findCompatibleModels({
    required List<WorkspaceModel> allModels,
    required List<PlaygroundAttachment> attachments,
    required List<ProviderConnection> providers,
  }) {
    return allModels.where((m) {
      final conn = providers
          .where((p) => p.id == m.providerConnectionId)
          .firstOrNull;
      return checkAttachmentCompatibility(
        model: m,
        attachments: attachments,
        connection: conn,
      ).isEmpty;
    }).toList(growable: false);
  }
}
