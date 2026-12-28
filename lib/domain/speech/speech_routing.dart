// Adaptive multilingual & dialect speech routing, recommended neural model
// catalog (Whisper Large V3, VoxCPM2, SeamlessM4T v2), default cloud provider
// catalog (Google Cloud Speech, OpenAI Audio, Azure Speech, ElevenLabs), and
// optional TTS playback debug metadata.

import 'dart:convert';

import 'language_detector.dart';
import 'speech_entities.dart';
import 'speech_types.dart';

/// Shared global scope ID used to store machine-wide installed speech engines
/// and cloud credentials once (zero duplication across workspaces).
const String kGlobalSpeechScopeId = '__global__';

/// Where local speech models (Whisper / VoxCPM2 / SeamlessM4T / Custom Local)
/// execute when interacting with a Remote Workspace from a Desktop client.
enum SpeechExecutionTarget {
  workspaceHost('remote_host', 'Remote Host'),
  localDevice('this_device', 'This Device');

  const SpeechExecutionTarget(this.wireName, this.label);

  final String wireName;
  final String label;

  static SpeechExecutionTarget fromWire(String? v) =>
      SpeechExecutionTarget.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => SpeechExecutionTarget.workspaceHost,
      );
}

/// User routing priority for adaptive STT/TTS selection.
enum SpeechRoutingPreference {
  autoBalanced('auto', 'Auto (Best Language & Quality)'),
  preferLocal('local', 'Prefer Local / Offline'),
  preferCloud('cloud', 'Prefer Cloud Quality');

  const SpeechRoutingPreference(this.wireName, this.label);

  final String wireName;
  final String label;

  static SpeechRoutingPreference fromWire(String? v) =>
      SpeechRoutingPreference.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => SpeechRoutingPreference.autoBalanced,
      );
}

/// Persisted workspace-level adaptive speech routing & debug preferences.
class WorkspaceSpeechRoutingConfig {
  const WorkspaceSpeechRoutingConfig({
    this.routingPreference = SpeechRoutingPreference.autoBalanced,
    this.executionTarget = SpeechExecutionTarget.workspaceHost,
    this.executionTargetExplicit = false,
    this.showPlaybackDebugTag = true,
    this.enablePostTranscriptionAiCorrection = true,
    this.manualTtsOverride = false,
    this.manualSttOverride = false,
  });

  final SpeechRoutingPreference routingPreference;

  /// Chooses whether local speech engines execute on the Remote Host server or
  /// directly on This Device. When [executionTargetExplicit] is false, Remote
  /// workspaces default to [SpeechExecutionTarget.workspaceHost] and Local
  /// workspaces default to [SpeechExecutionTarget.localDevice].
  final SpeechExecutionTarget executionTarget;
  final bool executionTargetExplicit;
  final bool showPlaybackDebugTag;
  final bool enablePostTranscriptionAiCorrection;

  /// Effective execution target taking workspace deployment into account.
  SpeechExecutionTarget effectiveExecutionTarget({
    required bool isRemoteWorkspace,
  }) => executionTargetExplicit
      ? executionTarget
      : (isRemoteWorkspace
            ? SpeechExecutionTarget.workspaceHost
            : SpeechExecutionTarget.localDevice);

  /// When false (default), TTS selects adaptively across all enabled providers.
  /// When true, pins to `WorkspaceSpeechSettings.defaultTtsConnectionId`.
  final bool manualTtsOverride;

  /// When false (default), STT selects adaptively across all enabled providers.
  /// When true, pins to `WorkspaceSpeechSettings.defaultSttConnectionId`.
  final bool manualSttOverride;

  WorkspaceSpeechRoutingConfig copyWith({
    SpeechRoutingPreference? routingPreference,
    SpeechExecutionTarget? executionTarget,
    bool? executionTargetExplicit,
    bool? showPlaybackDebugTag,
    bool? enablePostTranscriptionAiCorrection,
    bool? manualTtsOverride,
    bool? manualSttOverride,
  }) => WorkspaceSpeechRoutingConfig(
    routingPreference: routingPreference ?? this.routingPreference,
    executionTarget: executionTarget ?? this.executionTarget,
    executionTargetExplicit:
        executionTargetExplicit ??
        (executionTarget != null ? true : this.executionTargetExplicit),
    showPlaybackDebugTag: showPlaybackDebugTag ?? this.showPlaybackDebugTag,
    enablePostTranscriptionAiCorrection:
        enablePostTranscriptionAiCorrection ??
        this.enablePostTranscriptionAiCorrection,
    manualTtsOverride: manualTtsOverride ?? this.manualTtsOverride,
    manualSttOverride: manualSttOverride ?? this.manualSttOverride,
  );

