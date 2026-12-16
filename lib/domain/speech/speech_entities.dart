import 'dart:convert';
import 'dart:typed_data';

import 'speech_types.dart';

/// Workspace-scoped STT/TTS provider connection.
class SpeechProviderConnection {
  const SpeechProviderConnection({
    required this.id,
    required this.workspaceId,
    required this.kind,
    required this.name,
    required this.endpointUrl,
    this.apiKey = '',
    this.extraConfigJson = '{}',
    this.enabled = true,
    this.isConnected = false,
    this.lastVerifiedAt,
    this.lastError,
  });

  final String id;
  final String workspaceId;
  final SpeechProviderKind kind;
  final String name;
  final String endpointUrl;
  final String apiKey;
  final String extraConfigJson;
  final bool enabled;
  final bool isConnected;
  final DateTime? lastVerifiedAt;
  final String? lastError;

  Map<String, dynamic> get extraConfig {
    if (extraConfigJson.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(extraConfigJson);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return const {};
  }

  SpeechProviderConnection copyWith({
    String? name,
    String? endpointUrl,
    String? apiKey,
    String? extraConfigJson,
    bool? enabled,
    bool? isConnected,
    DateTime? Function()? lastVerifiedAt,
    String? Function()? lastError,
  }) => SpeechProviderConnection(
    id: id,
    workspaceId: workspaceId,
    kind: kind,
    name: name ?? this.name,
    endpointUrl: endpointUrl ?? this.endpointUrl,
    apiKey: apiKey ?? this.apiKey,
    extraConfigJson: extraConfigJson ?? this.extraConfigJson,
    enabled: enabled ?? this.enabled,
    isConnected: isConnected ?? this.isConnected,
    lastVerifiedAt: lastVerifiedAt != null
        ? lastVerifiedAt()
        : this.lastVerifiedAt,
    lastError: lastError != null ? lastError() : this.lastError,
  );
}

/// Workspace-scoped default speech & voice configuration.
/// Agents inherit these workspace defaults (extensible for future per-agent overrides).
class WorkspaceSpeechSettings {
  const WorkspaceSpeechSettings({
    required this.workspaceId,
    this.defaultTtsConnectionId,
    this.defaultSttConnectionId,
    this.ttsVoiceId = '',
    this.ttsLanguage = 'en-US',
    this.ttsSpeed = 1.0,
    this.ttsPitch = 1.0,
    this.ttsVolume = 1.0,
    this.sttLanguage = 'en',
    this.sttAutoDetect = true,
    this.sttMicrophoneId = '',
    this.autoSpeakResponses = false,
    this.continuousVoiceMode = false,
  });

  final String workspaceId;
  final String? defaultTtsConnectionId;
  final String? defaultSttConnectionId;
  final String ttsVoiceId;
  final String ttsLanguage;
  final double ttsSpeed;
  final double ttsPitch;
  final double ttsVolume;
  final String sttLanguage;
  final bool sttAutoDetect;
  final String sttMicrophoneId;
  final bool autoSpeakResponses;
  final bool continuousVoiceMode;

