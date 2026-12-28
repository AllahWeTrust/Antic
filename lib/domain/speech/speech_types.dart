/// Speech capability classification for a provider.
enum SpeechCapability {
  stt('stt', 'STT'),
  tts('tts', 'TTS');

  const SpeechCapability(this.wireName, this.label);

  final String wireName;
  final String label;
}

/// Honest implementation maturity label — never advertise unimplemented
/// providers as functional.
enum SpeechProviderMaturity {
  implementedAndTested('implemented', 'Implemented & Tested'),
  configurableUnverified('configurable', 'Configurable (Unverified)'),
  planned('planned', 'Planned');

  const SpeechProviderMaturity(this.wireName, this.label);

  final String wireName;
  final String label;

  bool get isExecutable => this != SpeechProviderMaturity.planned;
}

enum SpeechAuthStrategy {
  none,
  bearer,
  xiApiKey,
  azureSubscriptionKey,
  deepgramToken,
  apiKeyQuery,
  assemblyAiHeader,
}

/// Comprehensive directory of Local/Self-Hosted and Cloud STT/TTS providers.
/// New providers can be added here without redesigning the integration UI.
enum SpeechProviderKind {
  // ── Local & Self-Hosted TTS / Multimodal ──────────────────────────────────
  osNative(
    'os_native',
    'OS Native Speech',
    isLocal: true,
    supportsStt: true,
    supportsTts: true,
    requiresApiKey: false,
    defaultEndpoint: 'native://system-speech',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.none,
    summary:
        'Built-in Windows System.Speech (TTS & offline Dictation STT) / macOS say / Linux eSpeak NG. Works 100% offline.',
  ),
  piper(
    'piper',
    'Local Piper Neural TTS (Auto-Install)',
    isLocal: true,
    supportsStt: false,
    supportsTts: true,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:18431',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.none,
    summary:
        'Fast offline neural TTS (MIT) managed inside ANTIC.',
  ),
  kokoro(
    'kokoro',
    'Kokoro TTS',
    isLocal: true,
    supportsStt: false,
    supportsTts: true,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:8880/v1',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.bearer,
    summary:
        'High-quality local neural TTS (Apache 2.0) via Kokoro-FastAPI OpenAI-compatible endpoint.',
  ),
  espeakNg(
    'espeak_ng',
    'eSpeak NG',
    isLocal: true,
    supportsStt: false,
    supportsTts: true,
    requiresApiKey: false,
    defaultEndpoint: 'cli://espeak-ng',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.none,
    summary: 'Lightweight local formant synthesizer (GPLv3, user-installed CLI).',
  ),
  coquiTts(
    'coqui_tts',
    'Coqui TTS',
    isLocal: true,
    supportsStt: false,
    supportsTts: true,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:5002',
    maturity: SpeechProviderMaturity.configurableUnverified,
    authStrategy: SpeechAuthStrategy.none,
    summary: 'Self-hosted Coqui TTS server (/api/tts).',
  ),
  sherpaOnnx(
    'sherpa_onnx',
    'sherpa-onnx',
    isLocal: true,
    supportsStt: true,
    supportsTts: true,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:6006',
    maturity: SpeechProviderMaturity.configurableUnverified,
    authStrategy: SpeechAuthStrategy.none,
    summary: 'Offline ONNX STT & TTS runtime (Apache 2.0, local server).',
  ),