  Map<String, dynamic> toJson() => {
    'routingPreference': routingPreference.wireName,
    'executionTarget': executionTarget.wireName,
    'executionTargetExplicit': executionTargetExplicit,
    'showPlaybackDebugTag': showPlaybackDebugTag,
    'enablePostTranscriptionAiCorrection': enablePostTranscriptionAiCorrection,
    'manualTtsOverride': manualTtsOverride,
    'manualSttOverride': manualSttOverride,
  };

  factory WorkspaceSpeechRoutingConfig.fromJson(Map<String, dynamic> j) {
    final target = SpeechExecutionTarget.fromWire(
      j['executionTarget']?.toString(),
    );
    final explicit = j.containsKey('executionTargetExplicit')
        ? j['executionTargetExplicit'] == true
        : target == SpeechExecutionTarget.localDevice;
    return WorkspaceSpeechRoutingConfig(
      routingPreference: SpeechRoutingPreference.fromWire(
        j['routingPreference']?.toString(),
      ),
      executionTarget: target,
      executionTargetExplicit: explicit,
      showPlaybackDebugTag: j['showPlaybackDebugTag'] != false,
      enablePostTranscriptionAiCorrection:
          j['enablePostTranscriptionAiCorrection'] != false,
      manualTtsOverride: j['manualTtsOverride'] == true,
      manualSttOverride: j['manualSttOverride'] == true,
    );
  }

  static WorkspaceSpeechRoutingConfig tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const WorkspaceSpeechRoutingConfig();
    }
    try {
      final d = jsonDecode(raw);
      if (d is Map) {
        return WorkspaceSpeechRoutingConfig.fromJson(
          Map<String, dynamic>.from(d),
        );
      }
    } catch (_) {}
    return const WorkspaceSpeechRoutingConfig();
  }
}

/// Verified descriptor for one of the 3 recommended local neural speech models.
class RecommendedLocalSpeechModel {
  const RecommendedLocalSpeechModel({
    required this.id,
    required this.name,
    required this.brandId,
    required this.providerKind,
    required this.runtimeComponentWire,
    required this.supportsStt,
    required this.supportsTts,
    required this.capabilitySummary,
    required this.languageCoverage,
    required this.verifiedLanguages,
    this.verifiedDialects = const {},
    required this.hardwareRequirements,
    required this.license,
    required this.defaultModelId,
    required this.defaultEndpoint,
    required this.qualityTier,
  });

  final String id;
  final String name;
  final String brandId;
  final SpeechProviderKind providerKind;
  final String runtimeComponentWire;
  final bool supportsStt;
  final bool supportsTts;
  final String capabilitySummary;
  final String languageCoverage;
  final Set<String> verifiedLanguages;
  final Set<String> verifiedDialects;
  final String hardwareRequirements;
  final String license;
  final String defaultModelId;
  final String defaultEndpoint;
  final int qualityTier;
}

/// Verified descriptor for one of the 4 default cloud speech providers.
class DefaultCloudSpeechProviderSpec {
  const DefaultCloudSpeechProviderSpec({
    required this.id,
    required this.name,
    required this.brandId,
    required this.providerKind,
    required this.supportsStt,
    required this.supportsTts,
    required this.sttCapabilityNote,
    required this.ttsCapabilityNote,
    required this.languageCoverage,
    required this.verifiedLanguages,
    this.verifiedDialects = const {},
    required this.defaultEndpoint,
    required this.defaultModelId,
    required this.qualityTier,
  });

  final String id;
  final String name;
  final String brandId;
  final SpeechProviderKind providerKind;
  final bool supportsStt;
  final bool supportsTts;
  final String sttCapabilityNote;
  final String ttsCapabilityNote;
  final String languageCoverage;
  final Set<String> verifiedLanguages;
  final Set<String> verifiedDialects;
  final String defaultEndpoint;
  final String defaultModelId;
  final int qualityTier;
}