  WorkspaceSpeechSettings copyWith({
    String? Function()? defaultTtsConnectionId,
    String? Function()? defaultSttConnectionId,
    String? ttsVoiceId,
    String? ttsLanguage,
    double? ttsSpeed,
    double? ttsPitch,
    double? ttsVolume,
    String? sttLanguage,
    bool? sttAutoDetect,
    String? sttMicrophoneId,
    bool? autoSpeakResponses,
    bool? continuousVoiceMode,
  }) => WorkspaceSpeechSettings(
    workspaceId: workspaceId,
    defaultTtsConnectionId: defaultTtsConnectionId != null
        ? defaultTtsConnectionId()
        : this.defaultTtsConnectionId,
    defaultSttConnectionId: defaultSttConnectionId != null
        ? defaultSttConnectionId()
        : this.defaultSttConnectionId,
    ttsVoiceId: ttsVoiceId ?? this.ttsVoiceId,
    ttsLanguage: ttsLanguage ?? this.ttsLanguage,
    ttsSpeed: ttsSpeed ?? this.ttsSpeed,
    ttsPitch: ttsPitch ?? this.ttsPitch,
    ttsVolume: ttsVolume ?? this.ttsVolume,
    sttLanguage: sttLanguage ?? this.sttLanguage,
    sttAutoDetect: sttAutoDetect ?? this.sttAutoDetect,
    sttMicrophoneId: sttMicrophoneId ?? this.sttMicrophoneId,
    autoSpeakResponses: autoSpeakResponses ?? this.autoSpeakResponses,
    continuousVoiceMode: continuousVoiceMode ?? this.continuousVoiceMode,
  );
}

class DiscoveredSpeechVoice {
  const DiscoveredSpeechVoice({
    required this.id,
    required this.name,
    this.language = '',
    this.gender = '',
    this.previewLabel = '',
  });

  final String id;
  final String name;
  final String language;
  final String gender;
  final String previewLabel;
}

/// Real discovered capabilities for a configured speech provider connection.
class SpeechCapabilitiesDiscovery {
  const SpeechCapabilitiesDiscovery({
    this.voices = const [],
    this.languages = const [],
    this.models = const [],
    this.audioFormats = const [],
    this.supportsStreaming = false,
    this.supportsLanguageDetection = false,
    this.supportsMultilingual = false,
    this.supportsSpeed = true,
    this.supportsPitch = false,
    this.supportsVolume = false,
    this.discoveryNote = '',
  });

  final List<DiscoveredSpeechVoice> voices;
  final List<String> languages;
  final List<String> models;
  final List<String> audioFormats;
  final bool supportsStreaming;
  final bool supportsLanguageDetection;
  final bool supportsMultilingual;
  final bool supportsSpeed;
  final bool supportsPitch;
  final bool supportsVolume;
  final String discoveryNote;
}

// ── Unified Internal STT & TTS Contracts ──────────────────────────────────────

class AnticSttRequest {
  const AnticSttRequest({
    required this.audioBytes,
    this.fileName = 'recording.wav',
    this.mimeType = 'audio/wav',
    this.language = '',
    this.autoDetectLanguage = true,
    this.model = '',
  });

  final Uint8List audioBytes;
  final String fileName;
  final String mimeType;
  final String language;
  final bool autoDetectLanguage;
  final String model;
}

class AnticSttSegment {
  const AnticSttSegment({
    required this.text,
    this.startSeconds,
    this.endSeconds,
    this.confidence,
  });

  final String text;
  final double? startSeconds;
  final double? endSeconds;
  final double? confidence;
}

class AnticSttResult {
  const AnticSttResult({
    required this.text,
    this.detectedLanguage,
    this.confidence,
    this.segments = const [],
    this.isFinal = true,
    this.providerMetadata = const {},
  });

  final String text;
  final String? detectedLanguage;
  final double? confidence;
  final List<AnticSttSegment> segments;
  final bool isFinal;
  final Map<String, dynamic> providerMetadata;
}

class AnticTtsRequest {
  const AnticTtsRequest({
    required this.text,
    this.voiceId = '',
    this.language = 'en-US',
    this.model = '',
    this.speed = 1.0,
    this.pitch = 1.0,
    this.volume = 1.0,
    this.audioFormat = 'mp3',
  });

  final String text;
  final String voiceId;
  final String language;
  final String model;
  final double speed;
  final double pitch;
  final double volume;
  final String audioFormat;
}

class AnticTtsResult {
  const AnticTtsResult({
    required this.audioBytes,
    required this.audioFormat,
    this.durationMs,
    this.playedNatively = false,
    this.playbackMetadata = const {},
  });

  final Uint8List audioBytes;
  final String audioFormat;
  final int? durationMs;
  final bool playedNatively;
  final Map<String, dynamic> playbackMetadata;
}