  // ── Local & Self-Hosted STT ───────────────────────────────────────────────
  whisperCpp(
    'whisper_cpp',
    'whisper.cpp',
    isLocal: true,
    supportsStt: true,
    supportsTts: false,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:8080',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.none,
    summary:
        'Local C/C++ Whisper inference server (/inference multipart endpoint, MIT).',
  ),
  fasterWhisper(
    'faster_whisper',
    'Whisper Large V3',
    isLocal: true,
    supportsStt: true,
    supportsTts: false,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:18430/v1',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.bearer,
    summary:
        'OpenAI Whisper Large V3 via faster-whisper — local offline STT (MIT).',
  ),
  voxcpm2(
    'voxcpm2',
    'VoxCPM2',
    isLocal: true,
    supportsStt: false,
    supportsTts: true,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:18432',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.none,
    summary:
        'OpenBMB VoxCPM2 — multilingual expressive neural TTS & voice cloning (Apache 2.0), auto-installed inside ANTIC.',
  ),
  seamlessM4tV2(
    'seamless_m4t_v2',
    'SeamlessM4T v2',
    isLocal: true,
    supportsStt: true,
    supportsTts: true,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:18433',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.none,
    summary:
        'Meta SeamlessM4T v2 — unified local STT & TTS.',
  ),
  customLocal(
    'custom_local',
    'Custom Local Speech Engine',
    isLocal: true,
    supportsStt: true,
    supportsTts: true,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:8080',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.bearer,
    summary:
        'Connect any custom local speech model or inference engine, including specialized language or dialect models.',
  ),
  whisper(
    'whisper',
    'Whisper (Local Server)',
    isLocal: true,
    supportsStt: true,
    supportsTts: false,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:9000',
    maturity: SpeechProviderMaturity.configurableUnverified,
    authStrategy: SpeechAuthStrategy.none,
    summary: 'Self-hosted Whisper ASR webservice (/asr).',
  ),
  vosk(
    'vosk',
    'Vosk',
    isLocal: true,
    supportsStt: true,
    supportsTts: false,
    requiresApiKey: false,
    defaultEndpoint: 'http://127.0.0.1:2700',
    maturity: SpeechProviderMaturity.configurableUnverified,
    authStrategy: SpeechAuthStrategy.none,
    summary: 'Lightweight offline STT server (Apache 2.0).',
  ),

  // ── Cloud STT & TTS ───────────────────────────────────────────────────────
  openai(
    'openai_speech',
    'OpenAI Audio',
    isLocal: false,
    supportsStt: true,
    supportsTts: true,
    requiresApiKey: true,
    defaultEndpoint: 'https://api.openai.com/v1',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.bearer,
    summary:
        'OpenAI Audio API — /v1/audio/transcriptions & /v1/audio/speech.',
  ),
  elevenLabs(
    'elevenlabs',
    'ElevenLabs',
    isLocal: false,
    supportsStt: false,
    supportsTts: true,
    requiresApiKey: true,
    defaultEndpoint: 'https://api.elevenlabs.io/v1',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.xiApiKey,
    summary:
        'Native ElevenLabs TTS (/text-to-speech/{voice_id}) with live /voices discovery.',
  ),
  deepgram(
    'deepgram',
    'Deepgram',
    isLocal: false,
    supportsStt: true,
    supportsTts: true,
    requiresApiKey: true,
    defaultEndpoint: 'https://api.deepgram.com/v1',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.deepgramToken,
    summary:
        'Native Deepgram Aura TTS (/speak) and Nova STT (/listen) with Token auth.',
  ),
  googleCloud(
    'google_cloud_speech',
    'Google Cloud Speech',
    isLocal: false,
    supportsStt: true,
    supportsTts: true,
    requiresApiKey: true,
    defaultEndpoint: 'https://texttospeech.googleapis.com/v1',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.apiKeyQuery,
    summary:
        'Native Google Cloud TTS (/text:synthesize) and STT (/speech:recognize).',
  ),
  azureSpeech(
    'azure_speech',
    'Microsoft Azure Speech',
    isLocal: false,
    supportsStt: true,
    supportsTts: true,
    requiresApiKey: true,
    defaultEndpoint: 'https://eastus.tts.speech.microsoft.com',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.azureSubscriptionKey,
    summary:
        'Native Azure SSML TTS (/cognitiveservices/v1) and STT with subscription key.',
  ),
  assemblyAi(
    'assemblyai',
    'AssemblyAI',
    isLocal: false,
    supportsStt: true,
    supportsTts: false,
    requiresApiKey: true,
    defaultEndpoint: 'https://api.assemblyai.com/v2',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.assemblyAiHeader,
    summary: 'Native AssemblyAI upload & transcription API (/v2/upload + /v2/transcript).',
  ),
  cartesia(
    'cartesia',
    'Cartesia',
    isLocal: false,
    supportsStt: false,
    supportsTts: true,
    requiresApiKey: true,
    defaultEndpoint: 'https://api.cartesia.ai',
    maturity: SpeechProviderMaturity.configurableUnverified,
    authStrategy: SpeechAuthStrategy.bearer,
    summary: 'Low-latency Sonic TTS (/tts/bytes).',
  ),
  playHt(
    'playht',
    'PlayHT',
    isLocal: false,
    supportsStt: false,
    supportsTts: true,
    requiresApiKey: true,
    defaultEndpoint: 'https://api.play.ht/api/v2',
    maturity: SpeechProviderMaturity.configurableUnverified,
    authStrategy: SpeechAuthStrategy.bearer,
    summary: 'PlayHT neural TTS API.',
  ),
  speechmatics(
    'speechmatics',
    'Speechmatics',
    isLocal: false,
    supportsStt: true,
    supportsTts: false,
    requiresApiKey: true,
    defaultEndpoint: 'https://asr.api.speechmatics.com/v2',
    maturity: SpeechProviderMaturity.configurableUnverified,
    authStrategy: SpeechAuthStrategy.bearer,
    summary: 'Speechmatics batch & real-time ASR.',
  ),
  gladia(
    'gladia',
    'Gladia',
    isLocal: false,
    supportsStt: true,
    supportsTts: false,
    requiresApiKey: true,
    defaultEndpoint: 'https://api.gladia.io/v2',
    maturity: SpeechProviderMaturity.configurableUnverified,
    authStrategy: SpeechAuthStrategy.xiApiKey,
    summary: 'Gladia multilingual transcription API.',
  ),
  amazonPolly(
    'amazon_polly',
    'Amazon Polly',
    isLocal: false,
    supportsStt: false,
    supportsTts: true,
    requiresApiKey: true,
    defaultEndpoint: 'https://polly.us-east-1.amazonaws.com',
    maturity: SpeechProviderMaturity.planned,
    authStrategy: SpeechAuthStrategy.bearer,
    summary: 'Planned — requires AWS SigV4 request signing.',
  ),
  amazonTranscribe(
    'amazon_transcribe',
    'Amazon Transcribe',
    isLocal: false,
    supportsStt: true,
    supportsTts: false,
    requiresApiKey: true,
    defaultEndpoint: 'https://transcribe.us-east-1.amazonaws.com',
    maturity: SpeechProviderMaturity.planned,
    authStrategy: SpeechAuthStrategy.bearer,
    summary: 'Planned — requires AWS SigV4 + S3/streaming signing.',
  ),
  customHttp(
    'custom_http',
    'Custom Cloud Speech API',
    isLocal: false,
    supportsStt: true,
    supportsTts: true,
    requiresApiKey: false,
    defaultEndpoint: 'https://api.example.com',
    maturity: SpeechProviderMaturity.implementedAndTested,
    authStrategy: SpeechAuthStrategy.bearer,
    summary:
        'Universal custom cloud HTTP speech connector (configure endpoint, auth header/query key, TTS/STT paths & dialect specialization).',
  );