class SpeechCatalog {
  const SpeechCatalog._();

  /// Exactly 3 recommended local neural speech models.
  /// Languages are never hardcoded in UI text — displayed only when reported
  /// dynamically by the provider/runtime itself.
  static const List<RecommendedLocalSpeechModel> recommendedLocalModels = [
    RecommendedLocalSpeechModel(
      id: 'whisper_large_v3',
      name: 'Whisper Large V3',
      brandId: 'openai',
      providerKind: SpeechProviderKind.fasterWhisper,
      runtimeComponentWire: 'speech_stt',
      supportsStt: true,
      supportsTts: false,
      capabilitySummary: 'STT',
      languageCoverage: '',
      verifiedLanguages: {
        'en', 'fr', 'ar', 'es', 'de', 'it', 'pt', 'zh', 'ja', 'ko', 'ru',
        'tr', 'nl', 'pl', 'hi', 'ur', 'sv', 'uk', 'vi', 'th', 'id',
      },
      verifiedDialects: {},
      hardwareRequirements: '6 GB VRAM or 10 GB RAM · ~3.1 GB',
      license: 'MIT',
      defaultModelId: 'large-v3',
      defaultEndpoint: 'http://127.0.0.1:18430/v1',
      qualityTier: 92,
    ),
    RecommendedLocalSpeechModel(
      id: 'voxcpm2',
      name: 'VoxCPM2',
      brandId: 'voxcpm',
      providerKind: SpeechProviderKind.voxcpm2,
      runtimeComponentWire: 'speech_tts',
      supportsStt: false,
      supportsTts: true,
      capabilitySummary: 'TTS',
      languageCoverage: '',
      verifiedLanguages: {
        'en', 'zh', 'fr', 'es', 'de', 'ja', 'ko', 'ar', 'it', 'pt',
      },
      hardwareRequirements: '8 GB VRAM or 16 GB RAM · ~4.2 GB',
      license: 'Apache 2.0',
      defaultModelId: 'openbmb/VoxCPM2',
      defaultEndpoint: 'http://127.0.0.1:18432',
      qualityTier: 90,
    ),
    RecommendedLocalSpeechModel(
      id: 'seamless_m4t_v2',
      name: 'SeamlessM4T v2',
      brandId: 'meta',
      providerKind: SpeechProviderKind.seamlessM4tV2,
      runtimeComponentWire: 'speech_seamless',
      supportsStt: true,
      supportsTts: true,
      capabilitySummary: 'STT + TTS',
      languageCoverage: '',
      verifiedLanguages: {
        'en', 'fr', 'ar', 'es', 'de', 'it', 'pt', 'zh', 'ja', 'ko', 'ru',
        'tr', 'nl', 'pl', 'hi', 'sv', 'uk', 'vi', 'id',
      },
      verifiedDialects: {'ar-ma', 'ary'},
      hardwareRequirements: '10 GB VRAM or 16 GB RAM · ~9.2 GB',
      license: 'CC-BY-NC-4.0',
      defaultModelId: 'facebook/seamless-m4t-v2-large',
      defaultEndpoint: 'http://127.0.0.1:18433',
      qualityTier: 88,
    ),
  ];

