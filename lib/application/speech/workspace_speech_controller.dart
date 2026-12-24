import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../domain/platform/tts_service.dart';
import '../../domain/speech/speech_entities.dart';
import '../../domain/speech/speech_repository.dart';
import '../../domain/speech/speech_types.dart';
import '../../infrastructure/platform/web_speech_bridge.dart';
import '../../infrastructure/speech/audio_io_services.dart';
import '../../infrastructure/speech/speech_gateway.dart';
import '../providers.dart';
import '../server/workspace_sync_bus.dart';

/// Optional per-agent voice override referencing an already-configured
/// workspace TTS connection (no duplicated credentials).
class AgentVoiceOverride {
  const AgentVoiceOverride({
    this.ttsConnectionId,
    this.voiceId = '',
    this.speed,
  });

  final String? ttsConnectionId;
  final String voiceId;
  final double? speed;

  Map<String, dynamic> toJson() => {
    if (ttsConnectionId != null) 'ttsConnectionId': ttsConnectionId,
    if (voiceId.isNotEmpty) 'voiceId': voiceId,
    if (speed != null) 'speed': speed,
  };

  factory AgentVoiceOverride.fromJson(Map<String, dynamic> json) =>
      AgentVoiceOverride(
        ttsConnectionId: json['ttsConnectionId']?.toString(),
        voiceId: json['voiceId']?.toString() ?? '',
        speed: (json['speed'] as num?)?.toDouble(),
      );
}

class WorkspaceSpeechState {
  const WorkspaceSpeechState({
    required this.workspaceId,
    this.connections = const [],
    required this.settings,
    this.discoveries = const {},
    this.agentOverrides = const {},
    this.microphones = const [],
    this.isLoading = true,
    this.activeSpeakingMessageId,
    this.isSpeaking = false,
    this.isPaused = false,
    this.isRecording = false,
    this.isTranscribing = false,
    this.liveTranscript = '',
    this.audioLevels = const [],
    this.lastTranscription = '',
    this.lastError,
  });

  final String workspaceId;
  final List<SpeechProviderConnection> connections;
  final WorkspaceSpeechSettings settings;
  final Map<String, SpeechCapabilitiesDiscovery> discoveries;
  final Map<String, AgentVoiceOverride> agentOverrides;
  final List<AudioInputDevice> microphones;

  /// True when workspace voice output (TTS) is enabled.
  bool get isVoiceEnabled => settings.ttsVolume > 0.0;
  final bool isLoading;
  final String? activeSpeakingMessageId;
  final bool isSpeaking;
  final bool isPaused;
  final bool isRecording;
  final bool isTranscribing;
  final String liveTranscript;
  final List<double> audioLevels;
  final String lastTranscription;
  final String? lastError;

  SpeechProviderConnection? get defaultTtsConnection {
    final id = settings.defaultTtsConnectionId;
    if (id != null) {
      final match = connections
          .where((c) => c.enabled && c.id == id && c.kind.supportsTts)
          .firstOrNull;
      if (match != null) return match;
    }
    return connections
        .where((c) => c.enabled && c.kind.supportsTts)
        .firstOrNull;
  }

  SpeechProviderConnection? get defaultSttConnection {
    final id = settings.defaultSttConnectionId;
    if (id != null) {
      final match = connections
          .where((c) => c.enabled && c.id == id && c.kind.supportsStt)
          .firstOrNull;
      if (match != null) return match;
    }
    return connections
        .where((c) => c.enabled && c.kind.supportsStt)
        .firstOrNull;
  }