  /// Clean scoped options shown in the Add Speech Provider picker:
  /// - 3 recommended local neural models (Whisper Large V3, VoxCPM2, SeamlessM4T v2)
  /// - 4 default cloud providers (Google Cloud Speech, OpenAI Audio, Azure Speech, ElevenLabs)
  /// - 2 universal custom options (Custom Local, Custom Cloud)
  /// (No legacy OS Native / Windows SAPI bloat.)
  static const List<SpeechProviderKind> pickerOptions = [
    fasterWhisper,
    voxcpm2,
    seamlessM4tV2,
    googleCloud,
    openai,
    azureSpeech,
    elevenLabs,
    customLocal,
    customHttp,
  ];

  const SpeechProviderKind(
    this.wireName,
    this.label, {
    required this.isLocal,
    required this.supportsStt,
    required this.supportsTts,
    required this.requiresApiKey,
    required this.defaultEndpoint,
    required this.maturity,
    required this.authStrategy,
    required this.summary,
  });

  final String wireName;
  final String label;
  final bool isLocal;
  final bool supportsStt;
  final bool supportsTts;
  final bool requiresApiKey;
  final String defaultEndpoint;
  final SpeechProviderMaturity maturity;
  final SpeechAuthStrategy authStrategy;
  final String summary;

  String get capabilityBadge {
    if (supportsStt && supportsTts) return 'STT + TTS';
    if (supportsStt) return 'STT';
    return 'TTS';
  }

  static SpeechProviderKind fromWire(String? v) =>
      SpeechProviderKind.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => SpeechProviderKind.osNative,
      );
}