  /// Exactly 4 default cloud speech providers.
  /// Language/voice lists are populated dynamically when discovered from the provider.
  static const List<DefaultCloudSpeechProviderSpec> defaultCloudProviders = [
    DefaultCloudSpeechProviderSpec(
      id: 'cloud_google',
      name: 'Google Cloud Speech',
      brandId: 'google_cloud',
      providerKind: SpeechProviderKind.googleCloud,
      supportsStt: true,
      supportsTts: true,
      sttCapabilityNote: '',
      ttsCapabilityNote: '',
      languageCoverage: '',
      verifiedLanguages: {
        'en', 'fr', 'ar', 'es', 'de', 'it', 'pt', 'zh', 'ja', 'ko', 'ru',
        'tr', 'nl', 'pl', 'hi', 'ur', 'sv', 'uk', 'vi', 'th', 'id',
      },
      verifiedDialects: {'ar-ma', 'ary', 'ar-eg', 'ar-sa'},
      defaultEndpoint: 'https://texttospeech.googleapis.com/v1',
      defaultModelId: 'chirp_2',
      qualityTier: 93,
    ),
    DefaultCloudSpeechProviderSpec(
      id: 'cloud_openai',
      name: 'OpenAI Audio',
      brandId: 'openai',
      providerKind: SpeechProviderKind.openai,
      supportsStt: true,
      supportsTts: true,
      sttCapabilityNote: '',
      ttsCapabilityNote: '',
      languageCoverage: '',
      verifiedLanguages: {
        'en', 'fr', 'ar', 'es', 'de', 'it', 'pt', 'zh', 'ja', 'ko', 'ru',
        'tr', 'nl', 'pl', 'hi', 'sv', 'uk',
      },
      verifiedDialects: {'ar-ma', 'ary', 'ar-eg'},
      defaultEndpoint: 'https://api.openai.com/v1',
      defaultModelId: 'gpt-4o-mini-tts',
      qualityTier: 95,
    ),
    DefaultCloudSpeechProviderSpec(
      id: 'cloud_azure',
      name: 'Microsoft Azure Speech',
      brandId: 'azure',
      providerKind: SpeechProviderKind.azureSpeech,
      supportsStt: true,
      supportsTts: true,
      sttCapabilityNote: '',
      ttsCapabilityNote: '',
      languageCoverage: '',
      verifiedLanguages: {
        'en', 'fr', 'ar', 'es', 'de', 'it', 'pt', 'zh', 'ja', 'ko', 'ru',
        'tr', 'nl', 'pl', 'hi', 'ur', 'sv', 'uk', 'vi', 'th', 'id',
      },
      verifiedDialects: {'ar-ma', 'ary', 'ar-eg', 'ar-sa'},
      defaultEndpoint: 'https://eastus.tts.speech.microsoft.com',
      defaultModelId: 'neural',
      qualityTier: 94,
    ),
    DefaultCloudSpeechProviderSpec(
      id: 'cloud_elevenlabs',
      name: 'ElevenLabs',
      brandId: 'elevenlabs',
      providerKind: SpeechProviderKind.elevenLabs,
      supportsStt: false,
      supportsTts: true,
      sttCapabilityNote: '',
      ttsCapabilityNote: '',
      languageCoverage: '',
      verifiedLanguages: {
        'en', 'fr', 'ar', 'es', 'de', 'it', 'pt', 'zh', 'ja', 'ko', 'ru',
        'tr', 'nl', 'pl', 'hi', 'sv',
      },
      defaultEndpoint: 'https://api.elevenlabs.io/v1',
      defaultModelId: 'eleven_multilingual_v2',
      qualityTier: 97,
    ),
  ];

  static RecommendedLocalSpeechModel? findLocalByKind(SpeechProviderKind kind) {
    for (final m in recommendedLocalModels) {
      if (m.providerKind == kind) return m;
    }
    return null;
  }

  static DefaultCloudSpeechProviderSpec? findCloudByKind(
    SpeechProviderKind kind,
  ) {
    for (final c in defaultCloudProviders) {
      if (c.providerKind == kind) return c;
    }
    return null;
  }

  static String brandIdForKind(SpeechProviderKind kind) => switch (kind) {
    SpeechProviderKind.fasterWhisper ||
    SpeechProviderKind.whisper ||
    SpeechProviderKind.whisperCpp ||
    SpeechProviderKind.openai => 'openai',
    SpeechProviderKind.voxcpm2 => 'voxcpm',
    SpeechProviderKind.seamlessM4tV2 => 'meta',
    SpeechProviderKind.googleCloud => 'google_cloud',
    SpeechProviderKind.azureSpeech => 'azure',
    SpeechProviderKind.elevenLabs => 'elevenlabs',
    SpeechProviderKind.customLocal => 'custom_local',
    SpeechProviderKind.customHttp => 'custom_cloud',
    SpeechProviderKind.osNative => 'os_native',
    _ => kind.isLocal ? 'custom_local' : 'custom_cloud',
  };
}

/// Optional unobtrusive debug metadata displayed during/after TTS playback.
class ActiveTtsPlaybackMeta {
  const ActiveTtsPlaybackMeta({
    required this.messageId,
    required this.providerName,
    required this.providerKind,
    required this.brandId,
    required this.modelName,
    required this.voiceName,
    this.languageCode = 'en',
    this.dialectCode = '',
    this.wasFallback = false,
    this.fallbackReason = '',
  });

