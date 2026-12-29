import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../domain/model/model_entities.dart';
import '../../domain/model/model_types.dart';
import '../../domain/platform/tts_service.dart';
import '../../domain/runtime/host_runtime_suite.dart';
import '../../domain/speech/language_detector.dart';
import '../../domain/speech/speech_entities.dart';
import '../../domain/speech/speech_repository.dart';
import '../../domain/speech/speech_routing.dart';
import '../../domain/speech/speech_types.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/workspace.dart';
import '../../infrastructure/platform/web_speech_bridge.dart';
import '../../infrastructure/speech/audio_io_services.dart';
import '../../infrastructure/speech/speech_gateway.dart';
import '../app_prefs_provider.dart';
import '../providers.dart';
import '../server/remote_proxy_resolver.dart';
import '../server/workspace_sync_bus.dart';
import 'post_transcription_corrector.dart';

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

/// Phase of ChatGPT-style hands-free autonomous Voice Conversation mode.
enum VoiceSessionPhase {
  off,
  listening,
  thinking,
  speaking,
  muted,
}

class WorkspaceSpeechState {
  const WorkspaceSpeechState({
    required this.workspaceId,
    this.connections = const [],
    required this.settings,
    this.routingConfig = const WorkspaceSpeechRoutingConfig(),
    this.discoveries = const {},
    this.agentOverrides = const {},
    this.microphones = const [],
    this.isLoading = true,
    this.activeSpeakingMessageId,
    this.activePlaybackMeta,
    this.activeSttMeta,
    this.isSynthesizing = false,
    this.isSpeaking = false,
    this.isPaused = false,
    this.isRecording = false,
    this.isTranscribing = false,
    this.liveTranscript = '',
    this.confirmedTranscript = '',
    this.interimTranscript = '',
    this.detectedSttLanguage = '',
    this.audioLevels = const [],
    this.lastTranscription = '',
    this.lastOriginalTranscription = '',
    this.lastSttDebugNote = '',
    this.lastError,
    this.voiceSessionPhase = VoiceSessionPhase.off,
    this.voiceSessionMuted = false,
    this.voiceSessionTargetKey,
  });

  final String workspaceId;
  final List<SpeechProviderConnection> connections;
  final WorkspaceSpeechSettings settings;
  final WorkspaceSpeechRoutingConfig routingConfig;
  final Map<String, SpeechCapabilitiesDiscovery> discoveries;
  final Map<String, AgentVoiceOverride> agentOverrides;
  final List<AudioInputDevice> microphones;

  /// True when workspace voice output (TTS) is enabled.
  bool get isVoiceEnabled => settings.ttsVolume > 0.0;
  final bool isLoading;
  final String? activeSpeakingMessageId;
  final ActiveTtsPlaybackMeta? activePlaybackMeta;
  final ActiveSttTranscriptionMeta? activeSttMeta;
  final bool isSynthesizing;
  final bool isSpeaking;
  final bool isPaused;
  final bool isRecording;
  final bool isTranscribing;
  final String liveTranscript;
  final String confirmedTranscript;
  final String interimTranscript;
  final String detectedSttLanguage;
  final List<double> audioLevels;
  final String lastTranscription;
  final String lastOriginalTranscription;
  final String lastSttDebugNote;
  final String? lastError;
  final VoiceSessionPhase voiceSessionPhase;
  final bool voiceSessionMuted;
  final String? voiceSessionTargetKey;

  bool get isVoiceSessionActive => voiceSessionPhase != VoiceSessionPhase.off;

  SpeechProviderConnection? get defaultTtsConnection {
    final id = settings.defaultTtsConnectionId;
    if (id != null && id.isNotEmpty) {
      final match = connections
          .where((c) => c.enabled && c.id == id && c.kind.supportsTts)
          .firstOrNull;
      if (match != null) return match;
    }
    final ranked = AdaptiveSpeechRouter.rankCandidates(
      connections: connections,
      detectedLocale: SpeechLanguageDetector.detect(
        '',
        languageHint: settings.ttsLanguage,
      ),
      forTts: true,
      preference: routingConfig.routingPreference,
    );
    return ranked.firstOrNull?.connection;
  }

  SpeechProviderConnection? get defaultSttConnection {
    final id = settings.defaultSttConnectionId;
    if (id != null && id.isNotEmpty) {
      final match = connections
          .where((c) => c.enabled && c.id == id && c.kind.supportsStt)
          .firstOrNull;
      if (match != null) return match;
    }
    final ranked = AdaptiveSpeechRouter.rankCandidates(
      connections: connections,
      detectedLocale: SpeechLanguageDetector.detect(
        '',
        languageHint: settings.sttLanguage,
      ),
      forTts: false,
      preference: routingConfig.routingPreference,
    );
    return ranked.firstOrNull?.connection;
  }