  WorkspaceSpeechState copyWith({
    List<SpeechProviderConnection>? connections,
    WorkspaceSpeechSettings? settings,
    Map<String, SpeechCapabilitiesDiscovery>? discoveries,
    Map<String, AgentVoiceOverride>? agentOverrides,
    List<AudioInputDevice>? microphones,
    bool? isLoading,
    String? Function()? activeSpeakingMessageId,
    bool? isSpeaking,
    bool? isPaused,
    bool? isRecording,
    bool? isTranscribing,
    String? liveTranscript,
    List<double>? audioLevels,
    String? lastTranscription,
    String? Function()? lastError,
  }) => WorkspaceSpeechState(
    workspaceId: workspaceId,
    connections: connections ?? this.connections,
    settings: settings ?? this.settings,
    discoveries: discoveries ?? this.discoveries,
    agentOverrides: agentOverrides ?? this.agentOverrides,
    microphones: microphones ?? this.microphones,
    isLoading: isLoading ?? this.isLoading,
    activeSpeakingMessageId: activeSpeakingMessageId != null
        ? activeSpeakingMessageId()
        : this.activeSpeakingMessageId,
    isSpeaking: isSpeaking ?? this.isSpeaking,
    isPaused: isPaused ?? this.isPaused,
    isRecording: isRecording ?? this.isRecording,
    isTranscribing: isTranscribing ?? this.isTranscribing,
    liveTranscript: liveTranscript ?? this.liveTranscript,
    audioLevels: audioLevels ?? this.audioLevels,
    lastTranscription: lastTranscription ?? this.lastTranscription,
    lastError: lastError != null ? lastError() : this.lastError,
  );
}

/// Workspace-scoped controller managing universal STT & TTS providers,
/// capability discovery, audio playback/queueing, and microphone recording.
class WorkspaceSpeechController extends Notifier<WorkspaceSpeechState> {
  WorkspaceSpeechController(this.workspaceId);

  final String workspaceId;
  String? get currentError => state.lastError;
  static const _uuid = Uuid();
  CancelToken? _ttsCancel;
  CancelToken? _sttCancel;
  StreamSubscription<TtsPlaybackState>? _osTtsSub;
  final LiveWindowsSttSession _liveStt = LiveWindowsSttSession();
  final List<String> _finalChunks = [];
  String _currentPartial = '';

  SpeechRepository get _repo => ref.read(speechRepositoryProvider);
  WorkspaceSpeechGateway get _gateway =>
      ref.read(workspaceSpeechGatewayProvider);
  SpeechAudioPlayer get _player => ref.read(speechAudioPlayerProvider);
  TtsService get _osTts => ref.read(ttsServiceProvider);
  MicrophoneRecorderService get _mic => ref.read(microphoneRecorderProvider);

  @override
  WorkspaceSpeechState build() {
    _osTtsSub?.cancel();
    _osTtsSub = _osTts.stateStream.listen((s) {
      if (!ref.mounted) return;
      if (s.status == TtsPlaybackStatus.idle && state.isSpeaking) {
        state = state.copyWith(
          isSpeaking: false,
          isPaused: false,
          activeSpeakingMessageId: () => null,
        );
      } else if (s.status == TtsPlaybackStatus.error) {
        state = state.copyWith(
          isSpeaking: false,
          isPaused: false,
          activeSpeakingMessageId: () => null,
          lastError: () => s.errorMessage,
        );
      }
    });
    final osTts = _osTts;
    final player = _player;
    final mic = _mic;
    final remoteSyncSub = WorkspaceSyncBus.instance.remoteAppliedStream.listen((
      wsId,
    ) {
      if (wsId == workspaceId && ref.mounted) {
        unawaited(_reloadFromRemoteSync());
      }
    });
    ref.onDispose(() {
      unawaited(remoteSyncSub.cancel());
      _osTtsSub?.cancel();
      _ttsCancel?.cancel('Disposed');
      _sttCancel?.cancel('Disposed');
      _liveStt.stop();
      if (_ownsPlayback) {
        _ownsPlayback = false;
        unawaited(osTts.stop());
        unawaited(player.stop());
      }
      if (_ownsRecording && mic.isRecording) {
        _ownsRecording = false;
        unawaited(mic.stopRecording().catchError((_) => Uint8List(0)));
      }
    });
    Future.microtask(_load);
    return WorkspaceSpeechState(
      workspaceId: workspaceId,
      settings: WorkspaceSpeechSettings(workspaceId: workspaceId),
    );
  }

  /// Non-disruptive live reload when a remote workspace snapshot updates
  /// speech connections or settings (never interrupts active TTS/STT).
  Future<void> _reloadFromRemoteSync() async {
    final conns = await _repo.listConnections(workspaceId);
    final settings = await _repo.getSettings(workspaceId);
    final overrides = await _loadAgentOverrides();
    if (!ref.mounted) return;
    state = state.copyWith(
      connections: conns,
      settings: settings,
      agentOverrides: overrides,
      isLoading: false,
    );
  }