  final String messageId;
  final String providerName;
  final SpeechProviderKind providerKind;
  final String brandId;
  final String modelName;
  final String voiceName;
  final String languageCode;
  final String dialectCode;
  final bool wasFallback;
  final String fallbackReason;

  String get compactLabel {
    final parts = <String>[
      providerName,
      if (modelName.trim().isNotEmpty &&
          modelName.trim().toLowerCase() != providerName.trim().toLowerCase())
        modelName.trim(),
      if (voiceName.trim().isNotEmpty && voiceName.trim() != 'auto')
        voiceName.trim(),
    ];
    return parts.join(' · ');
  }
}

/// Optional STT transcription debug metadata showing the actual STT provider,
/// model, detected language, and compute device used to transcribe speech.
class ActiveSttTranscriptionMeta {
  const ActiveSttTranscriptionMeta({
    required this.providerName,
    required this.providerKind,
    required this.brandId,
    required this.modelName,
    this.languageCode = '',
    this.dialectCode = '',
    this.device = '',
    this.wasFallback = false,
    this.wasAiCorrected = false,
  });

  final String providerName;
  final SpeechProviderKind providerKind;
  final String brandId;
  final String modelName;
  final String languageCode;
  final String dialectCode;
  final String device;
  final bool wasFallback;
  final bool wasAiCorrected;

  String get compactLabel {
    final parts = <String>[
      providerName,
      if (modelName.trim().isNotEmpty &&
          modelName.trim().toLowerCase() != providerName.trim().toLowerCase())
        modelName.trim(),
      if (dialectCode.trim().isNotEmpty)
        dialectCode.trim().toUpperCase()
      else if (languageCode.trim().isNotEmpty)
        languageCode.trim().toUpperCase(),
      if (device.trim().isNotEmpty) device.trim().toLowerCase(),
      if (wasAiCorrected) 'AI',
    ];
    return parts.join(' · ');
  }
}

class SpeechRouteCandidate {
  const SpeechRouteCandidate({
    required this.connection,
    required this.score,
    required this.reason,
    required this.modelName,
    this.suggestedVoice = '',
  });

  final SpeechProviderConnection connection;
  final double score;
  final String reason;
  final String modelName;
  final String suggestedVoice;
}

/// Adaptive multilingual & dialect STT/TTS engine router.
///
/// Ranks all enabled & available local neural models + cloud providers +
/// custom specialized models (such as Moroccan Darija fine-tunes) and yields
/// a prioritized fallback chain.
class AdaptiveSpeechRouter {
  const AdaptiveSpeechRouter._();

  static Set<String> _declaredDialects(SpeechProviderConnection c) {
    final out = <String>{};
    final raw = c.extraConfig['specializedDialects'] ?? c.extraConfig['dialects'];
    if (raw is List) {
      for (final item in raw) {
        final s = item.toString().trim().toLowerCase();
        if (s.isNotEmpty) out.add(s);
      }
    } else if (raw is String && raw.trim().isNotEmpty) {
      for (final part in raw.split(RegExp(r'[,;\s]+'))) {
        final s = part.trim().toLowerCase();
        if (s.isNotEmpty) out.add(s);
      }
    }
    // Also detect Darija specialization from connection/model naming if set by user.
    final hay = '${c.name} ${c.extraConfig['modelId'] ?? ''} ${c.extraConfig['sttModel'] ?? ''}'
        .toLowerCase();
    if (hay.contains('darija') || hay.contains('ar-ma') || hay.contains('moroccan')) {
      out.addAll({'ar-ma', 'ary'});
    }
    return out;
  }

  static Set<String> _declaredLanguages(SpeechProviderConnection c) {
    final out = <String>{};
    final raw = c.extraConfig['languages'];
    if (raw is List) {
      for (final item in raw) {
        final s = item.toString().trim().toLowerCase();
        if (s.isNotEmpty) out.add(s);
      }
    } else if (raw is String && raw.trim().isNotEmpty) {
      for (final part in raw.split(RegExp(r'[,;\s]+'))) {
        final s = part.trim().toLowerCase();
        if (s.isNotEmpty) out.add(s);
      }
    }
    return out;
  }

