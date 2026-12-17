/// Classification of a model registered in a workspace's Model Hub.
enum ModelCategory {
  remoteApi('remote_api', 'Remote API'),
  localArtifact('local_artifact', 'Local Artifact'),
  endpointExposed('endpoint_exposed', 'Inference Endpoint');

  const ModelCategory(this.wireName, this.label);

  final String wireName;
  final String label;

  static ModelCategory fromWire(String? v) => ModelCategory.values.firstWhere(
    (e) => e.wireName == v,
    orElse: () => ModelCategory.remoteApi,
  );
}

/// Source through which a model was registered or downloaded.
enum ModelAcquisitionSource {
  huggingFace('hugging_face', 'Hugging Face'),
  ollamaLibrary('ollama_library', 'Ollama Library'),
  github('github', 'GitHub'),
  directUrl('direct_url', 'Direct URL'),
  localImport('local_import', 'Local Import'),
  providerApi('provider_api', 'Provider API');

  const ModelAcquisitionSource(this.wireName, this.label);

  final String wireName;
  final String label;

  static ModelAcquisitionSource fromWire(String? v) =>
      ModelAcquisitionSource.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => ModelAcquisitionSource.providerApi,
      );
}

/// Artifact format for downloaded or imported models.
enum ModelFormat {
  gguf('gguf', 'GGUF'),
  safetensors('safetensors', 'Safetensors'),
  pytorch('pytorch', 'PyTorch'),
  onnx('onnx', 'ONNX'),
  diffusers('diffusers', 'Diffusers'),
  ollamaBlob('ollama_blob', 'Ollama'),
  remoteApi('remote_api', 'API'),
  other('other', 'Other');

  const ModelFormat(this.wireName, this.label);

  final String wireName;
  final String label;

  static ModelFormat fromWire(String? v) => ModelFormat.values.firstWhere(
    (e) => e.wireName == v,
    orElse: () => ModelFormat.other,
  );

  static ModelFormat inferFromFilename(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.gguf')) return ModelFormat.gguf;
    if (lower.endsWith('.safetensors')) return ModelFormat.safetensors;
    if (lower.endsWith('.bin') ||
        lower.endsWith('.pt') ||
        lower.endsWith('.pth') ||
        lower.endsWith('.ckpt')) {
      return ModelFormat.pytorch;
    }
    if (lower.endsWith('.onnx')) return ModelFormat.onnx;
    return ModelFormat.other;
  }

  static bool isArchiveFilename(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.zip') ||
        lower.endsWith('.tar') ||
        lower.endsWith('.tar.gz') ||
        lower.endsWith('.tgz');
  }
}

/// Provider-agnostic connection types supported in Provider Connections.
enum ProviderKind {
  openai(
    'openai',
    'OpenAI',
    'https://api.openai.com/v1',
    requiresApiKey: true,
    isHostedApi: true,
  ),
  anthropic(
    'anthropic',
    'Anthropic',
    'https://api.anthropic.com/v1',
    requiresApiKey: true,
    isHostedApi: true,
  ),
  googleGemini(
    'google_gemini',
    'Google Gemini',
    'https://generativelanguage.googleapis.com/v1beta',
    requiresApiKey: true,
    isHostedApi: true,
  ),
  openRouter(
    'openrouter',
    'OpenRouter',
    'https://openrouter.ai/api/v1',
    requiresApiKey: true,
    isHostedApi: true,
  ),
  ollama(
    'ollama',
    'Ollama',
    'http://127.0.0.1:11434',
    requiresApiKey: false,
    isHostedApi: false,
  ),
  lmStudio(
    'lm_studio',
    'LM Studio',
    'http://127.0.0.1:1234/v1',
    requiresApiKey: false,
    isHostedApi: false,
  ),
  comfyUi(
    'comfyui',
    'ComfyUI',
    'http://127.0.0.1:8188',
    requiresApiKey: false,
    isHostedApi: false,
  ),
  anticManagedRuntime(
    'antic_managed_runtime',
    'ANTIC Managed Runtime',
    'http://127.0.0.1:18420',
    requiresApiKey: false,
    isHostedApi: false,
  ),
  openaiCompatible(
    'openai_compatible',
    'OpenAI-Compatible',
    'http://127.0.0.1:8000/v1',
    requiresApiKey: false,
    isHostedApi: false,
  ),
  customEndpoint(
    'custom_endpoint',
    'Custom Endpoint',
    'http://127.0.0.1:8080',
    requiresApiKey: false,
    isHostedApi: false,
  );

  const ProviderKind(
    this.wireName,
    this.label,
    this.defaultEndpoint, {
    required this.requiresApiKey,
    required this.isHostedApi,
  });

  final String wireName;
  final String label;
  final String defaultEndpoint;
  final bool requiresApiKey;

  /// Hosted APIs (OpenAI, Anthropic, Gemini, OpenRouter) expose remote models
  /// only and are never treated as downloadable local weight files.
  final bool isHostedApi;

  static ProviderKind fromWire(String? v) => ProviderKind.values.firstWhere(
    (e) => e.wireName == v,
    orElse: () => ProviderKind.openaiCompatible,
  );
}

enum DownloadStatus {
  queued('Queued'),
  checkingSpace('Checking disk space'),
  downloading('Downloading'),
  verifying('Verifying checksum'),
  completed('Completed'),
  paused('Paused'),
  cancelled('Cancelled'),
  failed('Failed');

  const DownloadStatus(this.label);

  final String label;

  bool get isActive =>
      this == DownloadStatus.queued ||
      this == DownloadStatus.checkingSpace ||
      this == DownloadStatus.downloading ||
      this == DownloadStatus.verifying;
}

/// Explicit runtime readiness status for a registered workspace model.
/// A model is NEVER marked [ready] until a real inference test succeeds.
enum InferenceConfigStatus {
  notConfigured('not_configured', 'Not Configured'),
  configurationRequired('configuration_required', 'Configuration Required'),
  testing('testing', 'Testing'),
  loading('loading', 'Loading Model'),
  ready('ready', 'Ready'),
  unavailable('unavailable', 'Unavailable'),
  incompatible('incompatible', 'Incompatible');

  const InferenceConfigStatus(this.wireName, this.label);

  final String wireName;
  final String label;

  static InferenceConfigStatus fromWire(String? v) =>
      InferenceConfigStatus.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => InferenceConfigStatus.notConfigured,
      );
}
