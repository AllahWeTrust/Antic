import 'dart:convert';

/// Explicit modality capabilities distinguishing what a registered model can
/// genuinely execute (never assuming vision == image generation, or that
/// Ollama's text API generates images/videos).
enum ModelModalityCapability {
  textGeneration('text_generation', 'Text Generation'),
  visionUnderstanding('vision_understanding', 'Vision / Image Understanding'),
  imageGeneration('image_generation', 'Image Generation'),
  imageEditing('image_editing', 'Image Editing'),
  textToVideo('text_to_video', 'Text-to-Video'),
  imageToVideo('image_to_video', 'Image-to-Video'),
  videoUnderstanding('video_understanding', 'Video Understanding'),
  audioGeneration('audio_generation', 'Audio Generation'),
  audioUnderstanding('audio_understanding', 'Audio Understanding');

  const ModelModalityCapability(this.wireName, this.label);

  final String wireName;
  final String label;

  static ModelModalityCapability? tryFromWire(String? v) {
    if (v == null) return null;
    for (final e in ModelModalityCapability.values) {
      if (e.wireName == v) return e;
    }
    return null;
  }

  static Set<ModelModalityCapability> decodeSet(String rawJson) {
    if (rawJson.trim().isEmpty || rawJson.trim() == '[]') return const {};
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is List) {
        final out = <ModelModalityCapability>{};
        for (final item in decoded) {
          final cap = tryFromWire(item?.toString());
          if (cap != null) out.add(cap);
        }
        return out;
      }
    } catch (_) {}
    return const {};
  }

  static String encodeSet(Iterable<ModelModalityCapability> caps) =>
      jsonEncode([for (final c in caps) c.wireName]);
}

/// Supported media-generation task types (strictly separate from text chat).
enum MediaGenerationTask {
  textToImage('text_to_image', 'Text-to-Image', isVideo: false, needsInputImage: false),
  imageToImage('image_to_image', 'Image-to-Image', isVideo: false, needsInputImage: true),
  imageEditing('image_editing', 'Image Editing', isVideo: false, needsInputImage: true),
  textToVideo('text_to_video', 'Text-to-Video', isVideo: true, needsInputImage: false),
  imageToVideo('image_to_video', 'Image-to-Video', isVideo: true, needsInputImage: true);

  const MediaGenerationTask(
    this.wireName,
    this.label, {
    required this.isVideo,
    required this.needsInputImage,
  });

  final String wireName;
  final String label;
  final bool isVideo;
  final bool needsInputImage;

  ModelModalityCapability get requiredModality => switch (this) {
    MediaGenerationTask.textToImage => ModelModalityCapability.imageGeneration,
    MediaGenerationTask.imageToImage ||
    MediaGenerationTask.imageEditing => ModelModalityCapability.imageEditing,
    MediaGenerationTask.textToVideo => ModelModalityCapability.textToVideo,
    MediaGenerationTask.imageToVideo => ModelModalityCapability.imageToVideo,
  };

  static MediaGenerationTask fromWire(String? v) =>
      MediaGenerationTask.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => MediaGenerationTask.textToImage,
      );
}

/// Dedicated local/self-hosted media generation backends.
enum MediaGenerationBackendKind {
  anticManagedDiffusers(
    'antic_managed_diffusers',
    'ANTIC Managed Runtime (PyTorch + Diffusers)',
  ),
  comfyUi('comfyui', 'ComfyUI (Optional External Server)');

  const MediaGenerationBackendKind(this.wireName, this.label);
  final String wireName;
  final String label;

  static MediaGenerationBackendKind fromWire(String? v) =>
      MediaGenerationBackendKind.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => MediaGenerationBackendKind.anticManagedDiffusers,
      );
}

/// Unified media generation request executed via a dedicated media backend
/// adapter (ANTIC Managed Diffusers Runtime or optional ComfyUI workflow API).
class MediaGenerationRequest {
  const MediaGenerationRequest({
    required this.task,
    required this.endpointUrl,
    required this.checkpointName,
    required this.prompt,
    this.backend = MediaGenerationBackendKind.anticManagedDiffusers,
    this.negativePrompt = '',
    this.inputImagePath,
    this.width = 512,
    this.height = 512,
    this.steps = 20,
    this.cfgScale = 7.0,
    this.seed,
    this.batchSize = 1,
    this.denoiseStrength = 0.75,
    this.durationSeconds = 2,
    this.fps = 8,
    this.supportsNegativePrompt = true,
    this.cpuOffload = false,
  });

  final MediaGenerationTask task;
  final MediaGenerationBackendKind backend;
  final String endpointUrl;
  final String checkpointName;
  final String prompt;
  final String negativePrompt;
  final String? inputImagePath;
  final int width;
  final int height;
  final int steps;
  final double cfgScale;
  final int? seed;
  final int batchSize;
  final double denoiseStrength;
  final int durationSeconds;
  final int fps;
  final bool supportsNegativePrompt;
  final bool cpuOffload;

  int get frameCount => (durationSeconds * fps).clamp(8, 128);
}

class MediaGenerationProgress {
  const MediaGenerationProgress({
    required this.stage,
    this.progress = 0.0,
    this.promptId = '',
    this.previewPath,
    this.previewStep = 0,
  });

  final String stage;
  final double progress;
  final String promptId;
  final String? previewPath;
  final int previewStep;
}

/// Persisted generated image or video asset saved inside workspace storage.
class GeneratedMediaItem {
  const GeneratedMediaItem({
    required this.id,
    required this.workspaceId,
    required this.modelId,
    required this.runtimeEndpoint,
    required this.task,
    required this.prompt,
    this.negativePrompt = '',
    required this.filePath,
    required this.mimeType,
    required this.width,
    required this.height,
    this.durationSeconds = 0,
    this.fps = 0,
    this.paramsJson = '{}',
    required this.createdAt,
  });

  final String id;
  final String workspaceId;
  final String modelId;
  final String runtimeEndpoint;
  final MediaGenerationTask task;
  final String prompt;
  final String negativePrompt;
  final String filePath;
  final String mimeType;
  final int width;
  final int height;
  final int durationSeconds;
  final int fps;
  final String paramsJson;
  final DateTime createdAt;

  bool get isVideo => task.isVideo || mimeType.startsWith('video/');
}