  static bool _isEligible(
    SpeechProviderConnection c, {
    required bool forTts,
    Set<String> excludeIds = const {},
  }) {
    if (!c.enabled) return false;
    if (excludeIds.contains(c.id)) return false;
    if (forTts && !c.kind.supportsTts) return false;
    if (!forTts && !c.kind.supportsStt) return false;
    if (c.kind.requiresApiKey && c.apiKey.trim().isEmpty) return false;
    // Allow custom local/cloud with capability override in extraConfig.
    if (c.kind == SpeechProviderKind.customLocal ||
        c.kind == SpeechProviderKind.customHttp) {
      final cap = c.extraConfig['capability']?.toString().toLowerCase() ?? '';
      if (forTts && cap == 'stt') return false;
      if (!forTts && cap == 'tts') return false;
    }
    return true;
  }

  static String defaultModelNameFor(
    SpeechProviderConnection c, {
    required bool forTts,
  }) {
    final explicit = forTts
        ? (c.extraConfig['ttsModel'] ?? c.extraConfig['modelId'])?.toString()
        : (c.extraConfig['sttModel'] ?? c.extraConfig['modelId'])?.toString();
    if (explicit != null && explicit.trim().isNotEmpty) return explicit.trim();
    final local = SpeechCatalog.findLocalByKind(c.kind);
    if (local != null) return local.defaultModelId;
    final cloud = SpeechCatalog.findCloudByKind(c.kind);
    if (cloud != null) {
      if (c.kind == SpeechProviderKind.openai) {
        return forTts ? 'gpt-4o-mini-tts' : 'gpt-4o-transcribe';
      }
      return cloud.defaultModelId;
    }
    return c.kind.label;
  }

  static String suggestedVoiceFor(
    SpeechProviderConnection c,
    DetectedSpeechLocale locale,
  ) {
    final customVoice = c.extraConfig['defaultVoiceId']?.toString().trim() ?? '';
    if (customVoice.isNotEmpty) return customVoice;
    if (c.kind == SpeechProviderKind.azureSpeech) {
      if (locale.isMoroccanDarija) return 'ar-MA-MounaNeural';
      return switch (locale.languageCode) {
        'ar' => 'ar-SA-ZariyahNeural',
        'fr' => 'fr-FR-DeniseNeural',
        'es' => 'es-ES-ElviraNeural',
        'de' => 'de-DE-KatjaNeural',
        'it' => 'it-IT-ElsaNeural',
        'pt' => 'pt-BR-FranciscaNeural',
        'zh' => 'zh-CN-XiaoxiaoNeural',
        'ja' => 'ja-JP-NanamiNeural',
        _ => 'en-US-JennyNeural',
      };
    }
    if (c.kind == SpeechProviderKind.openai) return 'coral';
    if (c.kind == SpeechProviderKind.voxcpm2) return 'default';
    if (c.kind == SpeechProviderKind.seamlessM4tV2) {
      return locale.isMoroccanDarija ? 'ary' : locale.languageCode;
    }
    return '';
  }