  Future<void> _load() async {
    var conns = await _repo.listConnections(workspaceId);
    var settings = await _repo.getSettings(workspaceId);

    // Seed an offline OS Native Speech connection on first open so local TTS
    // works immediately with zero external accounts.
    if (conns.isEmpty) {
      final nativeConn = SpeechProviderConnection(
        id: 'os-native-$workspaceId',
        workspaceId: workspaceId,
        kind: SpeechProviderKind.osNative,
        name: 'OS Native Speech',
        endpointUrl: SpeechProviderKind.osNative.defaultEndpoint,
        enabled: true,
        isConnected: _osTts.isSupported,
        lastVerifiedAt: _osTts.isSupported ? DateTime.now() : null,
      );
      await _repo.saveConnection(nativeConn);
      if (settings.defaultTtsConnectionId == null ||
          settings.defaultSttConnectionId == null) {
        settings = settings.copyWith(
          defaultTtsConnectionId: settings.defaultTtsConnectionId == null
              ? () => nativeConn.id
              : null,
          defaultSttConnectionId: settings.defaultSttConnectionId == null
              ? () => nativeConn.id
              : null,
        );
        await _repo.saveSettings(settings);
      }
      conns = await _repo.listConnections(workspaceId);
    } else if (settings.defaultSttConnectionId == null) {
      final firstStt = conns
          .where((c) => c.enabled && c.kind.supportsStt)
          .firstOrNull;
      if (firstStt != null) {
        settings = settings.copyWith(
          defaultSttConnectionId: () => firstStt.id,
        );
        await _repo.saveSettings(settings);
      }
    }

    final mics = await _mic.listMicrophones();
    final overrides = await _loadAgentOverrides();
    if (!ref.mounted) return;
    state = state.copyWith(
      connections: conns,
      settings: settings,
      agentOverrides: overrides,
      microphones: mics,
      isLoading: false,
    );
  }

  Future<Map<String, AgentVoiceOverride>> _loadAgentOverrides() async {
    try {
      final raw = await ref
          .read(agentRepositoryProvider)
          .readStudioPref(workspaceId, 'agent_voice_overrides');
      if (raw == null || raw.trim().isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return {
          for (final e in decoded.entries)
            if (e.value is Map<String, dynamic>)
              e.key: AgentVoiceOverride.fromJson(
                e.value as Map<String, dynamic>,
              ),
        };
      }
    } catch (_) {}
    return const {};
  }

  Future<void> setAgentVoiceOverride(
    String agentId,
    AgentVoiceOverride? override,
  ) async {
    final next = Map<String, AgentVoiceOverride>.from(state.agentOverrides);
    if (override == null ||
        (override.ttsConnectionId == null &&
            override.voiceId.isEmpty &&
            override.speed == null)) {
      next.remove(agentId);
    } else {
      next[agentId] = override;
    }
    try {
      await ref
          .read(agentRepositoryProvider)
          .writeStudioPref(
            workspaceId,
            'agent_voice_overrides',
            jsonEncode({for (final e in next.entries) e.key: e.value.toJson()}),
          );
    } catch (_) {}
    if (ref.mounted) {
      state = state.copyWith(agentOverrides: next);
    }
  }

  // ── Provider Connections CRUD & Capability Discovery ──────────────────────

  Future<SpeechProviderConnection> saveConnection({
    String? existingId,
    required SpeechProviderKind kind,
    required String name,
    required String endpointUrl,
    String apiKey = '',
    String extraConfigJson = '{}',
    bool enabled = true,
  }) async {
    if (!kind.maturity.isExecutable) {
      throw Exception(
        '${kind.label} is marked Planned and cannot be configured yet.',
      );
    }
    final conn = SpeechProviderConnection(
      id: existingId ?? _uuid.v4(),
      workspaceId: workspaceId,
      kind: kind,
      name: name.trim().isEmpty ? kind.label : name.trim(),
      endpointUrl: endpointUrl.trim().isEmpty
          ? kind.defaultEndpoint
          : endpointUrl.trim(),
      apiKey: apiKey.trim(),
      extraConfigJson: extraConfigJson.trim().isEmpty
          ? '{}'
          : extraConfigJson.trim(),
      enabled: enabled,
    );
    await _repo.saveConnection(conn);
    await _load();
    return conn;
  }