  WorkspaceSpeechState copyWith({
    List<SpeechProviderConnection>? connections,
    WorkspaceSpeechSettings? settings,
    WorkspaceSpeechRoutingConfig? routingConfig,
    Map<String, SpeechCapabilitiesDiscovery>? discoveries,
    Map<String, AgentVoiceOverride>? agentOverrides,
    List<AudioInputDevice>? microphones,
    bool? isLoading,
    String? Function()? activeSpeakingMessageId,
    ActiveTtsPlaybackMeta? Function()? activePlaybackMeta,
    ActiveSttTranscriptionMeta? Function()? activeSttMeta,
    bool? isSynthesizing,
    bool? isSpeaking,
    bool? isPaused,
    bool? isRecording,
    bool? isTranscribing,
    String? liveTranscript,
    String? confirmedTranscript,
    String? interimTranscript,
    String? detectedSttLanguage,
    List<double>? audioLevels,
    String? lastTranscription,
    String? lastOriginalTranscription,
    String? lastSttDebugNote,
    String? Function()? lastError,
    VoiceSessionPhase? voiceSessionPhase,
    bool? voiceSessionMuted,
    String? Function()? voiceSessionTargetKey,
  }) => WorkspaceSpeechState(
    workspaceId: workspaceId,
    connections: connections ?? this.connections,
    settings: settings ?? this.settings,
    routingConfig: routingConfig ?? this.routingConfig,
    discoveries: discoveries ?? this.discoveries,
    agentOverrides: agentOverrides ?? this.agentOverrides,
    microphones: microphones ?? this.microphones,
    isLoading: isLoading ?? this.isLoading,
    activeSpeakingMessageId: activeSpeakingMessageId != null
        ? activeSpeakingMessageId()
        : this.activeSpeakingMessageId,
    activePlaybackMeta: activePlaybackMeta != null
        ? activePlaybackMeta()
        : this.activePlaybackMeta,
    activeSttMeta: activeSttMeta != null ? activeSttMeta() : this.activeSttMeta,
    isSynthesizing: isSynthesizing ?? this.isSynthesizing,
    isSpeaking: isSpeaking ?? this.isSpeaking,
    isPaused: isPaused ?? this.isPaused,
    isRecording: isRecording ?? this.isRecording,
    isTranscribing: isTranscribing ?? this.isTranscribing,
    liveTranscript: liveTranscript ?? this.liveTranscript,
    confirmedTranscript: confirmedTranscript ?? this.confirmedTranscript,
    interimTranscript: interimTranscript ?? this.interimTranscript,
    detectedSttLanguage: detectedSttLanguage ?? this.detectedSttLanguage,
    audioLevels: audioLevels ?? this.audioLevels,
    lastTranscription: lastTranscription ?? this.lastTranscription,
    lastOriginalTranscription:
        lastOriginalTranscription ?? this.lastOriginalTranscription,
    lastSttDebugNote: lastSttDebugNote ?? this.lastSttDebugNote,
    lastError: lastError != null ? lastError() : this.lastError,
    voiceSessionPhase: voiceSessionPhase ?? this.voiceSessionPhase,
    voiceSessionMuted: voiceSessionMuted ?? this.voiceSessionMuted,
    voiceSessionTargetKey: voiceSessionTargetKey != null
        ? voiceSessionTargetKey()
        : this.voiceSessionTargetKey,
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
  Timer? _interimSttTimer;
  CancelToken? _interimSttCancel;
  bool _interimSttInFlight = false;
  int _lastInterimPcmBytes = 0;
  Timer? _vadSilenceTimer;
  Duration _vadSilenceDelay = const Duration(milliseconds: 1600);
  Future<void> Function(String utterance)? _voiceUtteranceCallback;
  VoidCallback? _voiceInterruptCallback;
  DateTime? _ttsStartedAt;
  DateTime? _thinkingStartedAt;
  int _bargeInFrames = 0;
  bool _committingVoiceTurn = false;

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
        _onAssistantSpeechFinishedNaturally();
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
      if ((wsId == workspaceId || wsId == kGlobalSpeechScopeId) &&
          ref.mounted) {
        unawaited(_reloadFromRemoteSync());
      }
    });
    final globalSpeechSub = WorkspaceSyncBus.instance.stream.listen((wsId) {
      if (workspaceId != kGlobalSpeechScopeId &&
          wsId == kGlobalSpeechScopeId &&
          ref.mounted) {
        unawaited(_reloadFromRemoteSync());
      }
    });
    ref.onDispose(() {
      _stopInterimSttPolling();
      _vadSilenceTimer?.cancel();
      _vadSilenceTimer = null;
      _voiceUtteranceCallback = null;
      _voiceInterruptCallback = null;
      unawaited(remoteSyncSub.cancel());
      unawaited(globalSpeechSub.cancel());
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

  /// Reloads connections, settings, routing config, and overrides from storage
  /// without interrupting active playback or recording.
  Future<void> reload() => _reloadFromRemoteSync();

  /// Non-disruptive live reload when a remote workspace snapshot or Global App
  /// Settings speech pool updates connections/settings (never interrupts active
  /// TTS/STT).
  Future<void> _reloadFromRemoteSync() async {
    final routingCfg = await _loadRoutingConfig();
    if (!ref.mounted) return;
    final conns = await _mergeWithGlobalConnections(
      await _repo.listConnections(workspaceId),
      routingCfg,
    );
    if (!ref.mounted) return;
    final settings = await _repo.getSettings(workspaceId);
    if (!ref.mounted) return;
    final overrides = await _loadAgentOverrides();
    if (!ref.mounted) return;
    state = state.copyWith(
      connections: conns,
      settings: settings,
      routingConfig: routingCfg,
      agentOverrides: overrides,
      isLoading: false,
    );
  }

  /// Merges workspace-scoped speech connections with the shared Global Speech
  /// Hub (`__global__`) so models & API keys configured once in Global App
  /// Settings are selectable across all local workspaces (and Remote Workspaces
  /// set to **This Device**) with zero duplication.
  Future<List<SpeechProviderConnection>> _mergeWithGlobalConnections(
    List<SpeechProviderConnection> workspaceConns,
    WorkspaceSpeechRoutingConfig routingCfg,
  ) async {
    if (workspaceId == kGlobalSpeechScopeId) return workspaceConns;
    Workspace? ws;
    try {
      ws = await ref.read(workspaceRepositoryProvider).findById(workspaceId);
    } catch (_) {}
    if (!ref.mounted) return workspaceConns;
    final isRemoteWs = ws != null && ws.isRemote;
    final effectiveTarget = routingCfg.effectiveExecutionTarget(
      isRemoteWorkspace: isRemoteWs,
    );
    final useThisDeviceGlobal =
        !isRemoteWs ||
        (!kIsWeb && effectiveTarget == SpeechExecutionTarget.localDevice);
    if (!useThisDeviceGlobal) return workspaceConns;

    final globalConns = await _repo.listConnections(kGlobalSpeechScopeId);
    if (!ref.mounted) return workspaceConns;
    if (isRemoteWs) {
      // Explicit "This Device" mode on a Remote Workspace uses strictly this
      // device's global engines + cloud providers.
      return globalConns;
    }
    if (globalConns.isEmpty) return workspaceConns;
    final merged = <SpeechProviderConnection>[...workspaceConns];
    for (final g in globalConns) {
      final isBuiltin =
          SpeechCatalog.findLocalByKind(g.kind) != null ||
          SpeechCatalog.findCloudByKind(g.kind) != null;
      final dup = merged.any(
        (e) =>
            e.id == g.id ||
            (isBuiltin && e.kind == g.kind) ||
            (!isBuiltin &&
                e.kind == g.kind &&
                e.endpointUrl.trim() == g.endpointUrl.trim() &&
                e.name.trim() == g.name.trim()),
      );
      if (!dup) merged.add(g);
    }
    return merged;
  }

  static bool _isLegacyOsVoice(String voiceId) {
    final low = voiceId.trim().toLowerCase();
    return low.startsWith('microsoft ') &&
        (low.contains('desktop') ||
            low.contains('zira') ||
            low.contains('david') ||
            low.contains('hortense') ||
            low.contains('mark') ||
            low.contains('hazel') ||
            low.contains('george') ||
            low.contains('paul') ||
            low.contains('julie'));
  }

  /// Reloads speech connections, settings, routing config, and microphones.
  Future<void> refresh() => _load();

  Future<void> _load() async {
    if (!ref.mounted) return;
    final repo = _repo;
    final mic = _mic;
    final routingCfg = await _loadRoutingConfig();
    if (!ref.mounted) return;

    var conns = await repo.listConnections(workspaceId);
    if (!ref.mounted) return;
    var settings = await repo.getSettings(workspaceId);
    if (!ref.mounted) return;

    // One-time v2 catalog migration: remove legacy auto-seeded OS Native and
    // deprecated bulk provider entries (e.g. sherpa-onnx, piper, kokoro) that
    // were removed from the catalog, and clear legacy Windows SAPI voice IDs
    // like "Microsoft Zira Desktop" so Auto Adaptive routing works cleanly.
    String? migratedFlag;
    String? seededFlag;
    try {
      final agentRepo = ref.read(agentRepositoryProvider);
      migratedFlag = await agentRepo.readStudioPref(
        workspaceId,
        'speech_catalog_migrated_v2',
      );
      seededFlag = await agentRepo.readStudioPref(
        workspaceId,
        'speech_defaults_seeded_v2',
      );
    } catch (_) {}
    if (!ref.mounted) return;

    var mutatedDuringLoad = false;
    final deprecatedConns = conns
        .where(
          (c) =>
              c.id == 'os-native-$workspaceId' ||
              (migratedFlag != 'true' &&
                  !SpeechProviderKind.pickerOptions.contains(c.kind) &&
                  c.kind != SpeechProviderKind.osNative),
        )
        .toList(growable: false);
    if (deprecatedConns.isNotEmpty) {
      for (final old in deprecatedConns) {
        await repo.deleteConnection(old.id);
        if (!ref.mounted) return;
        if (settings.defaultTtsConnectionId == old.id) {
          settings = settings.copyWith(defaultTtsConnectionId: () => null);
        }
        if (settings.defaultSttConnectionId == old.id) {
          settings = settings.copyWith(defaultSttConnectionId: () => null);
        }
      }
      mutatedDuringLoad = true;
    }

    if (_isLegacyOsVoice(settings.ttsVoiceId)) {
      settings = settings.copyWith(ttsVoiceId: '');
      mutatedDuringLoad = true;
    }

    if (mutatedDuringLoad) {
      await repo.saveSettings(settings);
      if (!ref.mounted) return;
      conns = await repo.listConnections(workspaceId);
      if (!ref.mounted) return;
    }

    if (migratedFlag != 'true') {
      try {
        await ref
            .read(agentRepositoryProvider)
            .writeStudioPref(workspaceId, 'speech_catalog_migrated_v2', 'true');
      } catch (_) {}
      if (!ref.mounted) return;
    }

    // Sync recommended local neural speech models with ACTUAL installed host
    // runtimes so:
    //  1. Uninstalled local models (e.g. VoxCPM2 before install) NEVER appear
    //     enabled or inside TTS/STT dropdowns.
    //  2. Local models already installed in ANY workspace on this host are
    //     reused automatically across workspaces with zero re-download!
    if (!kIsWeb && Platform.environment['FLUTTER_TEST'] != 'true') {
      try {
        final prov = ref.read(hostRuntimeProvisionerProvider);
        for (final spec in SpeechCatalog.recommendedLocalModels) {
          final rtKind = HostRuntimeKind.tryFromWire(spec.runtimeComponentWire);
          if (rtKind == null) continue;
          var rt = prov.snapshot.component(rtKind);
          if (rt.checkedAt == null) {
            rt = await prov.refresh(rtKind);
            if (!ref.mounted) return;
          }
          final existing = conns
              .where((c) => c.kind == spec.providerKind)
              .firstOrNull;
          if (!rt.status.isInstalled) {
            // Purge stale auto-seeded or uninstalled local connections so they
            // never leak into dropdowns or show bogus enabled switches.
            if (existing != null &&
                (existing.endpointUrl.contains('127.0.0.1') ||
                    existing.endpointUrl.contains('localhost'))) {
              await repo.deleteConnection(existing.id);
              if (!ref.mounted) return;
              if (settings.defaultTtsConnectionId == existing.id) {
                settings = settings.copyWith(defaultTtsConnectionId: () => null);
                mutatedDuringLoad = true;
              }
              if (settings.defaultSttConnectionId == existing.id) {
                settings = settings.copyWith(defaultSttConnectionId: () => null);
                mutatedDuringLoad = true;
              }
            }
          } else if (existing == null) {
            // Already installed on this host (possibly via another workspace):
            // reuse immediately unless this workspace explicitly removed it!
            String? optedOut;
            try {
              optedOut = await ref
                  .read(agentRepositoryProvider)
                  .readStudioPref(workspaceId, 'speech_opted_out_${spec.id}');
            } catch (_) {}
            if (!ref.mounted) return;
            if (optedOut != 'true') {
              await repo.saveConnection(
                SpeechProviderConnection(
                  id: '${spec.id}-$workspaceId',
                  workspaceId: workspaceId,
                  kind: spec.providerKind,
                  name: spec.name,
                  endpointUrl: rt.endpointUrl.isNotEmpty
                      ? rt.endpointUrl
                      : spec.defaultEndpoint,
                  extraConfigJson: jsonEncode({
                    'modelId': spec.defaultModelId,
                  }),
                  enabled: true,
                  isConnected: rt.status == HostRuntimeStatus.running,
                ),
              );
              if (!ref.mounted) return;
            }
          }
        }
        if (mutatedDuringLoad) {
          await repo.saveSettings(settings);
          if (!ref.mounted) return;
        }
        conns = await repo.listConnections(workspaceId);
        if (!ref.mounted) return;
      } catch (_) {}
    } else if (kIsWeb && workspaceId == kGlobalSpeechScopeId) {
      // On Flutter Web (Host Web Panel), mirror installed local speech runtimes
      // reported by the connected Host into `__global__` unless opted out, so
      // Running engines display enabled on Web identically to Desktop.
      try {
        final origin = (Uri.base.scheme == 'http' || Uri.base.scheme == 'https')
            ? Uri.base.origin
            : '';
        if (origin.isNotEmpty) {
          final tok = await RemoteProxyResolver.resolveAuthToken(
            prefsStore: ref.read(appPrefsStoreProvider),
            workspace: null,
            serverOrigin: origin,
          );
          final res = await Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 10),
              validateStatus: (s) => s != null && s < 600,
            ),
          ).get<dynamic>(
            '$origin/api/v1/runtimes/status?_ts=${DateTime.now().millisecondsSinceEpoch}',
            options: Options(
              headers: {
                'Accept': 'application/json',
                if (tok.isNotEmpty) 'Authorization': 'Bearer $tok',
              },
            ),
          );
          if (!ref.mounted) return;
          if (res.statusCode == 200 && res.data is Map) {
            final snap = HostRuntimeSuiteSnapshot.fromJson(
              Map<String, dynamic>.from(res.data as Map),
            );
            for (final spec in SpeechCatalog.recommendedLocalModels) {
              final rtKind = HostRuntimeKind.tryFromWire(
                spec.runtimeComponentWire,
              );
              if (rtKind == null) continue;
              final rt = snap.component(rtKind);
              final existing = conns
                  .where((c) => c.kind == spec.providerKind)
                  .firstOrNull;
              if (rt.status.isInstalled && existing == null) {
                String? optedOut;
                try {
                  optedOut = await ref
                      .read(agentRepositoryProvider)
                      .readStudioPref(
                        workspaceId,
                        'speech_opted_out_${spec.id}',
                      );
                } catch (_) {}
                if (!ref.mounted) return;
                if (optedOut != 'true') {
                  await repo.saveConnection(
                    SpeechProviderConnection(
                      id: '${spec.id}-$workspaceId',
                      workspaceId: workspaceId,
                      kind: spec.providerKind,
                      name: spec.name,
                      endpointUrl: rt.endpointUrl.isNotEmpty
                          ? rt.endpointUrl
                          : spec.defaultEndpoint,
                      extraConfigJson: jsonEncode({
                        'modelId': spec.defaultModelId,
                      }),
                      enabled: true,
                      isConnected: rt.status == HostRuntimeStatus.running,
                    ),
                  );
                  if (!ref.mounted) return;
                }
              }
            }
            conns = await repo.listConnections(workspaceId);
            if (!ref.mounted) return;
          }
        }
      } catch (_) {}
    } else if (!kIsWeb &&
        Platform.environment['FLUTTER_TEST'] == 'true' &&
        seededFlag != 'true' &&
        !conns.any((c) => SpeechProviderKind.pickerOptions.contains(c.kind))) {
      // Deterministic unit-test fallback when host filesystem isn't probed
      final whisperSpec = SpeechCatalog.recommendedLocalModels[0];
      final voxcpmSpec = SpeechCatalog.recommendedLocalModels[1];
      if (!conns.any((c) => c.kind == whisperSpec.providerKind)) {
        await repo.saveConnection(
          SpeechProviderConnection(
            id: 'whisper-large-v3-$workspaceId',
            workspaceId: workspaceId,
            kind: whisperSpec.providerKind,
            name: whisperSpec.name,
            endpointUrl: whisperSpec.defaultEndpoint,
            extraConfigJson: jsonEncode({'modelId': whisperSpec.defaultModelId}),
            enabled: true,
          ),
        );
        if (!ref.mounted) return;
      }
      if (!conns.any((c) => c.kind == voxcpmSpec.providerKind)) {
        await repo.saveConnection(
          SpeechProviderConnection(
            id: 'voxcpm2-$workspaceId',
            workspaceId: workspaceId,
            kind: voxcpmSpec.providerKind,
            name: voxcpmSpec.name,
            endpointUrl: voxcpmSpec.defaultEndpoint,
            extraConfigJson: jsonEncode({'modelId': voxcpmSpec.defaultModelId}),
            enabled: true,
          ),
        );
        if (!ref.mounted) return;
      }
      try {
        await ref
            .read(agentRepositoryProvider)
            .writeStudioPref(workspaceId, 'speech_defaults_seeded_v2', 'true');
      } catch (_) {}
      if (!ref.mounted) return;
      conns = await repo.listConnections(workspaceId);
      if (!ref.mounted) return;
    }

    // Merge shared Global Speech Engines (`__global__`) so models & API keys
    // installed once in Global App Settings are immediately selectable in every
    // local workspace (and remote workspaces set to "This Device") with zero
    // duplication.
    conns = await _mergeWithGlobalConnections(conns, routingCfg);
    if (!ref.mounted) return;

    final mics = await mic.listMicrophones();
    if (!ref.mounted) return;
    final overrides = await _loadAgentOverrides();
    if (!ref.mounted) return;
    state = state.copyWith(
      connections: conns,
      settings: settings,
      routingConfig: routingCfg,
      agentOverrides: overrides,
      microphones: mics,
      isLoading: false,
    );
  }

  Future<WorkspaceSpeechRoutingConfig> _loadRoutingConfig() async {
    if (!ref.mounted) return const WorkspaceSpeechRoutingConfig();
    try {
      final raw = await ref
          .read(agentRepositoryProvider)
          .readStudioPref(workspaceId, 'speech_routing_config');
      return WorkspaceSpeechRoutingConfig.tryParse(raw);
    } catch (_) {
      return const WorkspaceSpeechRoutingConfig();
    }
  }

  Future<void> updateRoutingConfig(
    WorkspaceSpeechRoutingConfig Function(WorkspaceSpeechRoutingConfig) fn,
  ) async {
    final next = fn(state.routingConfig);
    try {
      await ref
          .read(agentRepositoryProvider)
          .writeStudioPref(
            workspaceId,
            'speech_routing_config',
            jsonEncode(next.toJson()),
          );
    } catch (_) {}
    if (ref.mounted) {
      state = state.copyWith(routingConfig: next);
    }
  }

  /// Lists OTHER workspaces on this host using [kind] (for shared runtime
  /// reuse & ref-counted uninstall).
  Future<List<String>> listOtherWorkspaceIdsUsing(
    SpeechProviderKind kind,
  ) => _repo.listWorkspaceIdsUsingKind(kind, excludeWorkspaceId: workspaceId);

  Future<int> countOtherWorkspacesUsing(SpeechProviderKind kind) async =>
      (await listOtherWorkspaceIdsUsing(kind)).length;

  /// Removes a recommended local model from THIS workspace only (marking opt-out
  /// so shared host runtimes don't auto-reattach to this workspace until the
  /// user re-enables them).
  Future<void> removeRecommendedLocalModel(
    RecommendedLocalSpeechModel spec,
  ) async {
    try {
      await ref
          .read(agentRepositoryProvider)
          .writeStudioPref(workspaceId, 'speech_opted_out_${spec.id}', 'true');
    } catch (_) {}
    final existing = state.connections
        .where((c) => c.kind == spec.providerKind)
        .toList(growable: false);
    for (final c in existing) {
      await deleteConnection(c.id);
    }
  }

  /// Enables or disables one of the 3 recommended local neural speech models
  /// (creating its workspace connection automatically if needed).
  Future<SpeechProviderConnection> setRecommendedLocalModelEnabled(
    RecommendedLocalSpeechModel spec,
    bool enabled, {
    String? endpointUrl,
  }) async {
    try {
      await ref
          .read(agentRepositoryProvider)
          .writeStudioPref(
            workspaceId,
            'speech_opted_out_${spec.id}',
            enabled ? 'false' : 'true',
          );
    } catch (_) {}
    final existing = state.connections
        .where((c) => c.kind == spec.providerKind)
        .firstOrNull;
    if (existing != null) {
      final updated = existing.copyWith(
        enabled: enabled,
        endpointUrl: (endpointUrl != null && endpointUrl.trim().isNotEmpty)
            ? endpointUrl.trim()
            : existing.endpointUrl,
      );
      await _repo.saveConnection(updated);
      if (!enabled) {
        var s = state.settings;
        var changed = false;
        if (s.defaultTtsConnectionId == existing.id) {
          s = s.copyWith(defaultTtsConnectionId: () => null);
          changed = true;
        }
        if (s.defaultSttConnectionId == existing.id) {
          s = s.copyWith(defaultSttConnectionId: () => null);
          changed = true;
        }
        if (changed) await _repo.saveSettings(s);
      }
      await _load();
      return updated;
    }
    return saveConnection(
      existingId: '${spec.id}-$workspaceId',
      kind: spec.providerKind,
      name: spec.name,
      endpointUrl: (endpointUrl != null && endpointUrl.trim().isNotEmpty)
          ? endpointUrl.trim()
          : spec.defaultEndpoint,
      extraConfigJson: jsonEncode({'modelId': spec.defaultModelId}),
      enabled: enabled,
    );
  }

  /// Enables/configures one of the 4 default cloud speech providers.
  Future<SpeechProviderConnection> upsertDefaultCloudProvider(
    DefaultCloudSpeechProviderSpec spec, {
    required bool enabled,
    String? endpointUrl,
    String? apiKey,
    String? extraConfigJson,
  }) async {
    final existing = state.connections
        .where((c) => c.kind == spec.providerKind)
        .firstOrNull;
    return saveConnection(
      existingId: existing?.id ?? '${spec.id}-$workspaceId',
      kind: spec.providerKind,
      name: existing?.name ?? spec.name,
      endpointUrl: (endpointUrl != null && endpointUrl.trim().isNotEmpty)
          ? endpointUrl.trim()
          : (existing?.endpointUrl ?? spec.defaultEndpoint),
      apiKey: apiKey ?? existing?.apiKey ?? '',
      extraConfigJson: extraConfigJson ??
          existing?.extraConfigJson ??
          jsonEncode({'modelId': spec.defaultModelId}),
      enabled: enabled,
    );
  }

  Future<List<AudioInputDevice>> refreshMicrophones() async {
    final mics = await _mic.listMicrophones();
    if (ref.mounted) {
      state = state.copyWith(microphones: mics);
    }
    return mics;
  }

  Future<Map<String, AgentVoiceOverride>> _loadAgentOverrides() async {
    if (!ref.mounted) return const {};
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
    if (!enabled) {
      await _cleanupReferencesToConnection(conn.id);
    }
    var conns = await _repo.listConnections(workspaceId);
    if (!ref.mounted) return conn;
    conns = await _mergeWithGlobalConnections(conns, state.routingConfig);
    if (ref.mounted) {
      state = state.copyWith(connections: conns, isLoading: false);
    }
    return conn;
  }

  Future<void> _cleanupReferencesToConnection(String connectionId) async {
    var s = state.settings;
    var settingsChanged = false;
    var routing = state.routingConfig;
    var routingChanged = false;
    if (s.defaultTtsConnectionId == connectionId) {
      s = s.copyWith(defaultTtsConnectionId: () => null, ttsVoiceId: '');
      settingsChanged = true;
      if (routing.manualTtsOverride) {
        routing = routing.copyWith(manualTtsOverride: false);
        routingChanged = true;
      }
    }
    if (s.defaultSttConnectionId == connectionId) {
      s = s.copyWith(defaultSttConnectionId: () => null);
      settingsChanged = true;
      if (routing.manualSttOverride) {
        routing = routing.copyWith(manualSttOverride: false);
        routingChanged = true;
      }
    }
    if (settingsChanged) {
      await _repo.saveSettings(s);
    }
    if (routingChanged) {
      await updateRoutingConfig((_) => routing);
    }
    final staleAgents = state.agentOverrides.entries
        .where((e) => e.value.ttsConnectionId == connectionId)
        .map((e) => e.key)
        .toList(growable: false);
    for (final agentId in staleAgents) {
      final prev = state.agentOverrides[agentId];
      if (prev != null) {
        await setAgentVoiceOverride(
          agentId,
          AgentVoiceOverride(
            ttsConnectionId: null,
            voiceId: '',
            speed: prev.speed,
          ),
        );
      }
    }
  }

  void clearError() {
    if (ref.mounted && state.lastError != null) {
      state = state.copyWith(lastError: () => null);
    }
  }

  Future<void> _fastReloadLocal() async {
    if (!ref.mounted) return;
    var conns = await _repo.listConnections(workspaceId);
    if (!ref.mounted) return;
    final settings = await _repo.getSettings(workspaceId);
    if (!ref.mounted) return;
    conns = await _mergeWithGlobalConnections(conns, state.routingConfig);
    if (!ref.mounted) return;
    state = state.copyWith(
      connections: conns,
      settings: settings,
      isLoading: false,
    );
  }

  Future<void> toggleConnectionEnabled(
    SpeechProviderConnection conn,
    bool enabled,
  ) async {
    await _repo.saveConnection(conn.copyWith(enabled: enabled));
    if (!enabled) {
      await _cleanupReferencesToConnection(conn.id);
    }
    if (!enabled && ref.mounted) {
      state = state.copyWith(lastError: () => null);
    }
    await _fastReloadLocal();
  }

  Future<void> deleteConnection(String connectionId) async {
    await _repo.deleteConnection(connectionId);
    await _cleanupReferencesToConnection(connectionId);
    if (ref.mounted) {
      final nextDisc = Map<String, SpeechCapabilitiesDiscovery>.from(
        state.discoveries,
      )..remove(connectionId);
      state = state.copyWith(
        connections: state.connections
            .where((c) => c.id != connectionId)
            .toList(growable: false),
        discoveries: nextDisc,
        lastError: () => null,
      );
    }
    await _fastReloadLocal();
  }

  /// Automatically installs and/or starts ANTIC's managed Local Neural Speech
  /// runtimes (Whisper Large V3, VoxCPM2, SeamlessM4T v2) when selected for the
  /// Transparently rewrites host-loopback speech endpoints (`127.0.0.1:18430`,
  /// `:18432`, `:18433`, custom local ports) through the remote ANTIC host's
  /// authenticated `/api/v1/proxy/local/<port>` route when this workspace is
  /// hosted remotely or opened from Flutter Web.
  Future<({SpeechProviderConnection connection, Map<String, String> headers, bool proxied})>
  _resolveSpeechConnection(SpeechProviderConnection conn) async {
    if (workspaceId == kGlobalSpeechScopeId && !kIsWeb) {
      return (connection: conn, headers: const <String, String>{}, proxied: false);
    }
    Workspace? ws;
    if (workspaceId != kGlobalSpeechScopeId) {
      try {
        ws = await ref.read(workspaceRepositoryProvider).findById(workspaceId);
      } catch (_) {}
    }
    final isRemoteWs = ws != null && ws.isRemote;
    final effectiveTarget = state.routingConfig.effectiveExecutionTarget(
      isRemoteWorkspace: isRemoteWs,
    );
    if (!kIsWeb && effectiveTarget == SpeechExecutionTarget.localDevice) {
      // User chose "This Device": run speech directly against this machine's
      // local engine without remote proxying.
      return (connection: conn, headers: const <String, String>{}, proxied: false);
    }
    var serverOrigin = '';
    if (ws != null && ws.location.trim().isNotEmpty) {
      try {
        serverOrigin = parseServerAddress(ws.location).origin;
      } catch (_) {}
    }
    var customRemoteOrigin = '';
    var authToken = '';
    try {
      final prefsStore = ref.read(appPrefsStoreProvider);
      if (!isRemoteWs && !kIsWeb && workspaceId != kGlobalSpeechScopeId) {
        final custom = await RemoteProxyResolver.readCustomRemoteHost(
          prefsStore: prefsStore,
          workspaceId: workspaceId,
        );
        customRemoteOrigin = custom.origin;
        authToken = custom.token.isNotEmpty
            ? custom.token
            : await RemoteProxyResolver.resolveAuthToken(
                prefsStore: prefsStore,
                workspace: ws,
                serverOrigin: customRemoteOrigin,
              );
      } else {
        authToken = await RemoteProxyResolver.resolveAuthToken(
          prefsStore: prefsStore,
          workspace: ws,
          serverOrigin: serverOrigin,
        );
      }
    } catch (_) {}
    final resolved = RemoteProxyResolver.resolveUrl(
      conn.endpointUrl,
      workspace: ws,
      authToken: authToken,
      preferLocalDevice:
          !kIsWeb && effectiveTarget == SpeechExecutionTarget.localDevice,
      customRemoteOrigin: customRemoteOrigin,
    );
    return (
      connection: resolved.proxied
          ? conn.copyWith(endpointUrl: resolved.endpointUrl)
          : conn,
      headers: resolved.headers,
      proxied: resolved.proxied,
    );
  }

  /// first time — zero manual external setup, zero "Connection refused" wall.
  Future<void> _ensureManagedSpeechRuntime(
    SpeechProviderConnection conn, {
    bool isProxied = false,
  }) async {
    if (kIsWeb || isProxied || Platform.environment['FLUTTER_TEST'] == 'true') {
      return;
    }
    final uri = Uri.tryParse(conn.endpointUrl.trim());
    final host = uri?.host.toLowerCase() ?? '';
    final isLoopback = host == '127.0.0.1' || host == 'localhost' || host == '::1';
    if (!isLoopback) return;
    HostRuntimeKind? kind;
    if (conn.kind == SpeechProviderKind.fasterWhisper && uri?.port == 18430) {
      kind = HostRuntimeKind.speechStt;
    } else if (conn.kind == SpeechProviderKind.voxcpm2 && uri?.port == 18432) {
      kind = HostRuntimeKind.speechTts;
    } else if (conn.kind == SpeechProviderKind.seamlessM4tV2 &&
        uri?.port == 18433) {
      kind = HostRuntimeKind.speechSeamless;
    }
    if (kind == null) return;
    final prov = ref.read(hostRuntimeProvisionerProvider);
    final st = await prov.refresh(kind);
    if (st.status == HostRuntimeStatus.notInstalled) {
      await prov.install(kind, autoStart: true);
    } else if (st.status == HostRuntimeStatus.installedStopped) {
      await prov.start(kind);
    }
  }

  Future<SpeechCapabilitiesDiscovery?> testAndDiscoverConnection(
    SpeechProviderConnection conn,
  ) async {
    try {
      final eff = await _resolveSpeechConnection(conn);
      await _ensureManagedSpeechRuntime(conn, isProxied: eff.proxied);
      final cap = await _gateway.discoverCapabilities(
        eff.connection,
        proxyHeaders: eff.headers,
      );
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
          RegExp(
            r'```antic-(?:action|card|chart|media)[\s\S]*?```',
            caseSensitive: false,
          ),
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
    if (state.isLoading || state.connections.isEmpty) {
      await _load();
      if (!ref.mounted) return;
    }
    if (!state.isVoiceEnabled) return;
    final cleanText = sanitizeForSpeech(text);
    if (cleanText.isEmpty) return;
    _ownsPlayback = true;

    final detectedLocale = SpeechLanguageDetector.detect(
      cleanText,
      languageHint: state.settings.ttsLanguage,
    );
    final agentOv = agentId == null ? null : state.agentOverrides[agentId];
    final manualId =
        overrideConnectionId ??
        agentOv?.ttsConnectionId ??
        state.settings.defaultTtsConnectionId;
    final candidates = AdaptiveSpeechRouter.rankCandidates(
      connections: state.connections,
      detectedLocale: detectedLocale,
      forTts: true,
      manualOverrideConnectionId: manualId,
      preference: state.routingConfig.routingPreference,
    );
    if (candidates.isEmpty) {
      _ownsPlayback = false;
      state = state.copyWith(
        lastError: () =>
            'No TTS provider enabled for this workspace. Install VoxCPM2 / SeamlessM4T v2 or enable a cloud provider in Workspace → Voice & Speech.',
      );
      return;
    }

    final cancelToken = CancelToken();
    _ttsCancel = cancelToken;
    state = state.copyWith(
      activeSpeakingMessageId: () => messageId,
      isSynthesizing: true,
      isSpeaking: false,
      isPaused: false,
      lastError: () => null,
    );

    String? lastFailure;
    for (var i = 0; i < candidates.length; i++) {
      if (cancelToken.isCancelled || !ref.mounted) break;
      final cand = candidates[i];
      final conn = cand.connection;
      final resolvedVoice =
          (overrideVoiceId != null && overrideVoiceId.isNotEmpty)
          ? overrideVoiceId
          : (agentOv != null && agentOv.voiceId.isNotEmpty
                ? agentOv.voiceId
                : (state.settings.ttsVoiceId.isNotEmpty
                      ? state.settings.ttsVoiceId
                      : cand.suggestedVoice));

      final initialMeta = ActiveTtsPlaybackMeta(
        messageId: messageId,
        providerName: conn.name,
        providerKind: conn.kind,
        brandId: SpeechCatalog.brandIdForKind(conn.kind),
        modelName: cand.modelName,
        voiceName: resolvedVoice.isNotEmpty ? resolvedVoice : 'auto',
        languageCode: detectedLocale.languageCode,
        dialectCode: detectedLocale.dialectCode,
        wasFallback: i > 0,
        fallbackReason: lastFailure ?? '',
      );
      if (ref.mounted) {
        state = state.copyWith(activePlaybackMeta: () => initialMeta);
      }

      final sw = Stopwatch()..start();
      try {
        final eff = await _resolveSpeechConnection(conn);
        await _ensureManagedSpeechRuntime(conn, isProxied: eff.proxied);
        final req = AnticTtsRequest(
          text: cleanText,
          voiceId: resolvedVoice,
          language: detectedLocale.localeTag,
          speed: overrideSpeed ?? agentOv?.speed ?? state.settings.ttsSpeed,
          pitch: state.settings.ttsPitch,
          volume: state.settings.ttsVolume,
        );
        final result = await _gateway.synthesize(
          connection: eff.connection,
          request: req,
          proxyHeaders: eff.headers,
          cancelToken: cancelToken,
        );
        sw.stop();
        if (cancelToken.isCancelled || !ref.mounted) return;

        final actualModel =
            result.playbackMetadata['model']?.toString().trim() ?? '';
        final actualVoice =
            result.playbackMetadata['voice']?.toString().trim() ?? '';
        final finalMeta = ActiveTtsPlaybackMeta(
          messageId: messageId,
          providerName: conn.name,
          providerKind: conn.kind,
          brandId: SpeechCatalog.brandIdForKind(conn.kind),
          modelName: actualModel.isNotEmpty ? actualModel : cand.modelName,
          voiceName: actualVoice.isNotEmpty
              ? actualVoice
              : (resolvedVoice.isNotEmpty ? resolvedVoice : 'auto'),
          languageCode: detectedLocale.languageCode,
          dialectCode: detectedLocale.dialectCode,
          wasFallback: i > 0,
          fallbackReason: lastFailure ?? '',
        );
        if (ref.mounted) {
          state = state.copyWith(activePlaybackMeta: () => finalMeta);
        }

        final reportedCost =
            (result.playbackMetadata['providerReportedCostUsd'] as num?)
                ?.toDouble();
        final estAudioSec = result.audioBytes.isNotEmpty
            ? (result.audioBytes.length / 16000.0).clamp(0.5, 3600.0)
            : (cleanText.length / 15.0).clamp(0.5, 3600.0);
        unawaited(
          ref
              .read(aiUsageServiceProvider)
              .recordSpeechUsage(
                workspaceId: workspaceId,
                providerId: conn.id,
                providerName: conn.name,
                providerKind: conn.kind.wireName,
                endpointUrl: conn.endpointUrl,
                isLocalKind: conn.kind.isLocal,
                isTts: true,
                agentId: agentId,
                messageId: messageId,
                modelHint: finalMeta.modelName,
                characterCount: cleanText.length,
                audioSeconds: estAudioSec,
                providerReportedCostUsd: reportedCost,
                durationMs: sw.elapsedMilliseconds,
              )
              .then((_) {
                if (ref.mounted) {
                  ref.read(usageRefreshTickProvider.notifier).bump();
                }
              })
              .catchError((_) {}),
        );

        if (result.playedNatively) {
          if (ref.mounted && state.activeSpeakingMessageId == messageId) {
            state = state.copyWith(isSynthesizing: false, isSpeaking: true);
          }
          if (_ttsCancel == cancelToken) _ttsCancel = null;
          return;
        }
        if (ref.mounted && state.activeSpeakingMessageId == messageId) {
          state = state.copyWith(isSynthesizing: false, isSpeaking: true);
        }
        await _player.playBytes(
          bytes: result.audioBytes,
          format: result.audioFormat,
          onError: (playErr) {
            if (ref.mounted) {
              state = state.copyWith(lastError: () => playErr);
            }
          },
          onComplete: () {
            _ownsPlayback = false;
            if (ref.mounted && state.activeSpeakingMessageId == messageId) {
              state = state.copyWith(
                isSynthesizing: false,
                isSpeaking: false,
                isPaused: false,
                activeSpeakingMessageId: () => null,
              );
              _onAssistantSpeechFinishedNaturally();
            }
          },
        );
        if (_ttsCancel == cancelToken) _ttsCancel = null;
        return;
      } catch (e) {
        if (cancelToken.isCancelled) {
          _ownsPlayback = false;
          if (_ttsCancel == cancelToken) _ttsCancel = null;
          if (ref.mounted) {
            state = state.copyWith(
              isSynthesizing: false,
              isSpeaking: false,
              isPaused: false,
              activeSpeakingMessageId: () => null,
            );
          }
          return;
        }
        lastFailure = '${conn.name}: ${e.toString().replaceFirst('Exception: ', '')}';
      }
    }

    _ownsPlayback = false;
    if (_ttsCancel == cancelToken) _ttsCancel = null;
    if (ref.mounted) {
      state = state.copyWith(
        isSynthesizing: false,
        isSpeaking: false,
        isPaused: false,
        activeSpeakingMessageId: () => null,
        lastError: () => lastFailure ?? 'Speech synthesis failed.',
      );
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
        isSynthesizing: false,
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

  DateTime _lastAudioUiEmit = DateTime.fromMillisecondsSinceEpoch(0);
  final List<double> _audioLevelBuf = [];

  void _pushAudioLevel(double level) {
    if (!ref.mounted || (!state.isRecording && !state.isVoiceSessionActive)) {
      return;
    }
    _audioLevelBuf.add(level);
    if (_audioLevelBuf.length > 220) {
      _audioLevelBuf.removeRange(0, _audioLevelBuf.length - 220);
    }
    // Throttle UI state emission to ~20 Hz so 80 Hz waveIn buffers never
    // freeze Windows Desktop by rebuilding large chat trees every 12ms, while
    // always flushing when the 220-sample window fills or on the first sample.
    final nowUi = DateTime.now();
    if (_audioLevelBuf.length == 1 ||
        _audioLevelBuf.length == 220 ||
        nowUi.difference(_lastAudioUiEmit).inMilliseconds >= 48) {
      _lastAudioUiEmit = nowUi;
      state = state.copyWith(audioLevels: List<double>.from(_audioLevelBuf));
    }

    if (!state.isVoiceSessionActive || state.voiceSessionMuted) return;

    // 1. Real-time Barge-In while Speaking OR Thinking:
    //    - While speaking: stop TTS immediately on 2 frames >= 0.22 (450ms echo guard).
    //    - While thinking: cancel in-flight generation & listen immediately on
    //      2 frames >= 0.22 (350ms trailing guard so user's just-finished word
    //      doesn't cancel their own turn).
    if (state.voiceSessionPhase == VoiceSessionPhase.speaking ||
        state.voiceSessionPhase == VoiceSessionPhase.thinking) {
      final isThinking = state.voiceSessionPhase == VoiceSessionPhase.thinking;
      final guardMs = isThinking ? 350 : 450;
      final startedAt = isThinking ? _thinkingStartedAt : _ttsStartedAt;
      final elapsed = startedAt == null
          ? 1000
          : DateTime.now().difference(startedAt).inMilliseconds;
      if (elapsed >= guardMs && level >= 0.22) {
        _bargeInFrames++;
        if (_bargeInFrames >= 2) {
          _bargeInFrames = 0;
          unawaited(_triggerVoiceBargeIn());
        }
      } else if (level < 0.16) {
        _bargeInFrames = 0;
      }
      return;
    }

    // 2. Non-interrupting End-of-Turn VAD: while the user is still speaking,
    //    every amplitude peak above 0.14 resets the silence timer so we NEVER
    //    cut the user off mid-sentence while ignoring quiet room/fan hum.
    if (state.voiceSessionPhase == VoiceSessionPhase.listening &&
        level >= 0.14) {
      if (_composeLiveText().isNotEmpty) {
        _resetVadSilenceTimer();
      } else if (_isVoiceMicCapturing) {
        _voiceMicSpeechDetected = true;
        _resetVadSilenceTimer();
      }
    }
  }

  // ── ChatGPT-style Autonomous Live Voice Session (VAD + Barge-In) ──────────

  bool _voiceSessionUseLiveMic = true;
  bool _voiceMicSpeechDetected = false;
  bool _isVoiceMicCapturing = false;

  Future<void> startVoiceSession({
    required String targetKey,
    required Future<void> Function(String utterance) onUtterance,
    VoidCallback? onInterrupt,
    Duration silenceCommitDelay = const Duration(milliseconds: 1600),
    bool startLiveMic = true,
  }) async {
    await stopSpeaking();
    if (state.isLoading || state.connections.isEmpty) {
      await _load();
      if (!ref.mounted) return;
    }
    _vadSilenceTimer?.cancel();
    _vadSilenceDelay = silenceCommitDelay;
    _voiceUtteranceCallback = onUtterance;
    _voiceInterruptCallback = onInterrupt;
    _voiceSessionUseLiveMic = startLiveMic;
    _voiceMicSpeechDetected = false;
    _isVoiceMicCapturing = false;
    _bargeInFrames = 0;
    _committingVoiceTurn = false;
    _thinkingStartedAt = null;
    _finalChunks.clear();
    _currentPartial = '';

    // Ensure voice output is enabled so the assistant speaks back aloud.
    if (!state.isVoiceEnabled) {
      await setVoiceEnabled(true);
    }
    if (!ref.mounted) return;
    state = state.copyWith(
      voiceSessionPhase: VoiceSessionPhase.listening,
      voiceSessionMuted: false,
      voiceSessionTargetKey: () => targetKey,
      isRecording: false,
      liveTranscript: '',
      audioLevels: const [],
      lastError: () => null,
    );
    if (_voiceSessionUseLiveMic) {
      await _beginVoiceSessionListening();
    }
  }

  Future<void> _beginVoiceSessionListening() async {
    if (!ref.mounted ||
        !_voiceSessionUseLiveMic ||
        !state.isVoiceSessionActive ||
        state.voiceSessionMuted) {
      return;
    }
    final sttConn = state.defaultSttConnection;
    if (sttConn == null) {
      state = state.copyWith(
        lastError: () =>
            'No STT engine is installed or enabled yet. Install Whisper Large V3 or enable a cloud STT provider in Workspace → Voice & Speech.',
      );
      return;
    }
    final canLiveStt = sttConn.kind == SpeechProviderKind.osNative &&
        ((!kIsWeb && Platform.isWindows) ||
            (kIsWeb && WebSpeechBridge.isSttSupported));
    if (canLiveStt) {
      if (_liveStt.isActive) return;
      try {
        await _liveStt.start(
          languageHint: state.settings.sttLanguage,
          autoDetect: state.settings.sttAutoDetect,
          onLevel: _pushAudioLevel,
          onPartial: _handleVoiceSessionSpeechChunk,
          onFinal: (f) => _handleVoiceSessionSpeechChunk(f, isFinal: true),
          onLanguageDetected: (lang) {
            if (ref.mounted && lang != state.detectedSttLanguage) {
              state = state.copyWith(detectedSttLanguage: lang);
            }
          },
          onError: (err) {
            if (!ref.mounted || !state.isVoiceSessionActive) return;
            state = state.copyWith(lastError: () => err);
          },
        );
      } catch (e) {
        if (ref.mounted && state.isVoiceSessionActive) {
          state = state.copyWith(
            lastError: () => e.toString().replaceFirst('Exception: ', ''),
          );
        }
      }
      return;
    }

    // Neural / Cloud STT (Whisper Large V3, SeamlessM4T v2, Google, OpenAI, Azure):
    // Capture live PCM audio with real-time RMS waveform levels + VAD!
    if (_mic.isRecording || !_mic.isSupported) return;
    _voiceMicSpeechDetected = false;
    _isVoiceMicCapturing = true;
    _ownsRecording = true;
    state = state.copyWith(
      activeSttMeta: () => ActiveSttTranscriptionMeta(
        providerName: sttConn.name,
        providerKind: sttConn.kind,
        brandId: SpeechCatalog.brandIdForKind(sttConn.kind),
        modelName: AdaptiveSpeechRouter.defaultModelNameFor(
          sttConn,
          forTts: false,
        ),
        languageCode:
            state.settings.sttAutoDetect ? '' : state.settings.sttLanguage,
      ),
    );
    try {
      await _mic.startRecording(
        deviceId: state.settings.sttMicrophoneId,
        onLevel: _pushAudioLevel,
        onError: (err) {
          _isVoiceMicCapturing = false;
          _ownsRecording = false;
          if (ref.mounted && state.isVoiceSessionActive) {
            state = state.copyWith(lastError: () => err);
          }
        },
      );
    } catch (e) {
      _isVoiceMicCapturing = false;
      _ownsRecording = false;
      if (ref.mounted && state.isVoiceSessionActive) {
        state = state.copyWith(
          lastError: () => e.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  void _handleVoiceSessionSpeechChunk(String text, {bool isFinal = false}) {
    if (!ref.mounted ||
        !state.isVoiceSessionActive ||
        state.voiceSessionMuted) {
      return;
    }
    final clean = text.trim();
    if (clean.isEmpty) return;

    // If the user starts speaking while the assistant is talking OR thinking,
    // barge in immediately (stop TTS / cancel in-flight generation) and
    // preserve these words as the start of the user's new turn!
    if (state.voiceSessionPhase == VoiceSessionPhase.speaking ||
        state.voiceSessionPhase == VoiceSessionPhase.thinking) {
      final isThinking = state.voiceSessionPhase == VoiceSessionPhase.thinking;
      final guardMs = isThinking ? 350 : 450;
      final startedAt = isThinking ? _thinkingStartedAt : _ttsStartedAt;
      final elapsed = startedAt == null
          ? 1000
          : DateTime.now().difference(startedAt).inMilliseconds;
      if (elapsed < guardMs) return;
      unawaited(_triggerVoiceBargeIn(initialText: clean, isFinal: isFinal));
      return;
    }

    if (state.voiceSessionPhase != VoiceSessionPhase.listening) return;

    if (isFinal) {
      _finalChunks.add(clean);
      _currentPartial = '';
    } else {
      _currentPartial = clean;
    }
    state = state.copyWith(liveTranscript: _composeLiveText());
    _resetVadSilenceTimer();
  }

  Future<void> _triggerVoiceBargeIn({
    String? initialText,
    bool isFinal = false,
  }) async {
    if (!ref.mounted || !state.isVoiceSessionActive) return;
    final wasThinking = state.voiceSessionPhase == VoiceSessionPhase.thinking;
    if (wasThinking) {
      _voiceInterruptCallback?.call();
    }
    await stopSpeaking();
    if (!ref.mounted || !state.isVoiceSessionActive) return;
    _bargeInFrames = 0;
    _finalChunks.clear();
    _currentPartial = '';
    if (initialText != null && initialText.isNotEmpty) {
      if (isFinal) {
        _finalChunks.add(initialText);
      } else {
        _currentPartial = initialText;
      }
    }
    state = state.copyWith(
      voiceSessionPhase: VoiceSessionPhase.listening,
      liveTranscript: _composeLiveText(),
    );
    if (!state.voiceSessionMuted && !_liveStt.isActive) {
      unawaited(_beginVoiceSessionListening());
    }
    if (_composeLiveText().isNotEmpty) {
      _resetVadSilenceTimer();
    }
  }

  /// Marks an active voice session as `thinking` when the user submits a typed
  /// prompt via the `+ Type` field while Voice Mode is open.
  void markVoiceSessionThinking(String targetKey) {
    if (!ref.mounted ||
        !state.isVoiceSessionActive ||
        state.voiceSessionTargetKey != targetKey) {
      return;
    }
    _vadSilenceTimer?.cancel();
    _finalChunks.clear();
    _currentPartial = '';
    _liveStt.resetUtterance();
    _thinkingStartedAt = DateTime.now();
    _bargeInFrames = 0;
    state = state.copyWith(
      voiceSessionPhase: VoiceSessionPhase.thinking,
      liveTranscript: '',
    );
  }

  void _resetVadSilenceTimer() {
    _vadSilenceTimer?.cancel();
    _vadSilenceTimer = Timer(_vadSilenceDelay, () {
      unawaited(_commitVoiceUtterance());
    });
  }

  Future<void> _commitVoiceUtterance() async {
    if (!ref.mounted ||
        _committingVoiceTurn ||
        !state.isVoiceSessionActive ||
        state.voiceSessionMuted ||
        state.voiceSessionPhase != VoiceSessionPhase.listening) {
      return;
    }
    var utterance = _composeLiveText();
    final usedWaveMic =
        utterance.isEmpty && _isVoiceMicCapturing && _voiceMicSpeechDetected;
    if (utterance.isEmpty && !usedWaveMic) return;
    _committingVoiceTurn = true;
    _vadSilenceTimer?.cancel();
    _finalChunks.clear();
    _currentPartial = '';
    _voiceMicSpeechDetected = false;

    if (usedWaveMic) {
      _isVoiceMicCapturing = false;
      _ownsRecording = false;
      state = state.copyWith(
        voiceSessionPhase: VoiceSessionPhase.thinking,
        liveTranscript: 'Transcribing…',
      );
      final bytes = await _mic.stopRecording();
      if (!ref.mounted) {
        _committingVoiceTurn = false;
        return;
      }
      final transcribed =
          bytes.isNotEmpty ? await _transcribeAudioBytes(bytes) : null;
      if (!ref.mounted) {
        _committingVoiceTurn = false;
        return;
      }
      if (transcribed == null || transcribed.trim().isEmpty) {
        _committingVoiceTurn = false;
        state = state.copyWith(
          voiceSessionPhase: VoiceSessionPhase.listening,
          liveTranscript: '',
        );
        unawaited(_beginVoiceSessionListening());
        return;
      }
      utterance = transcribed.trim();
    } else {
      // Keep the microphone LIVE while thinking so speaking mid-thinking
      // immediately interrupts generation and listens without dropping words!
      _liveStt.resetUtterance();
    }
    _thinkingStartedAt = DateTime.now();
    _bargeInFrames = 0;
    if (!ref.mounted) {
      _committingVoiceTurn = false;
      return;
    }
    final String finalUtterance;
    if (usedWaveMic) {
      finalUtterance = utterance;
      state = state.copyWith(
        voiceSessionPhase: VoiceSessionPhase.thinking,
        liveTranscript: '',
      );
    } else {
      final reviewed = await _runPostTranscriptionReview(
        rawText: utterance,
        confidence: null,
        sttLanguageHint: state.detectedSttLanguage,
        engineName: state.defaultSttConnection?.name ?? 'Adaptive STT',
      );
      if (!ref.mounted) {
        _committingVoiceTurn = false;
        return;
      }
      finalUtterance = reviewed.finalText.isNotEmpty
          ? reviewed.finalText
          : utterance;
      state = state.copyWith(
        voiceSessionPhase: VoiceSessionPhase.thinking,
        liveTranscript: '',
        detectedSttLanguage: reviewed.detectedLang,
        lastTranscription: finalUtterance,
        lastOriginalTranscription: reviewed.originalText,
        lastSttDebugNote: reviewed.debugNote,
      );
    }
    _committingVoiceTurn = false;
    final cb = _voiceUtteranceCallback;
    if (cb != null) {
      try {
        await cb(finalUtterance);
      } catch (e) {
        if (ref.mounted &&
            state.isVoiceSessionActive &&
            state.voiceSessionPhase == VoiceSessionPhase.thinking) {
          state = state.copyWith(
            voiceSessionPhase: VoiceSessionPhase.listening,
            lastError: () => e.toString().replaceFirst('Exception: ', ''),
          );
          await _beginVoiceSessionListening();
        }
      }
    }
  }

  /// Called by Agent Chat / Model Playground once the assistant finishes
  /// generating a reply. Speaks aloud ONLY while an Autonomous Live Voice
  /// Session is explicitly active on [targetKey] (never auto-speaks during
  /// normal typed chat) and arms barge-in + auto-resume listening.
  Future<void> notifyVoiceAssistantTurnComplete({
    required String targetKey,
    required String messageId,
    required String text,
    String? agentId,
  }) async {
    if (!ref.mounted) return;
    final clean = sanitizeForSpeech(text);
    final isMyVoiceSession = state.isVoiceSessionActive &&
        state.voiceSessionTargetKey == targetKey;
    if (!isMyVoiceSession) {
      return;
    }
    // If the user already barged in mid-thinking (so phase is back to
    // listening or muted), ignore the stale completion of the cancelled turn.
    if (state.voiceSessionPhase != VoiceSessionPhase.thinking) {
      return;
    }
    if (clean.isEmpty || !state.isVoiceEnabled) {
      if (!state.voiceSessionMuted) {
        state = state.copyWith(voiceSessionPhase: VoiceSessionPhase.listening);
        await _beginVoiceSessionListening();
      }
      return;
    }
    _ttsStartedAt = DateTime.now();
    _bargeInFrames = 0;
    state = state.copyWith(voiceSessionPhase: VoiceSessionPhase.speaking);
    // Keep mic listening while assistant speaks so user can interrupt anytime!
    if (!state.voiceSessionMuted) {
      unawaited(_beginVoiceSessionListening());
    }
    await speakMessage(
      messageId: messageId,
      text: clean,
      agentId: agentId,
    );
    // If TTS returned synchronously without remaining active, resume listening.
    if (ref.mounted &&
        state.isVoiceSessionActive &&
        state.voiceSessionPhase == VoiceSessionPhase.speaking &&
        !state.isSpeaking) {
      _onAssistantSpeechFinishedNaturally();
    }
  }

  void _onAssistantSpeechFinishedNaturally() {
    if (!ref.mounted || !state.isVoiceSessionActive) return;
    if (state.voiceSessionPhase != VoiceSessionPhase.speaking) return;
    if (state.voiceSessionMuted) {
      state = state.copyWith(voiceSessionPhase: VoiceSessionPhase.muted);
      return;
    }
    state = state.copyWith(
      voiceSessionPhase: VoiceSessionPhase.listening,
      liveTranscript: '',
    );
    unawaited(_beginVoiceSessionListening());
  }

  Future<void> toggleVoiceSessionMute() async {
    if (!state.isVoiceSessionActive) return;
    final nextMuted = !state.voiceSessionMuted;
    _vadSilenceTimer?.cancel();
    if (nextMuted) {
      if (_liveStt.isActive) await _liveStt.stop();
      if (ref.mounted) {
        state = state.copyWith(
          voiceSessionMuted: true,
          voiceSessionPhase: state.voiceSessionPhase == VoiceSessionPhase.speaking
              ? VoiceSessionPhase.speaking
              : VoiceSessionPhase.muted,
          liveTranscript: '',
          audioLevels: const [],
        );
      }
    } else {
      if (ref.mounted) {
        state = state.copyWith(
          voiceSessionMuted: false,
          voiceSessionPhase: state.isSpeaking
              ? VoiceSessionPhase.speaking
              : VoiceSessionPhase.listening,
        );
      }
      await _beginVoiceSessionListening();
    }
  }

  Future<void> stopVoiceSession() async {
    _vadSilenceTimer?.cancel();
    _vadSilenceTimer = null;
    _voiceUtteranceCallback = null;
    _voiceInterruptCallback = null;
    _thinkingStartedAt = null;
    _bargeInFrames = 0;
    _finalChunks.clear();
    _currentPartial = '';
    if (_liveStt.isActive) {
      await _liveStt.stop();
    }
    if (_isVoiceMicCapturing && _mic.isRecording) {
      _isVoiceMicCapturing = false;
      _ownsRecording = false;
      await _mic.stopRecording();
    }
    await stopSpeaking();
    if (ref.mounted) {
      state = state.copyWith(
        voiceSessionPhase: VoiceSessionPhase.off,
        voiceSessionMuted: false,
        voiceSessionTargetKey: () => null,
        liveTranscript: '',
        detectedSttLanguage: '',
        audioLevels: const [],
      );
    }
  }

  @visibleForTesting
  void debugSimulateVoiceSpeech(String text, {bool isFinal = false}) {
    _handleVoiceSessionSpeechChunk(text, isFinal: isFinal);
  }

  @visibleForTesting
  void debugSimulateVoiceLevel(double level) {
    _pushAudioLevel(level);
  }

  @visibleForTesting
  void debugClearTtsEchoGuard() {
    _ttsStartedAt = DateTime.now().subtract(const Duration(seconds: 2));
  }

  @visibleForTesting
  void debugClearThinkingGuard() {
    _thinkingStartedAt = DateTime.now().subtract(const Duration(seconds: 2));
  }

  Future<void> startRecording() async {
    // Interrupt assistant speech immediately when the user starts talking.
    await stopSpeaking();
    final sttConn = state.defaultSttConnection;
    if (sttConn == null) {
      state = state.copyWith(
        lastError: () =>
            'No STT provider enabled for this workspace. Install Whisper Large V3 / SeamlessM4T v2 or enable Google, OpenAI, or Azure in Workspace → Voice & Speech.',
      );
      return;
    }

    _finalChunks.clear();
    _currentPartial = '';
    final initialSttMeta = ActiveSttTranscriptionMeta(
      providerName: sttConn.name,
      providerKind: sttConn.kind,
      brandId: SpeechCatalog.brandIdForKind(sttConn.kind),
      modelName: AdaptiveSpeechRouter.defaultModelNameFor(
        sttConn,
        forTts: false,
      ),
      languageCode: state.settings.sttAutoDetect ? '' : state.settings.sttLanguage,
    );
    state = state.copyWith(
      isRecording: true,
      liveTranscript: '',
      confirmedTranscript: '',
      interimTranscript: '',
      audioLevels: const [],
      activeSttMeta: () => initialSttMeta,
      lastError: () => null,
    );

    try {
      if (sttConn.kind == SpeechProviderKind.osNative &&
          ((!kIsWeb && Platform.isWindows) ||
              (kIsWeb && WebSpeechBridge.isSttSupported))) {
        // Real-time streaming transcription + live mic amplitude + auto-detect!
        await _liveStt.start(
          languageHint: state.settings.sttLanguage,
          autoDetect: state.settings.sttAutoDetect,
          onLevel: _pushAudioLevel,
          onLanguageDetected: (lang) {
            if (ref.mounted && lang != state.detectedSttLanguage) {
              state = state.copyWith(detectedSttLanguage: lang);
            }
          },
          onPartial: (p) {
            _currentPartial = p;
            if (ref.mounted) {
              state = state.copyWith(
                liveTranscript: _composeLiveText(),
                confirmedTranscript: _finalChunks.join(' ').trim(),
                interimTranscript: _currentPartial.trim(),
              );
            }
          },
          onFinal: (f) {
            if (f.trim().isNotEmpty) _finalChunks.add(f.trim());
            _currentPartial = '';
            if (ref.mounted) {
              state = state.copyWith(
                liveTranscript: _composeLiveText(),
                confirmedTranscript: _finalChunks.join(' ').trim(),
                interimTranscript: '',
              );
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
        await _mic.startRecording(
          deviceId: state.settings.sttMicrophoneId,
          onLevel: _pushAudioLevel,
          onError: (err) {
            _stopInterimSttPolling();
            _ownsRecording = false;
            if (ref.mounted) {
              state = state.copyWith(
                isRecording: false,
                lastError: () => err,
              );
            }
          },
        );
        // Stream live grayed interim transcription while speaking (Whisper/local/cloud).
        _startInterimSttPolling(sttConn);
      }
    } catch (e) {
      _stopInterimSttPolling();
      _ownsRecording = false;
      if (ref.mounted) {
        state = state.copyWith(
          isRecording: false,
          lastError: () => e.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  void _stopInterimSttPolling() {
    _interimSttTimer?.cancel();
    _interimSttTimer = null;
    try {
      _interimSttCancel?.cancel('recording_stopped');
    } catch (_) {}
    _interimSttCancel = null;
    _interimSttInFlight = false;
    _lastInterimPcmBytes = 0;
  }

  void _startInterimSttPolling(SpeechProviderConnection sttConn) {
    _stopInterimSttPolling();
    _interimSttTimer = Timer.periodic(const Duration(milliseconds: 2200), (_) {
      unawaited(_pollInterimSttOnce(sttConn));
    });
  }

  Future<void> _pollInterimSttOnce(SpeechProviderConnection sttConn) async {
    if (!ref.mounted || !state.isRecording || _interimSttInFlight) return;
    final wav = await _mic.snapshotCurrentWavBytes();
    if (!ref.mounted || !state.isRecording) return;
    // Require at least ~0.5s of new audio since the last interim pass.
    if (wav.length < 16000 || wav.length <= _lastInterimPcmBytes + 16000) {
      return;
    }
    _interimSttInFlight = true;
    _lastInterimPcmBytes = wav.length;
    final cancel = CancelToken();
    _interimSttCancel = cancel;
    try {
      final eff = await _resolveSpeechConnection(sttConn);
      if (!ref.mounted || !state.isRecording || cancel.isCancelled) return;
      final res = await _gateway.transcribe(
        connection: eff.connection,
        proxyHeaders: eff.headers,
        cancelToken: cancel,
        request: AnticSttRequest(
          audioBytes: wav,
          language: state.settings.sttLanguage,
          autoDetectLanguage: state.settings.sttAutoDetect,
        ),
      );
      if (!ref.mounted || !state.isRecording || cancel.isCancelled) return;
      final txt = res.text.trim();
      if (txt.isNotEmpty) {
        // Split stable common word prefix (confirmed -> normal textPrimary)
        // from newly spoken trailing words (unconfirmed -> gray textMuted).
        final prevWords = state.liveTranscript
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toList();
        final newWords = txt
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toList();
        var common = 0;
        while (common < prevWords.length &&
            common < newWords.length &&
            prevWords[common].toLowerCase() == newWords[common].toLowerCase()) {
          common++;
        }
        final confirmed = common > 0
            ? newWords.take(common).join(' ')
            : state.confirmedTranscript;
        final interim = common > 0
            ? newWords.skip(common).join(' ')
            : txt;
        state = state.copyWith(
          liveTranscript: txt,
          confirmedTranscript: confirmed,
          interimTranscript: interim,
          detectedSttLanguage: res.detectedLanguage?.trim().isNotEmpty == true
              ? res.detectedLanguage!.trim()
              : state.detectedSttLanguage,
        );
      }
    } catch (_) {
      // Interim preview is best-effort; final stopAndTranscribe() handles errors.
    } finally {
      if (identical(_interimSttCancel, cancel)) {
        _interimSttCancel = null;
      }
      _interimSttInFlight = false;
    }
  }

  Future<void> cancelRecording() async {
    _stopInterimSttPolling();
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
        confirmedTranscript: '',
        interimTranscript: '',
        audioLevels: const [],
      );
    }
  }

  /// Resolves an active workspace chat LLM (if configured) for lightweight
  /// post-transcription AI correction — returns null silently if none exists.
  Future<({ProviderConnection provider, WorkspaceModel model})?>
  _resolveCorrectionLlm() async {
    if (!state.routingConfig.enablePostTranscriptionAiCorrection) return null;
    try {
      final repo = ref.read(modelRepositoryProvider);
      final models = await repo.listModels(workspaceId);
      final providers = await repo.listProviders(workspaceId);
      final chatModels = models.where(
        (m) =>
            m.providerConnectionId != null &&
            m.providerConnectionId!.isNotEmpty &&
            m.format != ModelFormat.diffusers,
      );
      for (final m in chatModels) {
        final p = providers
            .where((x) => x.id == m.providerConnectionId)
            .firstOrNull;
        if (p != null &&
            p.kind != ProviderKind.comfyUi &&
            p.kind != ProviderKind.anticManagedRuntime) {
          return (provider: p, model: m);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<
    ({
      String finalText,
      String originalText,
      String detectedLang,
      String debugNote,
      bool uncertain,
    })
  >
  _runPostTranscriptionReview({
    required String rawText,
    required double? confidence,
    required String? sttLanguageHint,
    required String engineName,
    List<String> recentContextLines = const [],
  }) async {
    final detected = SpeechLanguageDetector.detect(
      rawText,
      languageHint: sttLanguageHint ?? state.settings.sttLanguage,
    );
    final llm = await _resolveCorrectionLlm();
    const corrector = PostTranscriptionAiCorrector();
    final reviewed = await corrector.correctIfNeeded(
      rawTranscript: rawText,
      confidence: confidence,
      detectedLocale: detected,
      recentContextLines: recentContextLines,
      gateway: llm == null ? null : ref.read(modelProviderGatewayProvider),
      llmProvider: llm?.provider,
      llmModel: llm?.model,
      enableAiCorrection:
          state.routingConfig.enablePostTranscriptionAiCorrection,
    );
    final noteParts = <String>[
      engineName,
      detected.label,
      if (reviewed.wasCorrected) 'AI corrected',
      if (reviewed.uncertain) 'uncertain',
    ];
    return (
      finalText: reviewed.correctedText,
      originalText: reviewed.originalText,
      detectedLang: detected.localeTag,
      debugNote: noteParts.join(' · '),
      uncertain: reviewed.uncertain,
    );
  }

  Future<String?> stopAndTranscribe({
    List<String> recentContextLines = const [],
  }) async {
    if (!state.isRecording) return null;
    _stopInterimSttPolling();

    // If real-time streaming STT was active, finalize and run post-utterance check.
    if (_liveStt.isActive) {
      await _liveStt.stop();
      final rawText = _composeLiveText();
      _finalChunks.clear();
      _currentPartial = '';
      if (!ref.mounted) return rawText;
      final reviewed = await _runPostTranscriptionReview(
        rawText: rawText,
        confidence: null,
        sttLanguageHint: state.detectedSttLanguage,
        engineName: state.defaultSttConnection?.name ?? 'Live STT',
        recentContextLines: recentContextLines,
      );
      if (!ref.mounted) return reviewed.finalText;
      state = state.copyWith(
        isRecording: false,
        isTranscribing: false,
        liveTranscript: '',
        detectedSttLanguage: reviewed.detectedLang,
        audioLevels: const [],
        lastTranscription: reviewed.finalText,
        lastOriginalTranscription: reviewed.originalText,
        lastSttDebugNote: reviewed.debugNote,
        lastError: () => null,
      );
      return reviewed.finalText;
    }

    state = state.copyWith(isRecording: false, isTranscribing: true);
    try {
      _ownsRecording = false;
      final bytes = await _mic.stopRecording();
      if (bytes.isEmpty) {
        if (ref.mounted) {
          state = state.copyWith(
            isTranscribing: false,
            audioLevels: const [],
            lastError: () =>
                _mic.lastCaptureError ??
                'No audio was captured from the microphone. Check your microphone input in Workspace → Voice & Speech.',
          );
        }
        return null;
      }
      final result = await _transcribeAudioBytes(
        bytes,
        recentContextLines: recentContextLines,
      );
      if (ref.mounted &&
          (result == null || result.trim().isEmpty) &&
          state.lastError == null) {
        state = state.copyWith(
          lastError: () =>
              'No speech was detected in your recording. Speak clearly or select a different microphone in Workspace → Voice & Speech.',
        );
      }
      return result;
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

  Future<String?> _transcribeAudioBytes(
    Uint8List bytes, {
    List<String> recentContextLines = const [],
  }) async {
    try {
      // Rank STT engines adaptively (single active engine per pass; never
      // runs multiple STT engines simultaneously).
      final hintLocale = SpeechLanguageDetector.detect(
        '',
        languageHint: state.detectedSttLanguage.isNotEmpty
            ? state.detectedSttLanguage
            : state.settings.sttLanguage,
      );
      final candidates = AdaptiveSpeechRouter.rankCandidates(
        connections: state.connections,
        detectedLocale: hintLocale,
        forTts: false,
        manualOverrideConnectionId: state.settings.defaultSttConnectionId,
        preference: state.routingConfig.routingPreference,
      );
      if (candidates.isEmpty) {
        if (ref.mounted) {
          state = state.copyWith(
            isTranscribing: false,
            audioLevels: const [],
            lastError: () =>
                'No STT provider enabled. Install Whisper Large V3 / SeamlessM4T v2 or enable a cloud provider in Voice & Speech.',
          );
        }
        return null;
      }

      final cancel = CancelToken();
      _sttCancel = cancel;
      final estAudioSec = ((bytes.length - 44).clamp(0, 1 << 30)) / 32000.0;

      AnticSttResult? primaryRes;
      SpeechProviderConnection? usedConn;
      int usedIndex = -1;
      String? lastErr;

      for (var i = 0; i < candidates.length; i++) {
        if (cancel.isCancelled || !ref.mounted) break;
        final cand = candidates[i];
        final conn = cand.connection;
        if (ref.mounted) {
          state = state.copyWith(
            activeSttMeta: () => ActiveSttTranscriptionMeta(
              providerName: conn.name,
              providerKind: conn.kind,
              brandId: SpeechCatalog.brandIdForKind(conn.kind),
              modelName: cand.modelName,
              languageCode: state.settings.sttAutoDetect
                  ? ''
                  : state.settings.sttLanguage,
              wasFallback: i > 0,
            ),
          );
        }
        try {
          final eff = await _resolveSpeechConnection(conn);
          await _ensureManagedSpeechRuntime(conn, isProxied: eff.proxied);
          final sw = Stopwatch()..start();
          final res = await _gateway.transcribe(
            connection: eff.connection,
            proxyHeaders: eff.headers,
            cancelToken: cancel,
            request: AnticSttRequest(
              audioBytes: bytes,
              language: state.settings.sttLanguage,
              autoDetectLanguage: state.settings.sttAutoDetect,
            ),
          );
          sw.stop();
          _recordSttUsage(conn, res, estAudioSec, sw.elapsedMilliseconds);
          primaryRes = res;
          usedConn = conn;
          usedIndex = i;
          break;
        } catch (e) {
          if (cancel.isCancelled) rethrow;
          lastErr =
              '${conn.name}: ${e.toString().replaceFirst('Exception: ', '')}';
        }
      }

      if (primaryRes == null || usedConn == null) {
        if (ref.mounted) {
          state = state.copyWith(
            isTranscribing: false,
            audioLevels: const [],
            lastError: () => lastErr ?? 'Speech transcription failed.',
          );
        }
        return null;
      }

      // Single post-utterance AI analysis & contextual correction (Req 11).
      var reviewed = await _runPostTranscriptionReview(
        rawText: primaryRes.text,
        confidence: primaryRes.confidence,
        sttLanguageHint: primaryRes.detectedLanguage,
        engineName: usedConn.name,
        recentContextLines: recentContextLines,
      );

      // If still uncertain and another suitable STT engine is available, retry
      // ONCE with the next best engine (re-ranked using the detected dialect!).
      if (reviewed.uncertain && !cancel.isCancelled && ref.mounted) {
        final detected = SpeechLanguageDetector.detect(
          primaryRes.text,
          languageHint: primaryRes.detectedLanguage ?? state.settings.sttLanguage,
        );
        final retryCandidates = AdaptiveSpeechRouter.rankCandidates(
          connections: state.connections,
          detectedLocale: detected,
          forTts: false,
          preference: state.routingConfig.routingPreference,
          excludeIds: {usedConn.id},
        );
        if (retryCandidates.isNotEmpty) {
          final fallbackConn = retryCandidates.first.connection;
          try {
            final eff2 = await _resolveSpeechConnection(fallbackConn);
            await _ensureManagedSpeechRuntime(
              fallbackConn,
              isProxied: eff2.proxied,
            );
            final sw2 = Stopwatch()..start();
            final retryRes = await _gateway.transcribe(
              connection: eff2.connection,
              proxyHeaders: eff2.headers,
              cancelToken: cancel,
              request: AnticSttRequest(
                audioBytes: bytes,
                language: detected.localeTag,
                autoDetectLanguage: state.settings.sttAutoDetect,
              ),
            );
            sw2.stop();
            _recordSttUsage(
              fallbackConn,
              retryRes,
              estAudioSec,
              sw2.elapsedMilliseconds,
            );
            if (retryRes.text.trim().isNotEmpty) {
              final retryReview = await _runPostTranscriptionReview(
                rawText: retryRes.text,
                confidence: retryRes.confidence,
                sttLanguageHint: retryRes.detectedLanguage,
                engineName:
                    '${fallbackConn.name} (retry after ${usedConn.name})',
                recentContextLines: recentContextLines,
              );
              // Prefer retry if it's more confident or less uncertain.
              if (!retryReview.uncertain ||
                  (retryRes.confidence ?? 0) > (primaryRes.confidence ?? 0)) {
                reviewed = (
                  finalText: retryReview.finalText,
                  originalText: primaryRes.text.trim(),
                  detectedLang: retryReview.detectedLang,
                  debugNote: retryReview.debugNote,
                  uncertain: retryReview.uncertain,
                );
              }
            }
          } catch (_) {
            // Keep primary reviewed result safely if fallback retry fails.
          }
        }
      }

      if (!ref.mounted) return reviewed.finalText;
      final reportedModel =
          primaryRes.providerMetadata['model']?.toString().trim() ?? '';
      final reportedDevice =
          primaryRes.providerMetadata['device']?.toString().trim() ?? '';
      final finalSttMeta = ActiveSttTranscriptionMeta(
        providerName: usedConn.name,
        providerKind: usedConn.kind,
        brandId: SpeechCatalog.brandIdForKind(usedConn.kind),
        modelName: reportedModel.isNotEmpty
            ? reportedModel
            : AdaptiveSpeechRouter.defaultModelNameFor(usedConn, forTts: false),
        languageCode: reviewed.detectedLang,
        device: reportedDevice,
        wasFallback: usedIndex > 0,
        wasAiCorrected: reviewed.debugNote.contains('AI corrected'),
      );
      state = state.copyWith(
        isTranscribing: false,
        liveTranscript: '',
        detectedSttLanguage: reviewed.detectedLang,
        audioLevels: const [],
        activeSttMeta: () => finalSttMeta,
        lastTranscription: reviewed.finalText,
        lastOriginalTranscription: reviewed.originalText,
        lastSttDebugNote: usedIndex > 0
            ? '${reviewed.debugNote} · fallback'
            : reviewed.debugNote,
        lastError: () => null,
      );
      return reviewed.finalText;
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

  void _recordSttUsage(
    SpeechProviderConnection conn,
    AnticSttResult res,
    double estAudioSec,
    int durationMs,
  ) {
    final reportedCost =
        (res.providerMetadata['providerReportedCostUsd'] as num?)?.toDouble();
    unawaited(
      ref
          .read(aiUsageServiceProvider)
          .recordSpeechUsage(
            workspaceId: workspaceId,
            providerId: conn.id,
            providerName: conn.name,
            providerKind: conn.kind.wireName,
            endpointUrl: conn.endpointUrl,
            isLocalKind: conn.kind.isLocal,
            isTts: false,
            modelHint: res.providerMetadata['model']?.toString() ?? '',
            audioSeconds: estAudioSec,
            providerReportedCostUsd: reportedCost,
            durationMs: durationMs,
          )
          .then((_) {
            if (ref.mounted) {
              ref.read(usageRefreshTickProvider.notifier).bump();
            }
          })
          .catchError((_) {}),
    );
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