  static List<SpeechRouteCandidate> rankCandidates({
    required List<SpeechProviderConnection> connections,
    required DetectedSpeechLocale detectedLocale,
    required bool forTts,
    String? manualOverrideConnectionId,
    SpeechRoutingPreference preference = SpeechRoutingPreference.autoBalanced,
    Set<String> excludeIds = const {},
  }) {
    final lang = detectedLocale.languageCode.toLowerCase();
    final dialect = detectedLocale.dialectCode.toLowerCase();
    final ranked = <SpeechRouteCandidate>[];

    for (final c in connections) {
      if (!_isEligible(c, forTts: forTts, excludeIds: excludeIds)) continue;
      // Never auto-route to legacy OS Native unless explicitly overridden or
      // literally nothing else is eligible.
      if (c.kind == SpeechProviderKind.osNative) {
        final isExplicit =
            manualOverrideConnectionId != null &&
            manualOverrideConnectionId.isNotEmpty &&
            c.id == manualOverrideConnectionId;
        ranked.add(
          SpeechRouteCandidate(
            connection: c,
            score: isExplicit ? 1000.0 : -500.0,
            reason: isExplicit ? 'manual override' : 'Legacy OS fallback',
            modelName: 'os-native',
          ),
        );
        continue;
      }

      var score = 0.0;
      final reasons = <String>[];

      // 1. Explicit manual override
      if (manualOverrideConnectionId != null &&
          manualOverrideConnectionId.isNotEmpty &&
          c.id == manualOverrideConnectionId) {
        score += 1000.0;
        reasons.add('manual override');
      }

      // 2. Specialized dialect model boost (e.g. Moroccan Darija custom model
      //    gets priority for Darija without blocking other languages!)
      final customDialects = _declaredDialects(c);
      final localSpec = SpeechCatalog.findLocalByKind(c.kind);
      final cloudSpec = SpeechCatalog.findCloudByKind(c.kind);
      final nativeDialects = <String>{
        ...?localSpec?.verifiedDialects,
        ...?cloudSpec?.verifiedDialects,
      };
      final supportedLangs = <String>{
        ..._declaredLanguages(c),
        ...?localSpec?.verifiedLanguages,
        ...?cloudSpec?.verifiedLanguages,
      };

      if (dialect.isNotEmpty) {
        if (customDialects.contains(dialect) ||
            (detectedLocale.isMoroccanDarija &&
                (customDialects.contains('ar-ma') ||
                    customDialects.contains('ary')))) {
          score += 220.0;
          reasons.add('specialized for ${detectedLocale.label}');
        } else if (nativeDialects.contains(dialect) ||
            (detectedLocale.isMoroccanDarija &&
                (nativeDialects.contains('ar-ma') ||
                    nativeDialects.contains('ary')))) {
          score += 140.0;
          reasons.add('verified ${detectedLocale.label}');
        }
      }

      // If a custom model is dialect-specialized ONLY for Darija, don't let it
      // win over general multilingual engines when speaking French/English!
      if (customDialects.isNotEmpty &&
          dialect.isEmpty &&
          supportedLangs.isEmpty) {
        score -= 40.0;
      }

      // 3. Verified language support
      if (supportedLangs.isEmpty || supportedLangs.contains(lang)) {
        score += supportedLangs.contains(lang) ? 80.0 : 35.0;
        if (supportedLangs.contains(lang)) reasons.add('supports $lang');
      } else {
        score -= 60.0;
      }

      // 4. Availability & verified connectivity
      if (c.isConnected) {
        score += 65.0;
        reasons.add('connected');
      } else if (c.lastError != null && c.lastError!.trim().isNotEmpty) {
        score -= 30.0;
      } else {
        score += 15.0;
      }

      // 5. Base quality tier
      final tier = localSpec?.qualityTier ?? cloudSpec?.qualityTier ?? 75;
      score += tier * 0.5;

      // 6. User routing preference (local vs cloud vs balanced)
      switch (preference) {
        case SpeechRoutingPreference.preferLocal:
          if (c.kind.isLocal) {
            score += 55.0;
            reasons.add('local preferred');
          }
        case SpeechRoutingPreference.preferCloud:
          if (!c.kind.isLocal) {
            score += 55.0;
            reasons.add('cloud preferred');
          }
        case SpeechRoutingPreference.autoBalanced:
          // Slight natural preference for ready local neural engines when
          // connected, and top cloud neural quality when configured.
          if (c.kind.isLocal && c.isConnected) score += 12.0;
      }

      ranked.add(
        SpeechRouteCandidate(
          connection: c,
          score: score,
          reason: reasons.isEmpty ? 'available' : reasons.join(' · '),
          modelName: defaultModelNameFor(c, forTts: forTts),
          suggestedVoice: forTts ? suggestedVoiceFor(c, detectedLocale) : '',
        ),
      );
    }

    ranked.sort((a, b) => b.score.compareTo(a.score));
    // Drop legacy OS Native whenever any real neural/cloud engine is available,
    // unless the caller explicitly pinned that legacy connection ID.
    final nonLegacy = ranked
        .where(
          (r) =>
              r.connection.kind != SpeechProviderKind.osNative ||
              r.connection.id == manualOverrideConnectionId,
        )
        .toList(growable: false);
    return nonLegacy.isNotEmpty ? nonLegacy : ranked;
  }
}