  Future<void> toggleConnectionEnabled(
    SpeechProviderConnection conn,
    bool enabled,
  ) async {
    await _repo.saveConnection(conn.copyWith(enabled: enabled));
    await _load();
  }

  Future<void> deleteConnection(String connectionId) async {
    await _repo.deleteConnection(connectionId);
    var s = state.settings;
    if (s.defaultTtsConnectionId == connectionId) {
      s = s.copyWith(defaultTtsConnectionId: () => null);
      await _repo.saveSettings(s);
    }
    if (s.defaultSttConnectionId == connectionId) {
      s = s.copyWith(defaultSttConnectionId: () => null);
      await _repo.saveSettings(s);
    }
    await _load();
  }

  Future<SpeechCapabilitiesDiscovery?> testAndDiscoverConnection(
    SpeechProviderConnection conn,
  ) async {
    try {
      final cap = await _gateway.discoverCapabilities(conn);
      await _repo.saveConnection(
        conn.copyWith(
          isConnected: true,
          lastVerifiedAt: () => DateTime.now(),
          lastError: () => null,
        ),
      );
      await _load();
      if (ref.mounted) {
        state = state.copyWith(
          discoveries: {...state.discoveries, conn.id: cap},
          lastError: () => null,
        );
      }
      return cap;
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      await _repo.saveConnection(
        conn.copyWith(
          isConnected: false,
          lastVerifiedAt: () => DateTime.now(),
          lastError: () => msg,
        ),
      );
      await _load();
      if (ref.mounted) {
        state = state.copyWith(lastError: () => msg);
      }
      return null;
    }
  }

  // ── Workspace Speech Settings ─────────────────────────────────────────────

  Future<void> updateSettings(
    WorkspaceSpeechSettings Function(WorkspaceSpeechSettings) fn,
  ) async {
    final next = fn(state.settings);
    await _repo.saveSettings(next);
    if (!ref.mounted) return;
    state = state.copyWith(settings: next);
  }

  // ── TTS Playback & Interruption ───────────────────────────────────────────

  /// Strips internal reasoning tags (`<think>`, `<thought>`, `<reasoning>`)
  /// and interactive JSON card blocks so TTS reads ONLY the final assistant
  /// response, never the thought process or raw JSON payloads.
  static String sanitizeForSpeech(String raw) {
    final s = raw
        .replaceAll(
          RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'<thought>[\s\S]*?</thought>', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'<reasoning>[\s\S]*?</reasoning>', caseSensitive: false),
          '',
        )
        // Also strip unclosed trailing <think> blocks.
        .replaceAll(RegExp(r'<think>[\s\S]*$', caseSensitive: false), '')
        .replaceAll(
          RegExp(r'```antic-(?:action|card|chart)[\s\S]*?```', caseSensitive: false),
          '',
        );
    return s.trim();
  }

  Future<void> setVoiceEnabled(bool enabled) async {
    if (!enabled) {
      await stopSpeaking();
      await updateSettings(
        (s) => s.copyWith(ttsVolume: 0.0, autoSpeakResponses: false),
      );
    } else {
      await updateSettings(
        (s) => s.copyWith(ttsVolume: s.ttsVolume <= 0.0 ? 1.0 : s.ttsVolume),
      );
    }
  }

  bool _ownsPlayback = false;
  bool _ownsRecording = false;

  Future<void> speakMessage({
    required String messageId,
    required String text,
    String? agentId,
    String? overrideConnectionId,
    String? overrideVoiceId,
    double? overrideSpeed,
  }) async {
    await stopSpeaking();
    if (!state.isVoiceEnabled) return;
    final cleanText = sanitizeForSpeech(text);
    if (cleanText.isEmpty) return;
    _ownsPlayback = true;
    final agentOv = agentId == null ? null : state.agentOverrides[agentId];
    final targetConnId = overrideConnectionId ?? agentOv?.ttsConnectionId;
    final conn = targetConnId != null
        ? (state.connections
                  .where((c) => c.id == targetConnId && c.kind.supportsTts)
                  .firstOrNull ??
              state.defaultTtsConnection)
        : state.defaultTtsConnection;
    if (conn == null) {
      _ownsPlayback = false;
      state = state.copyWith(
        lastError: () =>
            'No TTS provider configured for this workspace. Configure one in Workspace → Voice & Speech.',
      );
      return;
    }

    final cancelToken = CancelToken();
    _ttsCancel = cancelToken;
    state = state.copyWith(
      activeSpeakingMessageId: () => messageId,
      isSpeaking: true,
      isPaused: false,
      lastError: () => null,
    );

    try {
      final resolvedVoice = (overrideVoiceId != null && overrideVoiceId.isNotEmpty)
          ? overrideVoiceId
          : (agentOv != null && agentOv.voiceId.isNotEmpty
                ? agentOv.voiceId
                : state.settings.ttsVoiceId);
      final req = AnticTtsRequest(
        text: cleanText,
        voiceId: resolvedVoice,
        language: state.settings.ttsLanguage,
        speed: overrideSpeed ?? agentOv?.speed ?? state.settings.ttsSpeed,
        pitch: state.settings.ttsPitch,
        volume: state.settings.ttsVolume,
      );
      final result = await _gateway.synthesize(
        connection: conn,
        request: req,
        cancelToken: cancelToken,
      );
      if (cancelToken.isCancelled || !ref.mounted) return;
      if (result.playedNatively) {
        // Completion is tracked continuously by _osTtsSub.
        return;
      } else {
        await _player.playBytes(
          bytes: result.audioBytes,
          format: result.audioFormat,
          onComplete: () {
            _ownsPlayback = false;
            if (ref.mounted && state.activeSpeakingMessageId == messageId) {
              state = state.copyWith(
                isSpeaking: false,
                isPaused: false,
                activeSpeakingMessageId: () => null,
              );
            }
          },
        );
      }
    } catch (e) {
      _ownsPlayback = false;
      if (!ref.mounted) return;
      final cancelled = cancelToken.isCancelled;
      state = state.copyWith(
        isSpeaking: false,
        isPaused: false,
        activeSpeakingMessageId: () => null,
        lastError: () =>
            cancelled ? null : e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (_ttsCancel == cancelToken) _ttsCancel = null;
    }
  }

  Future<void> pauseSpeaking() async {
    if (!state.isSpeaking) return;
    final conn = state.defaultTtsConnection;
    if (conn?.kind == SpeechProviderKind.osNative) {
      await _osTts.pause();
      if (ref.mounted) state = state.copyWith(isPaused: true);
    } else {
      await stopSpeaking();
    }
  }

  Future<void> resumeSpeaking() async {
    if (!state.isPaused) return;
    await _osTts.resume();
    if (ref.mounted) state = state.copyWith(isPaused: false);
  }

  Future<void> stopSpeaking() async {
    _ownsPlayback = false;
    _ttsCancel?.cancel('Stopped by user');
    _ttsCancel = null;
    await _osTts.stop();
    await _player.stop();
    if (ref.mounted) {
      state = state.copyWith(
        isSpeaking: false,
        isPaused: false,
        activeSpeakingMessageId: () => null,
      );
    }
  }

  // ── STT Live Streaming & Push-to-Talk Recording ───────────────────────────

  String _composeLiveText() {
    final parts = [
      ..._finalChunks,
      if (_currentPartial.trim().isNotEmpty) _currentPartial.trim(),
    ];
    return parts.join(' ').trim();
  }

  void _pushAudioLevel(double level) {
    if (!ref.mounted || !state.isRecording) return;
    final next = [...state.audioLevels, level];
    if (next.length > 48) {
      next.removeRange(0, next.length - 48);
    }
    state = state.copyWith(audioLevels: next);
  }

  Future<void> startRecording() async {
    // Interrupt assistant speech immediately when the user starts talking.
    await stopSpeaking();
    final sttConn = state.defaultSttConnection;
    if (sttConn == null) {
      state = state.copyWith(
        lastError: () =>
            'No STT provider configured for this workspace. Add OS Native Speech, whisper.cpp, faster-whisper, OpenAI, or Deepgram in Workspace → Voice & Speech.',
      );
      return;
    }

    _finalChunks.clear();
    _currentPartial = '';
    state = state.copyWith(
      isRecording: true,
      liveTranscript: '',
      audioLevels: const [],
      lastError: () => null,
    );

    try {
      if (sttConn.kind == SpeechProviderKind.osNative &&
          ((!kIsWeb && Platform.isWindows) ||
              (kIsWeb && WebSpeechBridge.isSttSupported))) {
        // Real-time streaming transcription + live mic amplitude!
        await _liveStt.start(
          languageHint: state.settings.sttAutoDetect
              ? ''
              : state.settings.sttLanguage,
          onLevel: _pushAudioLevel,
          onPartial: (p) {
            _currentPartial = p;
            if (ref.mounted) {
              state = state.copyWith(liveTranscript: _composeLiveText());
            }
          },
          onFinal: (f) {
            if (f.trim().isNotEmpty) _finalChunks.add(f.trim());
            _currentPartial = '';
            if (ref.mounted) {
              state = state.copyWith(liveTranscript: _composeLiveText());
            }
          },
          onError: (err) {
            if (ref.mounted) {
              state = state.copyWith(
                isRecording: false,
                lastError: () => err,
              );
            }
          },
        );
      } else {
        _ownsRecording = true;
        await _mic.startRecording();
      }
    } catch (e) {
      _ownsRecording = false;
      if (ref.mounted) {
        state = state.copyWith(
          isRecording: false,
          lastError: () => e.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> cancelRecording() async {
    _ownsRecording = false;
    _finalChunks.clear();
    _currentPartial = '';
    if (_liveStt.isActive) {
      await _liveStt.stop();
    }
    if (_mic.isRecording) {
      await _mic.stopRecording();
    }
    if (ref.mounted) {
      state = state.copyWith(
        isRecording: false,
        isTranscribing: false,
        liveTranscript: '',
        audioLevels: const [],
      );
    }
  }

  Future<String?> stopAndTranscribe() async {
    if (!state.isRecording) return null;
    final sttConn = state.defaultSttConnection;

    // If real-time Windows OS STT was streaming, finalize immediately!
    if (_liveStt.isActive) {
      await _liveStt.stop();
      final text = _composeLiveText();
      _finalChunks.clear();
      _currentPartial = '';
      if (!ref.mounted) return text;
      state = state.copyWith(
        isRecording: false,
        isTranscribing: false,
        liveTranscript: '',
        audioLevels: const [],
        lastTranscription: text,
        lastError: () => null,
      );
      return text;
    }

    state = state.copyWith(isRecording: false, isTranscribing: true);
    try {
      _ownsRecording = false;
      final bytes = await _mic.stopRecording();
      if (sttConn == null || bytes.isEmpty) {
        if (ref.mounted) {
          state = state.copyWith(
            isTranscribing: false,
            audioLevels: const [],
            lastError: () =>
                bytes.isEmpty ? 'No audio captured from microphone.' : null,
          );
        }
        return null;
      }
      final cancel = CancelToken();
      _sttCancel = cancel;
      final res = await _gateway.transcribe(
        connection: sttConn,
        cancelToken: cancel,
        request: AnticSttRequest(
          audioBytes: bytes,
          language: state.settings.sttLanguage,
          autoDetectLanguage: state.settings.sttAutoDetect,
        ),
      );
      if (!ref.mounted) return res.text;
      state = state.copyWith(
        isTranscribing: false,
        liveTranscript: '',
        audioLevels: const [],
        lastTranscription: res.text,
        lastError: () => null,
      );
      return res.text;
    } catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(
        isTranscribing: false,
        audioLevels: const [],
        lastError: () => e.toString().replaceFirst('Exception: ', ''),
      );
      return null;
    } finally {
      _sttCancel = null;
    }
  }

  void cancelTranscription() {
    _sttCancel?.cancel('Cancelled');
    _sttCancel = null;
    if (ref.mounted) state = state.copyWith(isTranscribing: false);
  }
}

final workspaceSpeechControllerProvider =
    NotifierProvider.family<
      WorkspaceSpeechController,
      WorkspaceSpeechState,
      String
    >(WorkspaceSpeechController.new);
