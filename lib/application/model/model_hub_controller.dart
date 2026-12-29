import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/agent/agent_types.dart';
import '../../domain/media/media_generation.dart';
import '../../domain/model/canonical_model.dart';
import '../../domain/model/inference_compatibility.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_blob_store.dart';
import '../../domain/model/model_capabilities.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';
import '../../domain/model/model_specification.dart';
import '../../domain/model/model_types.dart';
import '../../domain/model/universal_connector.dart';
import '../../domain/platform/native_file_picker.dart';
import '../../domain/playground/playground_tools.dart';
import '../../domain/runtime/host_runtime_suite.dart';
import '../../domain/runtime/managed_runtime.dart';
import '../../domain/runtime/model_compatibility_registry.dart';
import '../../domain/usage/usage_entities.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/workspace.dart';
import '../../infrastructure/media/comfyui_adapter.dart';
import '../../infrastructure/model/attachment_processor.dart';
import '../../infrastructure/model/model_acquisition_service.dart';
import '../../infrastructure/model/model_provider_gateway.dart';
import '../../infrastructure/playground/playground_tool_executor.dart';
import '../agent/studio_controller.dart';
import '../app_prefs_provider.dart';
import '../chat/antic_platform_tools.dart';
import '../chat/chat_title_generator.dart';
import '../chat/context_compactor.dart';
import '../chat/runtime_prompt_builder.dart';
import '../chat/slash_command_expander.dart';
import '../providers.dart';
import '../server/host_execution_client.dart';
import '../server/host_panel_sync_controller.dart';
import '../server/local_host_controller.dart';
import '../server/remote_proxy_resolver.dart';
import '../server/workspace_sync_bus.dart';
import '../speech/workspace_speech_controller.dart';
import '../usage/ai_usage_service.dart';
import '../workspace/opened_workspace.dart';
import '../workspace/workspace_list_controller.dart';

/// Image-generation parameters supplied from Model Playground chat controls
/// when an image-generation model is active.
class PlaygroundImageParams {
  const PlaygroundImageParams({
    this.negativePrompt = '',
    this.width = 1024,
    this.height = 1024,
    this.steps = 8,
    this.cfgScale = 0.0,
    this.seed,
    this.batchSize = 1,
    this.denoiseStrength = 0.75,
    this.supportsNegativePrompt = true,
  });

  final String negativePrompt;
  final int width;
  final int height;
  final int steps;
  final double cfgScale;
  final int? seed;
  final int batchSize;
  final double denoiseStrength;
  final bool supportsNegativePrompt;
}

/// A follow-up user message queued while a model is currently working in a
/// Playground conversation. Automatically sends after the current turn finishes,
/// or immediately if the user clicks Steer (`->`).
class QueuedPlaygroundMessage {
  const QueuedPlaygroundMessage({
    required this.id,
    required this.conversationId,
    required this.prompt,
    required this.model,
    required this.systemPrompt,
    required this.temperature,
    required this.topP,
    required this.maxTokens,
    this.reasoningEffort = '',
    this.attachments = const [],
    this.mode = PlaygroundMode.agentic,
    this.workspaceRootPath = '',
    this.imageParams,
    required this.createdAt,
  });

  final String id;
  final String conversationId;
  final String prompt;
  final WorkspaceModel model;
  final String systemPrompt;
  final double temperature;
  final double topP;
  final int maxTokens;
  final String reasoningEffort;
  final List<PlaygroundAttachment> attachments;
  final PlaygroundMode mode;
  final String workspaceRootPath;
  final PlaygroundImageParams? imageParams;
  final DateTime createdAt;

  QueuedPlaygroundMessage copyWith({String? prompt}) => QueuedPlaygroundMessage(
    id: id,
    conversationId: conversationId,
    prompt: prompt ?? this.prompt,
    model: model,
    systemPrompt: systemPrompt,
    temperature: temperature,
    topP: topP,
    maxTokens: maxTokens,
    reasoningEffort: reasoningEffort,
    attachments: attachments,
    mode: mode,
    workspaceRootPath: workspaceRootPath,
    imageParams: imageParams,
    createdAt: createdAt,
  );
}

class ModelHubState {
  const ModelHubState({
    required this.workspaceId,
    this.providers = const [],
    this.models = const [],
    this.downloads = const [],
    this.playgroundConversations = const [],
    this.activePlaygroundConvId,
    this.activePlaygroundMessages = const [],
    this.sendingPlaygroundConvIds = const {},
    this.unreadPlaygroundConvIds = const {},
    this.streamingTextByConv = const {},
    this.streamingReasoningByConv = const {},
    this.streamingMediaStatusByConv = const {},
    this.streamingMediaPartialByConv = const {},
    this.thinkingStartedAtByConv = const {},
    this.liveToolTimelineByConv = const {},
    this.queuedMessagesByConv = const {},
    this.playgroundError,
    this.pendingInferenceConfigModelId,
    this.toolPolicy = const PlaygroundToolPermissionPolicy(),
    this.pendingApproval,
    this.generatedMedia = const [],
    this.mediaProgress,
    this.isGeneratingMedia = false,
    this.mediaError,
    this.isLoading = true,
  });

  final String workspaceId;
  final List<ProviderConnection> providers;
  final List<WorkspaceModel> models;
  final List<ModelDownloadTask> downloads;
  final List<ModelPlaygroundConversation> playgroundConversations;
  final String? activePlaygroundConvId;
  final List<ModelPlaygroundMessage> activePlaygroundMessages;
  final Set<String> sendingPlaygroundConvIds;
  final Set<String> unreadPlaygroundConvIds;
  final Map<String, String> streamingTextByConv;
  final Map<String, String> streamingReasoningByConv;
  final Map<String, String> streamingMediaStatusByConv;
  final Map<String, String> streamingMediaPartialByConv;
  final Map<String, DateTime> thinkingStartedAtByConv;
  final Map<String, List<PlaygroundToolExecutionRecord>> liveToolTimelineByConv;
  final Map<String, List<QueuedPlaygroundMessage>> queuedMessagesByConv;
  final String? playgroundError;
  final String? pendingInferenceConfigModelId;
  final PlaygroundToolPermissionPolicy toolPolicy;
  final ToolApprovalRequest? pendingApproval;
  final List<GeneratedMediaItem> generatedMedia;
  final MediaGenerationProgress? mediaProgress;
  final bool isGeneratingMedia;
  final String? mediaError;
  final bool isLoading;

  bool get isSendingPlayground =>
      activePlaygroundConvId != null &&
      sendingPlaygroundConvIds.contains(activePlaygroundConvId);

  String get streamingPlaygroundText => activePlaygroundConvId == null
      ? ''
      : (streamingTextByConv[activePlaygroundConvId] ?? '');

  String get streamingPlaygroundReasoning => activePlaygroundConvId == null
      ? ''
      : (streamingReasoningByConv[activePlaygroundConvId] ?? '');

  String? get streamingMediaStatus => activePlaygroundConvId == null
      ? null
      : streamingMediaStatusByConv[activePlaygroundConvId];

  String? get streamingMediaPartialBase64 => activePlaygroundConvId == null
      ? null
      : streamingMediaPartialByConv[activePlaygroundConvId];

  DateTime? get activeThinkingStartedAt => activePlaygroundConvId == null
      ? null
      : thinkingStartedAtByConv[activePlaygroundConvId];

  List<PlaygroundToolExecutionRecord> get liveToolTimeline =>
      activePlaygroundConvId == null
      ? const []
      : (liveToolTimelineByConv[activePlaygroundConvId] ?? const []);

  List<QueuedPlaygroundMessage> get activeQueuedMessages =>
      activePlaygroundConvId == null
      ? const []
      : (queuedMessagesByConv[activePlaygroundConvId] ?? const []);

  ModelHubState copyWith({
    List<ProviderConnection>? providers,
    List<WorkspaceModel>? models,
    List<ModelDownloadTask>? downloads,
    List<ModelPlaygroundConversation>? playgroundConversations,
    String? Function()? activePlaygroundConvId,
    List<ModelPlaygroundMessage>? activePlaygroundMessages,
    Set<String>? sendingPlaygroundConvIds,
    Set<String>? unreadPlaygroundConvIds,
    Map<String, String>? streamingTextByConv,
    Map<String, String>? streamingReasoningByConv,
    Map<String, String>? streamingMediaStatusByConv,
    Map<String, String>? streamingMediaPartialByConv,
    Map<String, DateTime>? thinkingStartedAtByConv,
    Map<String, List<PlaygroundToolExecutionRecord>>? liveToolTimelineByConv,
    Map<String, List<QueuedPlaygroundMessage>>? queuedMessagesByConv,
    String? Function()? playgroundError,
    String? Function()? pendingInferenceConfigModelId,
    PlaygroundToolPermissionPolicy? toolPolicy,
    ToolApprovalRequest? Function()? pendingApproval,
    List<GeneratedMediaItem>? generatedMedia,
    MediaGenerationProgress? Function()? mediaProgress,
    bool? isGeneratingMedia,
    String? Function()? mediaError,
    bool? isLoading,
  }) => ModelHubState(
    workspaceId: workspaceId,
    providers: providers ?? this.providers,
    models: models ?? this.models,
    downloads: downloads ?? this.downloads,
    playgroundConversations:
        playgroundConversations ?? this.playgroundConversations,
    activePlaygroundConvId: activePlaygroundConvId != null
        ? activePlaygroundConvId()
        : this.activePlaygroundConvId,
    activePlaygroundMessages:
        activePlaygroundMessages ?? this.activePlaygroundMessages,
    sendingPlaygroundConvIds:
        sendingPlaygroundConvIds ?? this.sendingPlaygroundConvIds,
    unreadPlaygroundConvIds:
        unreadPlaygroundConvIds ?? this.unreadPlaygroundConvIds,
    streamingTextByConv: streamingTextByConv ?? this.streamingTextByConv,
    streamingReasoningByConv:
        streamingReasoningByConv ?? this.streamingReasoningByConv,
    streamingMediaStatusByConv:
        streamingMediaStatusByConv ?? this.streamingMediaStatusByConv,
    streamingMediaPartialByConv:
        streamingMediaPartialByConv ?? this.streamingMediaPartialByConv,
    thinkingStartedAtByConv:
        thinkingStartedAtByConv ?? this.thinkingStartedAtByConv,
    liveToolTimelineByConv:
        liveToolTimelineByConv ?? this.liveToolTimelineByConv,
    queuedMessagesByConv: queuedMessagesByConv ?? this.queuedMessagesByConv,
    playgroundError: playgroundError != null
        ? playgroundError()
        : this.playgroundError,
    pendingInferenceConfigModelId: pendingInferenceConfigModelId != null
        ? pendingInferenceConfigModelId()
        : this.pendingInferenceConfigModelId,
    toolPolicy: toolPolicy ?? this.toolPolicy,
    pendingApproval: pendingApproval != null
        ? pendingApproval()
        : this.pendingApproval,
    generatedMedia: generatedMedia ?? this.generatedMedia,
    mediaProgress: mediaProgress != null ? mediaProgress() : this.mediaProgress,
    isGeneratingMedia: isGeneratingMedia ?? this.isGeneratingMedia,
    mediaError: mediaError != null ? mediaError() : this.mediaError,
    isLoading: isLoading ?? this.isLoading,
  );
}

/// Workspace-scoped controller for Model Hub, Provider Connections,
/// Model Downloads, and Model Playground (strictly separate from Agent Studio).
class ModelHubController extends Notifier<ModelHubState> {
  ModelHubController(this.workspaceId);

  final String workspaceId;
  static const _uuid = Uuid();
  static const int _maxConcurrentDownloads = 5;
  final Set<String> _activeDownloadIds = {};
  final Map<String, String> _activeSubDownloadIds = {};
  final Set<String> _pausedRepoTaskIds = {};
  final Set<String> _cancelledRepoTaskIds = {};
  final List<Future<void> Function()> _downloadQueue = [];
  final Map<String, CancelToken> _playgroundCancels = {};
  final Set<String> _steeringConvIds = {};
  final Set<String> _activeAgenticConvs = {};
  final Map<String, List<String>> _pendingSteersByConv = {};
  CancelToken? _mediaCancel;
  final Map<String, CancelToken> _activeInferenceTests = {};
  static const String _downloadsPrefKey = 'model_downloads_v1';
  static const String _activePlaygroundConvsPrefKey = 'playground_active_convs';
  bool _downloadsRestored = false;
  DateTime _lastDownloadsPersistAt = DateTime.fromMillisecondsSinceEpoch(0);
  StreamSubscription<String>? _remoteSyncSub;

  Future<ResolvedProxyEndpoint> _resolveProxyEndpoint(
    String rawEndpoint, {
    ProviderKind? kind,
  }) async {
    Workspace? ws;
    try {
      ws = await ref.read(workspaceRepositoryProvider).findById(workspaceId);
    } catch (_) {}
    var origin = '';
    if (ws != null && ws.location.trim().isNotEmpty) {
      try {
        origin = parseServerAddress(ws.location).origin;
      } catch (_) {}
    }
    var token = '';
    var preferLocal = false;
    var customRemoteOrigin = '';
    try {
      final prefsStore = ref.read(appPrefsStoreProvider);
      final isRemoteWs = ws != null && ws.isRemote;
      preferLocal = await RemoteProxyResolver.preferLocalDeviceRuntime(
        prefsStore: prefsStore,
        workspaceId: workspaceId,
        isRemoteWorkspace: isRemoteWs,
      );
      if (!isRemoteWs && !preferLocal) {
        final custom = await RemoteProxyResolver.readCustomRemoteHost(
          prefsStore: prefsStore,
          workspaceId: workspaceId,
        );
        customRemoteOrigin = custom.origin;
        token = custom.token.isNotEmpty
            ? custom.token
            : await RemoteProxyResolver.resolveAuthToken(
                prefsStore: prefsStore,
                workspace: ws,
                serverOrigin: customRemoteOrigin,
              );
      } else {
        token = await RemoteProxyResolver.resolveAuthToken(
          prefsStore: prefsStore,
          workspace: ws,
          serverOrigin: origin,
        );
      }
    } catch (_) {}
    return RemoteProxyResolver.resolveUrl(
      rawEndpoint,
      kind: kind,
      workspace: ws,
      authToken: token,
      preferLocalDevice: preferLocal,
      customRemoteOrigin: customRemoteOrigin,
    );
  }

  /// Ensures the connected Host server's Managed Diffusers GPU runtime is
  /// running and returns its proxy URL, auth headers, and Host media directory.
  Future<({String proxyBaseUrl, Map<String, String> headers, String mediaDir})?>
  _prepareRemoteDiffusersHost(String rawEndpoint) async {
    final resolved = await _resolveProxyEndpoint(
      rawEndpoint,
      kind: ProviderKind.anticManagedRuntime,
    );
    if (!resolved.proxied) return null;
    final proxyBase = resolved.endpointUrl;
    final idx = proxyBase.indexOf('/api/v1/proxy/');
    if (idx <= 0) return null;
    final origin = proxyBase.substring(0, idx);
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(minutes: 5),
      ),
    );
    final res = await dio.post<Map<String, dynamic>>(
      '$origin/api/v1/runtime/diffusers/ensure',
      data: {'workspaceId': workspaceId},
      options: Options(headers: resolved.headers),
    );
    final mediaDir = res.data?['mediaDir']?.toString().trim() ?? '';
    return (
      proxyBaseUrl: proxyBase,
      headers: resolved.headers,
      mediaDir: mediaDir,
    );
  }

  void _persistActivePlaygroundConvs(Set<String> localSendingIds) {
    try {
      final agentRepo = ref.read(agentRepositoryProvider);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final payload = <String, int>{
        for (final id in localSendingIds)
          id:
              state.thinkingStartedAtByConv[id]?.millisecondsSinceEpoch ??
              nowMs,
      };
      unawaited(
        agentRepo
            .writeStudioPref(
              workspaceId,
              _activePlaygroundConvsPrefKey,
              jsonEncode(payload),
            )
            .catchError((_) {}),
      );
    } catch (_) {}
  }

  void _persistDownloads({bool force = false}) {
    if (!ref.mounted) return;
    final now = DateTime.now();
    if (!force &&
        now.difference(_lastDownloadsPersistAt).inMilliseconds < 1500) {
      return;
    }
    _lastDownloadsPersistAt = now;
    final toSave = state.downloads
        .where((t) => t.status != DownloadStatus.completed)
        .map((t) => t.toJson())
        .toList(growable: false);
    try {
      final agentRepo = ref.read(agentRepositoryProvider);
      unawaited(
        agentRepo
            .writeStudioPref(workspaceId, _downloadsPrefKey, jsonEncode(toSave))
            .catchError((_) {}),
      );
    } catch (_) {}
  }

  void _enqueueDownload(String taskId, Future<void> Function() run) {
    Future<void> wrapped() async {
      _activeDownloadIds.add(taskId);
      try {
        await run();
      } finally {
        _activeDownloadIds.remove(taskId);
        if (_downloadQueue.isNotEmpty &&
            _activeDownloadIds.length < _maxConcurrentDownloads) {
          final next = _downloadQueue.removeAt(0);
          unawaited(next());
        }
      }
    }

    if (_activeDownloadIds.length < _maxConcurrentDownloads) {
      unawaited(wrapped());
    } else {
      _downloadQueue.add(wrapped);
    }
  }

  ModelRepository get _repo => ref.read(modelRepositoryProvider);
  ModelAcquisitionService get _acq => ref.read(modelAcquisitionServiceProvider);
  ModelProviderGateway get _gateway => ref.read(modelProviderGatewayProvider);
  StreamSubscription<LiveAgentStreamSnapshot>? _remoteStreamDeltaSub;
  final Map<String, DateTime> _lastPlaygroundRelayAt = {};
  bool _coldBootHealed = false;

  @override
  ModelHubState build() {
    _remoteSyncSub = WorkspaceSyncBus.instance.remoteAppliedStream.listen((wsId) {
      if (!ref.mounted || wsId != workspaceId) return;
      unawaited(_load(fromRemoteSync: true));
    });
    _remoteStreamDeltaSub =
        WorkspaceSyncBus.instance.remoteStreamDeltaStream.listen((snap) {
      if (!ref.mounted ||
          snap.workspaceId != workspaceId ||
          snap.agentId != '__playground__') {
        return;
      }
      if (_playgroundCancels.containsKey(snap.conversationId)) return;
      if (snap.done) {
        _clearConvStreamState(
          snap.conversationId,
          playgroundError: () => null,
        );
        unawaited(_load(fromRemoteSync: true));
      } else {
        final parsedTools = snap.tools == null
            ? null
            : [
                for (final t in snap.tools!)
                  PlaygroundToolExecutionRecord.fromJson(t),
              ];
        _setConvStreamState(
          snap.conversationId,
          text: snap.text,
          reasoning: snap.reasoning,
          tools: parsedTools,
          sending: true,
          startedAt: DateTime.fromMillisecondsSinceEpoch(snap.startedAtMs),
          relayToPeers: false,
        );
        if (state.playgroundError != null) {
          state = state.copyWith(playgroundError: () => null);
        }
      }
    });
    ref.onDispose(() {
      unawaited(_remoteSyncSub?.cancel());
      unawaited(_remoteStreamDeltaSub?.cancel());
      for (final t in _pendingConvStreamTimers.values) {
        t.cancel();
      }
      _pendingConvStreamTimers.clear();
      _pendingConvStreamBuffers.clear();
      for (final tok in _playgroundCancels.values) {
        tok.cancel('Controller disposed');
      }
      _playgroundCancels.clear();
      _mediaCancel?.cancel('Controller disposed');
      for (final tok in _activeInferenceTests.values) {
        tok.cancel('Controller disposed');
      }
      _activeInferenceTests.clear();
    });
    Future.microtask(_load);
    return ModelHubState(workspaceId: workspaceId);
  }

  Future<void> _load({bool fromRemoteSync = false}) async {
    var providers = await _repo.listProviders(workspaceId);
    var models = await _repo.listModels(workspaceId);

    // Only heal stale in-progress testing/loading statuses ONCE on local cold
    // boot (never on remote sync pulls, which would corrupt another device's
    // live inference test), and suppress WorkspaceSyncBus to prevent echo pushes.
    final shouldHealColdBoot = !_coldBootHealed && !fromRemoteSync;
    if (shouldHealColdBoot) _coldBootHealed = true;
    var healed = false;
    await WorkspaceSyncBus.instance.runSuppressed(workspaceId, () async {
      for (final m in models) {
        if (shouldHealColdBoot &&
            (m.inferenceStatus == InferenceConfigStatus.testing ||
                m.inferenceStatus == InferenceConfigStatus.loading) &&
            !_activeInferenceTests.containsKey(m.id)) {
          await _repo.saveModel(
            m.copyWith(
              inferenceStatus: InferenceConfigStatus.configurationRequired,
              inferenceNotes:
                  'Previous inference test was interrupted. Click Test Inference to retry.',
            ),
          );
          healed = true;
          continue;
        }
        if (m.format == ModelFormat.ollamaBlob &&
            m.source == ModelAcquisitionSource.ollamaLibrary &&
            m.providerConnectionId == null) {
          final ep = _extractOllamaEndpoint(m.localPath);
          final conn = await _ensureOllamaConnection(ep, existing: providers);
          final resolvedEp = await _resolveProxyEndpoint(
            ep,
            kind: ProviderKind.ollama,
          );
          final info = await _acq.fetchOllamaInstalledModelInfo(
            resolvedEp.endpointUrl,
            m.modelIdentifier,
            headers: resolvedEp.headers,
          );
          final realSize =
              info.sizeBytes ??
              ((m.sizeBytes != null && m.sizeBytes! >= 100 * 1024)
                  ? m.sizeBytes
                  : null);
          await _repo.saveModel(
            m.copyWith(
              providerConnectionId: () => conn.id,
              sizeBytes: realSize,
              quantization: info.quantization.isNotEmpty
                  ? info.quantization
                  : m.quantization,
              architecture: info.architecture.isNotEmpty
                  ? info.architecture
                  : m.architecture,
              parameterCount: info.parameterCount.isNotEmpty
                  ? info.parameterCount
                  : m.parameterCount,
              metadataVerified: info.sizeBytes != null || m.metadataVerified,
              inferenceStatus: m.inferenceStatus == InferenceConfigStatus.ready
                  ? InferenceConfigStatus.ready
                  : InferenceConfigStatus.configurationRequired,
              inferenceNotes:
                  'Ollama runtime preselected at $ep. Run Test Inference to verify readiness.',
              validationNotes:
                  'Acquired via Ollama Library; linked to Ollama runtime at $ep.',
            ),
          );
          healed = true;
        }
      }
    });
    if (healed) {
      providers = await _repo.listProviders(workspaceId);
      models = await _repo.listModels(workspaceId);
    }

    final convs = await _repo.listPlaygroundConversations(workspaceId);
    final media = await _repo.listGeneratedMedia(workspaceId);
    PlaygroundToolPermissionPolicy policy = state.toolPolicy;
    try {
      final rawPolicy = await ref
          .read(agentRepositoryProvider)
          .readStudioPref(workspaceId, 'playground_tool_policy');
      policy = PlaygroundToolPermissionPolicy.decode(rawPolicy);
    } catch (_) {}
    List<ModelDownloadTask> restoredDownloads = state.downloads;
    if (!_downloadsRestored) {
      _downloadsRestored = true;
      try {
        final rawDl = await ref
            .read(agentRepositoryProvider)
            .readStudioPref(workspaceId, _downloadsPrefKey);
        if (rawDl != null && rawDl.trim().isNotEmpty) {
          final decoded = jsonDecode(rawDl);
          if (decoded is List) {
            final loaded = <ModelDownloadTask>[];
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                var t = ModelDownloadTask.tryFromJson(item);
                if (t == null) continue;
                if (t.status == DownloadStatus.completed) continue;
                if (t.status.isActive) {
                  t = t.copyWith(
                    status: DownloadStatus.paused,
                    speedBytesPerSec: 0,
                    etaSeconds: () => null,
                    canResume: true,
                    statusDetail: 'Interrupted when ANTIC closed — click Resume to continue.',
                  );
                }
                loaded.add(t);
              }
            }
            if (loaded.isNotEmpty) {
              final seenKeys = <String>{
                for (final d in state.downloads)
                  (d.repoId.isNotEmpty ? d.repoId : d.downloadUrl)
                      .toLowerCase(),
              };
              final deduped = <ModelDownloadTask>[];
              for (final l in loaded) {
                final k = (l.repoId.isNotEmpty ? l.repoId : l.downloadUrl)
                    .toLowerCase();
                if (k.isNotEmpty && !seenKeys.add(k)) continue;
                deduped.add(l);
              }
              restoredDownloads = [...state.downloads, ...deduped];
            }
          }
        }
      } catch (_) {}
    }
    if (!ref.mounted) return;
    final activeStillExists =
        state.activePlaygroundConvId != null &&
        convs.any((c) => c.id == state.activePlaygroundConvId);
    final activeId = activeStillExists
        ? state.activePlaygroundConvId
        : convs.firstOrNull?.id;
    final msgs = activeId == null
        ? const <ModelPlaygroundMessage>[]
        : await _repo.listPlaygroundMessages(activeId);
    final remoteSending = <String>{};
    final remoteStartedAt = <String, DateTime>{};
    try {
      final rawActive = await ref
          .read(agentRepositoryProvider)
          .readStudioPref(workspaceId, _activePlaygroundConvsPrefKey);
      if (rawActive != null && rawActive.trim().isNotEmpty) {
        final decoded = jsonDecode(rawActive);
        final parsedEntries = <String, int?>{};
        if (decoded is Map) {
          for (final e in decoded.entries) {
            final cid = e.key.toString();
            final ms = (e.value as num?)?.toInt();
            parsedEntries[cid] = ms;
          }
        } else if (decoded is List) {
          for (final e in decoded) {
            parsedEntries[e.toString()] = null;
          }
        }
        if (parsedEntries.isNotEmpty) {
          var hadStale = false;
          for (final entry in parsedEntries.entries) {
            final cid = entry.key;
            final ms = entry.value;
            if (_playgroundCancels.containsKey(cid)) {
              remoteSending.add(cid);
              if (ms != null && ms > 0) {
                remoteStartedAt[cid] = DateTime.fromMillisecondsSinceEpoch(ms);
              }
              continue;
            }
            final cMsgs = cid == activeId
                ? msgs
                : await _repo.listPlaygroundMessages(cid);
            if (!shouldHealColdBoot &&
                cMsgs.isNotEmpty &&
                cMsgs.last.role == 'user') {
              remoteSending.add(cid);
              if (ms != null && ms > 0) {
                remoteStartedAt[cid] = DateTime.fromMillisecondsSinceEpoch(ms);
              }
            } else {
              hadStale = true;
            }
          }
          if (hadStale) {
            final cleanPayload = <String, int>{
              for (final cid in remoteSending)
                cid:
                    remoteStartedAt[cid]?.millisecondsSinceEpoch ??
                    state.thinkingStartedAtByConv[cid]?.millisecondsSinceEpoch ??
                    DateTime.now().millisecondsSinceEpoch,
            };
            await WorkspaceSyncBus.instance.runSuppressed(workspaceId, () async {
              await ref
                  .read(agentRepositoryProvider)
                  .writeStudioPref(
                    workspaceId,
                    _activePlaygroundConvsPrefKey,
                    jsonEncode(cleanPayload),
                  );
            });
          }
        }
      }
    } catch (_) {}
    final mergedSending = <String>{
      ..._playgroundCancels.keys,
      ...remoteSending,
    };
    final mergedStartedAt = <String, DateTime>{
      for (final e in state.thinkingStartedAtByConv.entries)
        if (mergedSending.contains(e.key)) e.key: e.value,
      ...remoteStartedAt,
    };
    if (!ref.mounted) return;
    state = state.copyWith(
      providers: providers,
      models: models,
      downloads: restoredDownloads,
      playgroundConversations: convs,
      activePlaygroundConvId: () => activeId,
      activePlaygroundMessages: msgs,
      sendingPlaygroundConvIds: mergedSending,
      thinkingStartedAtByConv: mergedStartedAt,
      generatedMedia: media,
      toolPolicy: policy,
      isLoading: false,
    );
  }

  // ── Provider Connections ──────────────────────────────────────────────────

  Future<ProviderConnection> saveProvider({
    String? existingId,
    required ProviderKind kind,
    required String name,
    required String endpointUrl,
    required String apiKey,
    ProviderRequestTemplateKind? requestTemplate,
    String templateConfigJson = '',
  }) async {
    final p = ProviderConnection(
      id: existingId ?? _uuid.v4(),
      workspaceId: workspaceId,
      kind: kind,
      name: name.trim().isEmpty ? kind.label : name.trim(),
      endpointUrl: endpointUrl.trim().isEmpty
          ? kind.defaultEndpoint
          : endpointUrl.trim(),
      apiKey: apiKey.trim(),
      requestTemplate:
          requestTemplate ??
          ProviderRequestTemplateKind.defaultForProvider(kind),
      templateConfigJson: templateConfigJson,
    );
    await _repo.saveProvider(p);
    await _load();
    return p;
  }

  Future<ProviderVerifyResult> verifyProvider(
    ProviderConnection provider,
  ) async {
    final res = await _gateway.verifyConnection(provider);
    final updated = provider.copyWith(
      isConnected: res.ok,
      lastVerifiedAt: () => DateTime.now(),
      lastError: () => res.ok ? null : res.message,
    );
    await _repo.saveProvider(updated);
    await _load();
    return res;
  }

  Future<void> deleteProvider(String providerId) async {
    await _repo.deleteProvider(providerId);
    await _load();
  }

  // ── Model Registration ────────────────────────────────────────────────────

  Future<void> registerRemoteModel({
    required ProviderConnection provider,
    required String modelIdentifier,
    String? displayName,
  }) async {
    final id = modelIdentifier.trim();
    if (id.isEmpty) return;
    final category = provider.kind.isHostedApi
        ? ModelCategory.remoteApi
        : ModelCategory.endpointExposed;
    final model = WorkspaceModel(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      name: (displayName == null || displayName.trim().isEmpty)
          ? id
          : displayName.trim(),
      modelIdentifier: id,
      category: category,
      source: provider.kind == ProviderKind.ollama
          ? ModelAcquisitionSource.ollamaLibrary
          : ModelAcquisitionSource.providerApi,
      format: provider.kind == ProviderKind.ollama
          ? ModelFormat.ollamaBlob
          : ModelFormat.remoteApi,
      providerConnectionId: provider.id,
      createdAt: DateTime.now(),
    );
    await _repo.saveModel(model);
    await _load();
  }

  /// Unified registration helper for any locally inspected model (single file,
  /// grouped multi-shard set, recursive directory, or extracted archive).
  Future<WorkspaceModel> _registerLocalInspection(
    LocalImportInspection info,
  ) async {
    final existing = state.models
        .where(
          (m) =>
              m.localPath.isNotEmpty &&
              m.localPath.toLowerCase() == info.directoryPath.toLowerCase(),
        )
        .firstOrNull;

    final isComponent = info.isAdapterOrComponent;
    final modalityCaps = isComponent
        ? const <ModelModalityCapability>{}
        : (info.capabilityProfile?.toModalityCapabilities() ??
              const <ModelModalityCapability>{});
    final isImageGen =
        !isComponent &&
        info.isComplete &&
        modalityCaps.contains(ModelModalityCapability.imageGeneration);

    // Automatically associate verified image-generation models with ANTIC
    // Managed Runtime, matching Hugging Face acquisition behavior.
    ProviderConnection? linkedEngine;
    if (isImageGen) {
      linkedEngine = await _ensureManagedRuntimeConnection();
    }

    final manifest = [...info.weightFiles, ...info.companionFiles];
    final String validationStatus;
    final InferenceConfigStatus inferenceStatus;
    final String inferenceNotes;

    if (isComponent) {
      validationStatus = 'component';
      inferenceStatus = InferenceConfigStatus.notConfigured;
      inferenceNotes = info.baseModelName.isNotEmpty
          ? 'Detected ${info.artifactRole.label} (base model: ${info.baseModelName}). Supporting component — not a standalone executable model.'
          : 'Detected ${info.artifactRole.label}. Supporting component — not a standalone executable model.';
    } else if (!info.isComplete) {
      validationStatus = 'incomplete';
      inferenceStatus = InferenceConfigStatus.notConfigured;
      inferenceNotes = info.missingShards.isNotEmpty
          ? 'Incomplete model: missing ${info.missingShards.length} shard file(s). Supply missing shards before running inference.'
          : 'Incomplete model artifact. Verify required files before running inference.';
    } else if (isImageGen && linkedEngine != null) {
      validationStatus = info.warnings.isEmpty ? 'verified' : 'warnings';
      inferenceStatus = InferenceConfigStatus.configurationRequired;
      inferenceNotes =
          'Associated with ANTIC Managed Runtime (${info.pipelineClassName.isNotEmpty ? info.pipelineClassName : 'Diffusers'}). Load or prompt to verify readiness.';
    } else {
      validationStatus = info.warnings.isEmpty ? 'verified' : 'warnings';
      inferenceStatus = InferenceConfigStatus.configurationRequired;
      inferenceNotes = 'Select or connect a compatible local inference engine and run Test Inference.';
    }

    final variantLabel = info.shardGroups.isNotEmpty
        ? '${info.weightFiles.length} shard(s)'
        : (info.weightFiles.length > 1
              ? '${info.weightFiles.length} weight file(s)'
              : (info.weightFiles.isNotEmpty
                    ? info.weightFiles.first
                    : info.name));

    final model = WorkspaceModel(
      id: existing?.id ?? _uuid.v4(),
      workspaceId: workspaceId,
      name: existing?.name ?? info.name,
      modelIdentifier: info.name,
      variant: variantLabel,
      category: ModelCategory.localArtifact,
      source: ModelAcquisitionSource.localImport,
      format: info.primaryFormat,
      quantization: info.quantization,
      architecture: info.architecture.isNotEmpty
          ? info.architecture
          : info.pipelineClassName,
      localPath: info.directoryPath,
      manifestJson: jsonEncode(manifest),
      capabilitiesJson: ModelModalityCapability.encodeSet(modalityCaps),
      providerConnectionId: linkedEngine?.id ?? existing?.providerConnectionId,
      validationStatus: validationStatus,
      validationNotes: info.warnings.isEmpty
          ? 'Validated in-place (${info.weightFiles.length} weight(s), ${info.companionFiles.length} companion file(s)).'
          : info.warnings.join(' '),
      inferenceStatus: inferenceStatus,
      inferenceNotes: inferenceNotes,
      metadataVerified: info.metadataVerified,
      sizeBytes: info.totalBytes > 0 ? info.totalBytes : null,
      createdAt: existing?.createdAt ?? DateTime.now(),
    );

    await _repo.saveModel(model);
    if (ref.mounted && !isComponent && info.isComplete) {
      state = state.copyWith(pendingInferenceConfigModelId: () => model.id);
    }
    return model;
  }

  /// Imports one or more locally selected model files, automatically grouping
  /// multi-shard sets (Safetensors/GGUF/PyTorch) + companion configs into one
  /// logical model and extracting any selected archives safely.
  Future<List<LocalImportInspection>> registerLocalImport({
    required Workspace workspace,
    required List<PickedFileRef> files,
    String? archiveExtractRoot,
    void Function(String stage, double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (workspace.deployment != DeploymentType.local) {
      throw Exception(
        'Local file import only applies to Local workspaces. For self-hosted workspaces, register models on the workspace server.',
      );
    }
    final inspections = <LocalImportInspection>[];
    final regularPaths = <String>[];

    for (final f in files) {
      if (ModelFormat.isArchiveFilename(f.name)) {
        final info = await registerLocalArchiveImport(
          workspace: workspace,
          archivePath: f.path,
          targetModelsRoot: archiveExtractRoot,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
        inspections.add(info);
      } else {
        regularPaths.add(f.path);
      }
    }

    if (regularPaths.isNotEmpty) {
      final grouped = await _acq.inspectLocalFiles(regularPaths);
      for (final info in grouped) {
        await _registerLocalInspection(info);
        inspections.add(info);
      }
      await _load();
    }
    return inspections;
  }

  /// Recursively inspects and registers a local model directory without moving
  /// or deleting user files. Rejects directories containing no recognizable
  /// model weights.
  Future<LocalImportInspection> registerLocalDirectoryImport({
    required Workspace workspace,
    required String dirPath,
  }) async {
    if (workspace.deployment != DeploymentType.local) {
      throw Exception(
        'Local folder import only applies to Local workspaces. For self-hosted workspaces, register models on the workspace server.',
      );
    }
    final info = await _acq.inspectLocalDirectory(dirPath);
    if (info.weightFiles.isEmpty) {
      throw Exception(
        'No recognizable model weights (GGUF, Safetensors, PyTorch, or ONNX) found in "$dirPath".',
      );
    }
    await _registerLocalInspection(info);
    await _load();
    return info;
  }

  /// Safely validates and extracts a `.zip`, `.tar`, or `.tar.gz` model archive
  /// into managed host model storage, then inspects and registers the extracted
  /// model directory (never registering the archive file itself).
  Future<LocalImportInspection> registerLocalArchiveImport({
    required Workspace workspace,
    required String archivePath,
    String? targetModelsRoot,
    void Function(String stage, double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (workspace.deployment != DeploymentType.local) {
      throw Exception('Local archive import only applies to Local workspaces.');
    }
    final modelsRoot =
        (targetModelsRoot != null && targetModelsRoot.trim().isNotEmpty)
        ? targetModelsRoot.trim()
        : await _acq.defaultModelsDirectory(workspace);
    final info = await _acq.extractAndInspectArchive(
      archivePath: archivePath,
      modelsRootDirectory: modelsRoot,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    if (info.weightFiles.isEmpty) {
      throw Exception(
        'Extracted archive "${p.basename(archivePath)}" contains no recognizable model weights.',
      );
    }
    await _registerLocalInspection(info);
    await _load();
    return info;
  }

  Future<void> renameModel(WorkspaceModel model, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    await _repo.saveModel(model.copyWith(name: trimmed));
    await _load();
  }

  void dismissPendingInferenceConfig() {
    if (!ref.mounted) return;
    state = state.copyWith(pendingInferenceConfigModelId: () => null);
  }

  /// Post-registration inference engine assignment (separate from acquisition).
  /// Never marks a model Ready until [testModelInference] succeeds.
  Future<WorkspaceModel> assignInferenceEngine({
    required WorkspaceModel model,
    required String? providerConnectionId,
    String? modelIdentifier,
  }) async {
    final trimmedId = modelIdentifier?.trim();
    final effectiveModelId = (trimmedId != null && trimmedId.isNotEmpty)
        ? trimmedId
        : model.modelIdentifier;

    if (providerConnectionId == null) {
      final updated = model.copyWith(
        providerConnectionId: () => null,
        modelIdentifier: effectiveModelId,
        inferenceStatus: InferenceConfigStatus.notConfigured,
        inferenceNotes: 'No inference engine assigned.',
      );
      await _repo.saveModel(updated);
      await _load();
      return updated;
    }

    final conn = state.providers
        .where((p) => p.id == providerConnectionId)
        .firstOrNull;
    final report = InferenceCompatibilityAnalyzer.analyze(model);
    final isUniversalConn =
        conn != null &&
        UniversalConnectorDefinition.tryParse(conn.templateConfigJson) != null;
    final isCompat =
        conn == null ||
        isUniversalConn ||
        model.format == ModelFormat.remoteApi ||
        report.isCompatibleWith(conn.kind);

    final updated = model.copyWith(
      providerConnectionId: () => providerConnectionId,
      modelIdentifier: effectiveModelId,
      inferenceStatus: isCompat
          ? InferenceConfigStatus.configurationRequired
          : InferenceConfigStatus.incompatible,
      inferenceNotes: isCompat
          ? 'Assigned to ${conn?.name ?? 'engine'} (${conn?.endpointUrl ?? ''}). Run Test Inference to verify readiness.'
          : '${conn.kind.label} is incompatible with ${model.format.label} artifacts.',
    );
    await _repo.saveModel(updated);
    await _load();
    return updated;
  }

  /// Creates or reuses a local inference engine connection inline (without
  /// forcing the user into Cloud Providers), links it to [model], and
  /// optionally runs a real inference test.
  Future<WorkspaceModel> configureLocalInferenceEngine({
    required WorkspaceModel model,
    required ProviderKind engineKind,
    required String endpointUrl,
    String? connectionName,
    String apiKey = '',
    String? modelIdentifier,
    bool runTest = true,
  }) async {
    final cleanEndpoint = endpointUrl.trim().isEmpty
        ? engineKind.defaultEndpoint
        : endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    final existing = state.providers
        .where(
          (p) =>
              p.kind == engineKind &&
              p.endpointUrl.trim().replaceAll(RegExp(r'/$'), '') ==
                  cleanEndpoint,
        )
        .firstOrNull;

    final ProviderConnection conn;
    if (existing != null) {
      conn = existing;
    } else {
      final host = Uri.tryParse(cleanEndpoint)?.host ?? 'local';
      final defaultTemplate = ProviderRequestTemplateKind.defaultForProvider(
        engineKind,
      );
      conn = ProviderConnection(
        id: _uuid.v4(),
        workspaceId: workspaceId,
        kind: engineKind,
        name: (connectionName == null || connectionName.trim().isEmpty)
            ? '${engineKind.label} ($host)'
            : connectionName.trim(),
        endpointUrl: cleanEndpoint,
        apiKey: apiKey.trim(),
        requestTemplate: defaultTemplate,
        templateConfigJson: jsonEncode(
          ProviderTemplateConfig.defaultsFor(defaultTemplate).toJson(),
        ),
        isConnected: false,
      );
      await _repo.saveProvider(conn);
      await _load();
    }

    final linked = await assignInferenceEngine(
      model: model,
      providerConnectionId: conn.id,
      modelIdentifier: modelIdentifier,
    );
    if (runTest &&
        linked.inferenceStatus != InferenceConfigStatus.incompatible) {
      return testModelInference(linked);
    }
    return linked;
  }

  /// Cancels an active or stale inference test and resets the model status.
  Future<void> cancelInferenceTest(WorkspaceModel model) async {
    _activeInferenceTests.remove(model.id)?.cancel('Cancelled by user');
    await _repo.saveModel(
      model.copyWith(
        inferenceStatus: InferenceConfigStatus.configurationRequired,
        inferenceNotes:
            'Inference test cancelled. Click Test Inference to retry.',
      ),
    );
    await _load();
  }

  /// Executes a REAL minimal inference call against the model's linked engine.
  /// Marks the model [InferenceConfigStatus.ready] ONLY if the request succeeds.
  Future<WorkspaceModel> testModelInference(WorkspaceModel model) async {
    _activeInferenceTests.remove(model.id)?.cancel('Superseded by new test');
    final token = CancelToken();
    _activeInferenceTests[model.id] = token;
    try {
      return await _runTestModelInference(model, token);
    } finally {
      if (identical(_activeInferenceTests[model.id], token)) {
        _activeInferenceTests.remove(model.id);
      }
    }
  }

  Future<WorkspaceModel> _runTestModelInference(
    WorkspaceModel model,
    CancelToken cancelToken,
  ) async {
    final freshProviders = await _repo.listProviders(workspaceId);
    final conn = freshProviders
        .where((p) => p.id == model.providerConnectionId)
        .firstOrNull;
    if (conn == null) {
      final updated = model.copyWith(
        inferenceStatus: InferenceConfigStatus.configurationRequired,
        inferenceNotes: 'Select or connect an inference engine first.',
      );
      await _repo.saveModel(updated);
      await _load();
      return updated;
    }

    // ANTIC Managed Runtime (Diffusers image/multimodal models): automatically
    // provision & start the runtime under the hood, load the model pipeline,
    // and run real inference validation instead of sending an LLM text prompt.
    if (conn.kind == ProviderKind.anticManagedRuntime) {
      return loadAndValidateImageModel(model);
    }

    final report = InferenceCompatibilityAnalyzer.analyze(model);
    final isUniversalConn =
        UniversalConnectorDefinition.tryParse(conn.templateConfigJson) != null;
    if (!isUniversalConn &&
        model.format != ModelFormat.remoteApi &&
        !report.isCompatibleWith(conn.kind)) {
      final updated = model.copyWith(
        inferenceStatus: InferenceConfigStatus.incompatible,
        inferenceNotes:
            '${conn.kind.label} cannot execute ${model.format.label} artifacts.',
      );
      await _repo.saveModel(updated);
      await _load();
      return updated;
    }

    var workingModel = model.copyWith(
      inferenceStatus: InferenceConfigStatus.testing,
      inferenceNotes:
          'Checking connectivity to ${conn.name} (${conn.endpointUrl})…',
    );
    await _repo.saveModel(workingModel);
    await _load();

    // ── Stage 1 & 2 (Ollama): verify connectivity & model tag independently ──
    var engineVerifiedReachable = false;
    if (conn.kind == ProviderKind.ollama) {
      final resolvedOllama = await _resolveProxyEndpoint(
        conn.endpointUrl,
        kind: ProviderKind.ollama,
      );
      final health = await _acq.checkOllamaHealthAndModels(
        resolvedOllama.endpointUrl,
        headers: resolvedOllama.headers,
      );
      if (!health.reachable) {
        final err = health.error ?? 'Ollama service unreachable.';
        await _repo.saveProvider(
          conn.copyWith(
            isConnected: false,
            lastVerifiedAt: () => DateTime.now(),
            lastError: () => err,
          ),
        );
        final unavail = workingModel.copyWith(
          inferenceStatus: InferenceConfigStatus.unavailable,
          inferenceNotes:
              'Ollama server unreachable at ${conn.endpointUrl}: $err',
        );
        await _repo.saveModel(unavail);
        await _load();
        return unavail;
      }

      engineVerifiedReachable = true;
      await _repo.saveProvider(
        conn.copyWith(
          isConnected: true,
          lastVerifiedAt: () => DateTime.now(),
          lastError: () => null,
        ),
      );

      // Reconcile registered model identifier with the actual installed Ollama tag.
      final target = workingModel.modelIdentifier.trim();
      final matchedTag = health.installedTags
          .where(
            (t) =>
                t == target ||
                t == '$target:latest' ||
                t.split(':').first == target,
          )
          .firstOrNull;
      if (matchedTag == null) {
        final availableHint = health.installedTags.isEmpty
            ? 'No models currently installed in Ollama.'
            : 'Installed tags: ${health.installedTags.take(6).join(', ')}.';
        final missing = workingModel.copyWith(
          inferenceStatus: InferenceConfigStatus.configurationRequired,
          inferenceNotes:
              'Ollama connected (${conn.endpointUrl}), but model tag "$target" is not installed. $availableHint',
        );
        await _repo.saveModel(missing);
        await _load();
        return missing;
      }

      final vLabel = health.version.isNotEmpty ? ' v${health.version}' : '';
      workingModel = workingModel.copyWith(
        modelIdentifier: matchedTag,
        inferenceStatus: InferenceConfigStatus.loading,
        inferenceNotes:
            'Connected (Ollama$vLabel) · "$matchedTag" available · Loading model & running inference probe…',
      );
      await _repo.saveModel(workingModel);
      await _load();
    }

    // ── Stage 3: Live native inference probe (with 5-min cold-load timeout) ──
    final sw = Stopwatch()..start();
    try {
      final req = AnticInteractionRequest(
        modelIdentifier: workingModel.modelIdentifier,
        messages: [AnticInteractionMessage.human('Reply with OK.')],
        temperature: 0.0,
        maxTokens: 16,
        stream: false,
      );
      await _gateway.executeInteraction(
        provider: conn,
        request: req,
        cancelToken: cancelToken,
      );
      sw.stop();

      await _repo.saveProvider(
        conn.copyWith(
          isConnected: true,
          lastVerifiedAt: () => DateTime.now(),
          lastError: () => null,
        ),
      );
      final readyModel = workingModel.copyWith(
        inferenceStatus: InferenceConfigStatus.ready,
        inferenceNotes:
            'Connected · Model available · Verified via ${conn.name} (${conn.endpointUrl}) in ${sw.elapsedMilliseconds} ms.',
      );
      await _repo.saveModel(readyModel);
      await _load();
      return readyModel;
    } catch (e) {
      sw.stop();
      if (cancelToken.isCancelled) {
        if (!identical(_activeInferenceTests[model.id], cancelToken)) {
          return workingModel;
        }
        final cancelled = workingModel.copyWith(
          inferenceStatus: InferenceConfigStatus.configurationRequired,
          inferenceNotes:
              'Inference test cancelled. Click Test Inference to retry.',
        );
        await _repo.saveModel(cancelled);
        await _load();
        return cancelled;
      }
      final errText = e.toString().replaceFirst('Exception: ', '');
      final isTimeout =
          errText.toLowerCase().contains('timeout') ||
          errText.toLowerCase().contains('receivetimeout');

      if (engineVerifiedReachable && isTimeout) {
        // Do NOT mark the Ollama engine Unavailable solely because a cold
        // generation request timed out while loading weights into RAM/VRAM.
        final timedOutModel = workingModel.copyWith(
          inferenceStatus: InferenceConfigStatus.configurationRequired,
          inferenceNotes:
              'Ollama is connected and "${workingModel.modelIdentifier}" is available, but cold model loading timed out. Click Retry Test to verify once loaded.',
        );
        await _repo.saveModel(timedOutModel);
        await _load();
        return timedOutModel;
      }

      if (!engineVerifiedReachable) {
        await _repo.saveProvider(
          conn.copyWith(
            isConnected: false,
            lastVerifiedAt: () => DateTime.now(),
            lastError: () => errText,
          ),
        );
      }
      final failedModel = workingModel.copyWith(
        inferenceStatus: engineVerifiedReachable
            ? InferenceConfigStatus.configurationRequired
            : InferenceConfigStatus.unavailable,
        inferenceNotes: engineVerifiedReachable
            ? 'Ollama is connected, but inference failed for "${workingModel.modelIdentifier}": $errText'
            : 'Inference test failed (${conn.endpointUrl}): $errText',
      );
      await _repo.saveModel(failedModel);
      await _load();
      return failedModel;
    }
  }

  /// Unregisters a model from the workspace registry without deleting files.
  Future<void> deleteModel(String modelId) async {
    await _repo.deleteModel(modelId);
    await _load();
  }

  /// Saves edited model metadata, linked provider, or configuration settings.
  Future<void> updateModelMetadata(WorkspaceModel updated) async {
    await _repo.saveModel(updated);
    await _load();
  }

  /// Re-links a local model to a new path on disk (e.g. after moving files
  /// manually or when an external drive letter changes) without copying files.
  Future<WorkspaceModel> relinkModelPath(
    WorkspaceModel model,
    String newPath,
  ) async {
    final trimmed = newPath.trim();
    if (trimmed.isEmpty) {
      throw Exception('Select a valid file or folder path.');
    }
    var sizeBytes = model.sizeBytes;
    if (!kIsWeb) {
      final type = FileSystemEntity.typeSync(trimmed);
      if (type == FileSystemEntityType.notFound) {
        throw Exception('Path does not exist on disk: $trimmed');
      }
      if (type == FileSystemEntityType.file) {
        sizeBytes = await File(trimmed).length();
      } else if (type == FileSystemEntityType.directory) {
        sizeBytes = await _computeDirectorySize(Directory(trimmed));
      }
    }
    final updated = model.copyWith(
      localPath: trimmed,
      sizeBytes: sizeBytes,
    );
    await _repo.saveModel(updated);
    await _load();
    return updated;
  }

  /// Physically moves a local model's file or directory to [destinationParentDir]
  /// (including across drives on Windows via copy-verify-delete) and updates
  /// `localPath` in the registry.
  Future<WorkspaceModel> relocateModelFiles(
    WorkspaceModel model,
    String destinationParentDir,
  ) async {
    if (kIsWeb) {
      throw Exception('Relocating local files is not supported on web.');
    }
    final srcPath = model.localPath.trim();
    if (srcPath.isEmpty || model.format == ModelFormat.ollamaBlob) {
      throw Exception(
        'This model has no movable local file path (Ollama models are managed by Ollama).',
      );
    }
    final srcType = FileSystemEntity.typeSync(srcPath);
    if (srcType == FileSystemEntityType.notFound) {
      throw Exception(
        'Source path not found on disk: $srcPath. Use "Re-link Path" if you already moved it.',
      );
    }
    final destParent = Directory(destinationParentDir.trim());
    if (!destParent.existsSync()) {
      await destParent.create(recursive: true);
    }
    final baseName = p.basename(srcPath);
    final destPath = p.join(destParent.path, baseName);
    if (p.equals(p.canonicalize(srcPath), p.canonicalize(destPath))) {
      return model;
    }
    if (FileSystemEntity.typeSync(destPath) != FileSystemEntityType.notFound) {
      throw Exception('Destination already exists: $destPath');
    }

    if (srcType == FileSystemEntityType.file) {
      final srcFile = File(srcPath);
      try {
        await srcFile.rename(destPath);
      } on FileSystemException {
        final copied = await srcFile.copy(destPath);
        if (await copied.length() != await srcFile.length()) {
          await copied.delete();
          throw Exception('Copy verification failed; original file kept intact.');
        }
        await srcFile.delete();
      }
    } else if (srcType == FileSystemEntityType.directory) {
      final srcDir = Directory(srcPath);
      try {
        await srcDir.rename(destPath);
      } on FileSystemException {
        await _copyDirectoryRecursive(srcDir, Directory(destPath));
        await srcDir.delete(recursive: true);
      }
    }

    final updated = model.copyWith(localPath: destPath);
    await _repo.saveModel(updated);
    await _load();
    return updated;
  }

  static Future<int> _computeDirectorySize(Directory dir) async {
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  static Future<void> _copyDirectoryRecursive(
    Directory source,
    Directory destination,
  ) async {
    await destination.create(recursive: true);
    await for (final entity in source.list(recursive: false, followLinks: false)) {
      final targetPath = p.join(destination.path, p.basename(entity.path));
      if (entity is File) {
        await entity.copy(targetPath);
      } else if (entity is Directory) {
        await _copyDirectoryRecursive(entity, Directory(targetPath));
      }
    }
  }

  Future<List<String>> _sameHostWorkspaceIds(Workspace current) async {
    final ids = <String>{current.id};
    try {
      final wsRepo = ref.read(workspaceRepositoryProvider);
      String? cursor;
      for (var page = 0; page < 10; page++) {
        final res = await wsRepo.fetchPage(cursor: cursor, limit: 100);
        for (final ws in res.items) {
          if (WorkspaceHostId.shareSameHost(ws, current)) {
            ids.add(ws.id);
          }
        }
        if (res.nextCursor == null) break;
        cursor = res.nextCursor;
      }
    } catch (_) {}
    return ids.toList(growable: false);
  }

  /// Deletes the model's local files (or Ollama blob) ONLY when no other
  /// registered model across ANY workspace still references it (ref-count == 0).
  Future<String> deleteModelAndFiles(WorkspaceModel model) async {
    final path = model.localPath.trim();
    if (path.isNotEmpty) {
      final otherRefs = await _repo.countReferencesToLocalPath(
        path,
        excludeModelId: model.id,
      );
      if (otherRefs > 0) {
        await _repo.deleteModel(model.id);
        await _load();
        return 'Model unregistered. Artifact kept on disk because $otherRefs other workspace(s) still reference it.';
      }
      if (path.startsWith('ollama://')) {
        final ep = _extractOllamaEndpoint(path);
        try {
          final resolved = await _resolveProxyEndpoint(
            ep,
            kind: ProviderKind.ollama,
          );
          await Dio().delete<dynamic>(
            '${resolved.endpointUrl}/api/delete',
            data: {'name': model.modelIdentifier},
            options: resolved.headers.isEmpty
                ? null
                : Options(headers: resolved.headers),
          );
        } catch (_) {}
        await _repo.deleteModel(model.id);
        await _load();
        return 'Model unregistered and removed from Ollama storage.';
      }
      if (!kIsWeb) {
        final f = File(path);
        final d = Directory(path);
        if (await f.exists()) {
          await f.delete();
        } else if (await d.exists()) {
          await d.delete(recursive: true);
        }
      }
    }
    await _repo.deleteModel(model.id);
    await _load();
    return 'Model unregistered and artifact files deleted (0 remaining references).';
  }

  // ── Model Downloads & Ollama Pulls ────────────────────────────────────────

  void _updateTask(
    String taskId,
    ModelDownloadTask Function(ModelDownloadTask) fn,
  ) {
    if (!ref.mounted) return;
    DownloadStatus? prevStatus;
    DownloadStatus? nextStatus;
    final updatedList = <ModelDownloadTask>[
      for (final t in state.downloads)
        if (t.id == taskId)
          () {
            prevStatus = t.status;
            final next = fn(t);
            nextStatus = next.status;
            return next;
          }()
        else
          t,
    ];
    state = state.copyWith(downloads: updatedList);
    _persistDownloads(force: prevStatus != nextStatus);
  }

  /// Scans the local workspace models directory for any interrupted `.part`
  /// downloads not yet tracked in [state.downloads] or [state.models] and
  /// surfaces them as resumable paused tasks.
  Future<void> recoverPartialDownloads(Workspace workspace) async {
    if (kIsWeb || workspace.deployment != DeploymentType.local) return;
    try {
      final modelsRoot = await _acq.defaultModelsDirectory(workspace);
      final rootDir = Directory(modelsRoot);
      if (!await rootDir.exists()) return;

      final recovered = <ModelDownloadTask>[];
      final discoveredDirs = <String>[];
      final discoveredFiles = <String>[];
      await for (final entity in rootDir.list(followLinks: false)) {
        if (entity is File) {
          final lower = entity.path.toLowerCase();
          if (lower.endsWith('.part') || lower.contains('.part.seg')) continue;
          final fmt = ModelFormat.inferFromFilename(p.basename(entity.path));
          if (fmt == ModelFormat.other) continue;
          final alreadyReg = state.models.any(
            (m) => m.localPath.toLowerCase() == lower,
          );
          if (!alreadyReg) discoveredFiles.add(entity.path);
          continue;
        }
        if (entity is! Directory) continue;
        final folderName = p.basename(entity.path);
        final alreadyTracked = state.downloads.any(
          (d) =>
              d.targetDirectory == entity.path ||
              d.targetDirectory.endsWith(folderName),
        );
        final alreadyRegistered = state.models.any(
          (m) => m.localPath.toLowerCase() == entity.path.toLowerCase(),
        );
        if (alreadyTracked || alreadyRegistered) continue;

        var hasPart = false;
        var bytesOnDisk = 0;
        var fileCount = 0;
        await for (final f in entity.list(
          recursive: true,
          followLinks: false,
        )) {
          if (f is File) {
            fileCount++;
            bytesOnDisk += await f.length();
            if (f.path.endsWith('.part') || f.path.contains('.part.seg')) {
              hasPart = true;
            }
          }
        }
        if (!hasPart) {
          if (fileCount > 0) discoveredDirs.add(entity.path);
          continue;
        }

        final repoId = folderName.replaceAll('__', '/');
        final displayName = repoId.contains('/')
            ? repoId.split('/').last
            : repoId;
        recovered.add(
          ModelDownloadTask(
            id: 'recovered-${folderName.hashCode.abs()}',
            workspaceId: workspaceId,
            source: ModelAcquisitionSource.huggingFace,
            repoId: repoId,
            modelName: displayName,
            variant: 'Resumable repository ($fileCount file(s) on disk)',
            format: ModelFormat.safetensors,
            downloadUrl: 'https://huggingface.co/$repoId',
            targetDirectory: entity.path,
            downloadedBytes: bytesOnDisk,
            status: DownloadStatus.paused,
            canResume: true,
            isMultiFileRepo: true,
            statusDetail:
                'Partial download found on disk (${(bytesOnDisk / (1024 * 1024)).toStringAsFixed(1)} MB) — click Resume to continue.',
          ),
        );
      }

      if (recovered.isNotEmpty && ref.mounted) {
        state = state.copyWith(downloads: [...state.downloads, ...recovered]);
        _persistDownloads(force: true);
      }

      // Auto-register any completed models already sitting inside this
      // workspace's `models/` directory in-place (zero copying — e.g. when
      // opening an existing workspace folder from an external hard drive).
      var registeredAny = false;
      for (final dirPath in discoveredDirs) {
        if (!ref.mounted) break;
        try {
          final info = await _acq.inspectLocalDirectory(dirPath);
          if (info.weightFiles.isNotEmpty) {
            await _registerLocalInspection(info);
            registeredAny = true;
          }
        } catch (_) {}
      }
      if (discoveredFiles.isNotEmpty && ref.mounted) {
        try {
          final grouped = await _acq.inspectLocalFiles(discoveredFiles);
          for (final info in grouped) {
            if (!ref.mounted) break;
            if (info.weightFiles.isNotEmpty) {
              await _registerLocalInspection(info);
              registeredAny = true;
            }
          }
        } catch (_) {}
      }
      if (registeredAny && ref.mounted) {
        await _load();
      }
    } catch (_) {}
  }

  Future<void> startArtifactDownload({
    required Workspace workspace,
    required ModelAcquisitionSource source,
    required String repoId,
    required String modelName,
    required String variant,
    required ModelFormat format,
    required String quantization,
    required String downloadUrl,
    required String targetDirectory,
    int totalBytes = 0,
    String expectedSha256 = '',
    String revision = '',
    String architecture = '',
    String parameterCount = '',
    String license = '',
    String pipelineTag = '',
    String pipelineClassName = '',
    bool metadataVerified = false,
    String? authToken,
  }) async {
    final uri = Uri.tryParse(downloadUrl.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      throw Exception('Invalid download URL: "$downloadUrl".');
    }

    // Content-addressed / source deduplication on the same storage host:
    // If another workspace on the same host already owns this verified artifact,
    // reuse its blob path without re-downloading.
    final sameHostIds = await _sameHostWorkspaceIds(workspace);
    final reusable = await _repo.findReusableModelOnHost(
      hostWorkspaceIds: sameHostIds,
      checksumSha256: expectedSha256,
      sourceRepo: repoId,
      variant: variant,
      modelIdentifier: variant.isNotEmpty ? variant : modelName,
    );
    if (reusable != null && reusable.localPath.isNotEmpty) {
      final existsLocally =
          workspace.deployment != DeploymentType.local ||
          kIsWeb ||
          File(reusable.localPath).existsSync() ||
          Directory(reusable.localPath).existsSync();
      if (existsLocally) {
        final alreadyHere = state.models
            .where((m) => m.localPath == reusable.localPath)
            .firstOrNull;
        final modelId = alreadyHere?.id ?? _uuid.v4();
        final hostId = WorkspaceHostId.forWorkspace(workspace);
        await _repo.saveModel(
          WorkspaceModel(
            id: modelId,
            workspaceId: workspaceId,
            name: alreadyHere?.name ?? modelName,
            modelIdentifier: variant.isNotEmpty ? variant : modelName,
            variant: variant,
            category: ModelCategory.localArtifact,
            source: source,
            format: format,
            quantization: quantization.isNotEmpty
                ? quantization
                : reusable.quantization,
            sourceRepo: repoId,
            revision: revision.isNotEmpty ? revision : reusable.revision,
            architecture: architecture.isNotEmpty
                ? architecture
                : reusable.architecture,
            parameterCount: parameterCount.isNotEmpty
                ? parameterCount
                : reusable.parameterCount,
            license: license.isNotEmpty ? license : reusable.license,
            localPath: reusable.localPath,
            manifestJson: reusable.manifestJson,
            validationStatus: reusable.validationStatus,
            validationNotes:
                'Deduplicated from existing artifact on host "$hostId" (0 bytes re-downloaded).',
            inferenceStatus: InferenceConfigStatus.configurationRequired,
            inferenceNotes: 'Artifact linked from host cache. Configure a compatible local inference engine and run Test Inference.',
            metadataVerified: metadataVerified || reusable.metadataVerified,
            sizeBytes:
                reusable.sizeBytes ?? (totalBytes > 0 ? totalBytes : null),
            checksumSha256: expectedSha256.isNotEmpty
                ? expectedSha256
                : reusable.checksumSha256,
            createdAt: alreadyHere?.createdAt ?? DateTime.now(),
          ),
        );
        if (ref.mounted) {
          state = state.copyWith(pendingInferenceConfigModelId: () => modelId);
        }
        await _load();
        return;
      }
    }

    final cleanUrl = downloadUrl.trim();
    // Prevent duplicate concurrent downloads of the same artifact URL.
    if (state.downloads.any(
      (d) =>
          d.status.isActive &&
          d.downloadUrl.toLowerCase() == cleanUrl.toLowerCase(),
    )) {
      return;
    }

    final taskId = _uuid.v4();
    final task = ModelDownloadTask(
      id: taskId,
      workspaceId: workspaceId,
      source: source,
      repoId: repoId,
      modelName: modelName,
      variant: variant,
      format: format,
      quantization: quantization,
      downloadUrl: cleanUrl,
      targetDirectory: targetDirectory,
      totalBytes: totalBytes,
      expectedSha256: expectedSha256,
    );
    final remaining = state.downloads
        .where(
          (d) =>
              d.status.isActive ||
              d.downloadUrl.toLowerCase() != cleanUrl.toLowerCase(),
        )
        .toList(growable: false);
    state = state.copyWith(downloads: [task, ...remaining]);
    _persistDownloads(force: true);

    _enqueueDownload(taskId, () async {
      final savedPath = await _acq.downloadArtifact(
        workspace: workspace,
        task: task,
        authToken: authToken,
        onUpdate: (fn) => _updateTask(taskId, fn),
      );
      if (savedPath != null && ref.mounted) {
        final finalTask = state.downloads
            .where((t) => t.id == taskId)
            .firstOrNull;
        final existing = state.models
            .where((m) => m.localPath.isNotEmpty && m.localPath == savedPath)
            .firstOrNull;
        final checksumOk = finalTask?.verifiedChecksum ?? false;
        final modelId = existing?.id ?? _uuid.v4();
        final capProfile = ModelCapabilityClassifier.classify(
          repoOrIdentifier: repoId.isNotEmpty ? repoId : modelName,
          pipelineTag: pipelineTag,
          pipelineClassName: pipelineClassName,
          architecture: architecture,
          filePaths: [variant.isNotEmpty ? variant : modelName],
        );
        final modalityCaps = capProfile.toModalityCapabilities();
        final isImageGen = modalityCaps.contains(
          ModelModalityCapability.imageGeneration,
        );
        final linkedEngine = isImageGen
            ? await _ensureManagedRuntimeConnection()
            : null;
        await _repo.saveModel(
          WorkspaceModel(
            id: modelId,
            workspaceId: workspaceId,
            name: existing?.name ?? modelName,
            modelIdentifier: variant.isNotEmpty ? variant : modelName,
            variant: variant,
            category: ModelCategory.localArtifact,
            source: source,
            format: format,
            quantization: quantization,
            sourceRepo: repoId,
            revision: revision,
            architecture: architecture,
            parameterCount: parameterCount,
            license: license,
            localPath: savedPath,
            manifestJson: jsonEncode([
              variant.isNotEmpty ? variant : modelName,
            ]),
            capabilitiesJson: ModelModalityCapability.encodeSet(modalityCaps),
            providerConnectionId: linkedEngine?.id,
            validationStatus: checksumOk ? 'verified' : 'registered',
            validationNotes: checksumOk ? 'SHA-256 checksum verified on disk.' : 'Artifact downloaded and registered (no remote SHA-256 provided).',
            inferenceStatus: InferenceConfigStatus.configurationRequired,
            inferenceNotes: isImageGen
                ? 'Associated with ANTIC Managed Runtime. Load or prompt to verify readiness.'
                : 'Configure a compatible local inference engine and run Test Inference.',
            metadataVerified: metadataVerified || checksumOk,
            sizeBytes: finalTask?.downloadedBytes ?? totalBytes,
            checksumSha256: expectedSha256,
            createdAt: existing?.createdAt ?? DateTime.now(),
          ),
        );
        if (ref.mounted) {
          state = state.copyWith(pendingInferenceConfigModelId: () => modelId);
        }
        await _load();
      }
    });
  }

  Future<void> startOllamaPull({
    required Workspace workspace,
    required String endpointUrl,
    required String modelIdentifier,
    String architecture = '',
    String parameterCount = '',
    String quantization = '',
    int expectedBytes = 0,
  }) async {
    final taskId = _uuid.v4();
    final task = ModelDownloadTask(
      id: taskId,
      workspaceId: workspaceId,
      source: ModelAcquisitionSource.ollamaLibrary,
      repoId: 'ollama/$modelIdentifier',
      modelName: modelIdentifier,
      variant: modelIdentifier,
      format: ModelFormat.ollamaBlob,
      quantization: quantization,
      downloadUrl: '$endpointUrl/api/pull',
      targetDirectory: endpointUrl,
      totalBytes: expectedBytes,
    );
    state = state.copyWith(downloads: [task, ...state.downloads]);

    // Zero-external-setup: on local desktop targeting the standard local
    // Ollama daemon (port 11434), automatically install and/or start Ollama
    // before pulling so the user never hits a "Start Ollama manually" error wall.
    final epUri = Uri.tryParse(endpointUrl.trim());
    final epHost = epUri?.host.toLowerCase() ?? '';
    final isDefaultOllamaPort =
        epUri != null && (!epUri.hasPort || epUri.port == 11434);
    final isLoopback =
        epHost == '127.0.0.1' || epHost == 'localhost' || epHost == '::1';
    final inFlutterTest = !kIsWeb && Platform.environment['FLUTTER_TEST'] == 'true';
    if (!kIsWeb &&
        !inFlutterTest &&
        workspace.deployment == DeploymentType.local &&
        isLoopback &&
        isDefaultOllamaPort) {
      try {
        final prov = ref.read(hostRuntimeProvisionerProvider);
        final olState = await prov.refresh(HostRuntimeKind.ollama);
        if (olState.status == HostRuntimeStatus.notInstalled) {
          _updateTask(
            taskId,
            (t) => t.copyWith(
              status: DownloadStatus.downloading,
              errorMessage: () => null,
            ),
          );
          await prov.install(HostRuntimeKind.ollama, autoStart: true);
        } else if (olState.status == HostRuntimeStatus.installedStopped) {
          await prov.start(HostRuntimeKind.ollama);
        }
      } catch (e) {
        _updateTask(
          taskId,
          (t) => t.copyWith(
            status: DownloadStatus.failed,
            errorMessage: () =>
                'Failed to auto-start Ollama: ${e.toString().replaceFirst("Exception: ", "")}',
          ),
        );
        return;
      }
    }

    final resolvedPull = await _resolveProxyEndpoint(
      endpointUrl,
      kind: ProviderKind.ollama,
    );
    await _acq.pullOllamaModel(
      workspace: workspace,
      endpointUrl: resolvedPull.endpointUrl,
      modelIdentifier: modelIdentifier,
      taskId: taskId,
      headers: resolvedPull.headers,
      onUpdate: (fn) => _updateTask(taskId, fn),
    );
    final done = state.downloads.where((t) => t.id == taskId).firstOrNull;
    if (done?.status == DownloadStatus.completed && ref.mounted) {
      final cleanBase = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
      final storageRef = 'ollama://$cleanBase/$modelIdentifier';
      final ollamaConn = await _ensureOllamaConnection(cleanBase);
      final liveInfo = await _acq.fetchOllamaInstalledModelInfo(
        resolvedPull.endpointUrl,
        modelIdentifier,
        headers: resolvedPull.headers,
      );
      final resolvedSize =
          liveInfo.sizeBytes ??
          (expectedBytes >= 100 * 1024 ? expectedBytes : null);
      final existing = state.models
          .where(
            (m) =>
                m.localPath == storageRef ||
                (m.format == ModelFormat.ollamaBlob &&
                    m.modelIdentifier == modelIdentifier),
          )
          .firstOrNull;
      final modelId = existing?.id ?? _uuid.v4();
      await _repo.saveModel(
        WorkspaceModel(
          id: modelId,
          workspaceId: workspaceId,
          name: existing?.name ?? modelIdentifier,
          modelIdentifier: modelIdentifier,
          variant: modelIdentifier,
          category: ModelCategory.endpointExposed,
          source: ModelAcquisitionSource.ollamaLibrary,
          format: ModelFormat.ollamaBlob,
          quantization: liveInfo.quantization.isNotEmpty
              ? liveInfo.quantization
              : quantization,
          providerConnectionId: ollamaConn.id,
          sourceRepo: 'ollama.com/library/$modelIdentifier',
          architecture: liveInfo.architecture.isNotEmpty
              ? liveInfo.architecture
              : architecture,
          parameterCount: liveInfo.parameterCount.isNotEmpty
              ? liveInfo.parameterCount
              : parameterCount,
          localPath: storageRef,
          validationStatus: 'verified',
          validationNotes:
              'Acquired via Ollama Library; Ollama runtime linked at $cleanBase (storage managed internally by Ollama).',
          inferenceStatus: InferenceConfigStatus.configurationRequired,
          inferenceNotes:
              'Ollama preselected at $cleanBase. Run Test Inference to mark Ready.',
          metadataVerified: liveInfo.sizeBytes != null,
          sizeBytes: resolvedSize,
          createdAt: existing?.createdAt ?? DateTime.now(),
        ),
      );
      if (ref.mounted) {
        state = state.copyWith(pendingInferenceConfigModelId: () => modelId);
      }
      await _load();
    }
  }

  String _extractOllamaEndpoint(String localPath) {
    if (localPath.startsWith('ollama://http')) {
      final rest = localPath.substring('ollama://'.length);
      final uri = Uri.tryParse(rest);
      if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
        final port = uri.hasPort ? ':${uri.port}' : '';
        return '${uri.scheme}://${uri.host}$port';
      }
    }
    return ProviderKind.ollama.defaultEndpoint;
  }

  Future<ProviderConnection> _ensureManagedRuntimeConnection({
    List<ProviderConnection>? existing,
  }) async {
    final mgr = ref.read(managedRuntimeManagerProvider);
    final list = existing ?? await _repo.listProviders(workspaceId);
    final match = list
        .where((p) => p.kind == ProviderKind.anticManagedRuntime)
        .firstOrNull;
    if (match != null) return match;

    final created = ProviderConnection(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      kind: ProviderKind.anticManagedRuntime,
      name: 'ANTIC Managed Runtime',
      endpointUrl: mgr.state.endpointUrl,
      isConnected: mgr.state.status == ManagedRuntimeStatus.runningHealthy,
      lastVerifiedAt: DateTime.now(),
    );
    await _repo.saveProvider(created);
    return created;
  }

  /// Acquires a multi-file Hugging Face repository (e.g. a Diffusers image
  /// model like Z-Image-Turbo or FLUX.2 Klein) preserving its exact relative
  /// folder layout (`model_index.json`, `transformer/*.safetensors`, `vae/*`,
  /// `tokenizer/*`), and registers it as ONE unified model in the Workspace
  /// Model Registry with verified modality capabilities and automatic
  /// under-the-hood runtime association.
  Future<WorkspaceModel?> acquireHuggingFaceRepository({
    required Workspace workspace,
    required String repoId,
    required List<RemoteModelArtifact> files,
    required String targetDirectory,
    HfRepoMetadata? metadata,
    String revision = 'main',
    String? authToken,
  }) async {
    final cleanRepo = repoId.trim();
    if (cleanRepo.isEmpty || files.isEmpty) return null;

    final resolvedTargetDir = targetDirectory.trim().isNotEmpty
        ? targetDirectory.trim()
        : await _acq.defaultModelsDirectory(workspace);
    final safeDirName = cleanRepo.replaceAll(RegExp(r'[^a-zA-Z0-9._\-]'), '__');
    final repoDir = p.join(resolvedTargetDir, safeDirName);

    // Prevent duplicate concurrent downloads of the same repository!
    final alreadyActive = state.downloads.any(
      (d) =>
          d.status.isActive &&
          (d.repoId.toLowerCase() == cleanRepo.toLowerCase() ||
              d.targetDirectory.toLowerCase() == repoDir.toLowerCase()),
    );
    if (alreadyActive) return null;

    final displayName = cleanRepo.contains('/')
        ? cleanRepo.split('/').last
        : cleanRepo;
    final totalBytes = files.fold<int>(0, (acc, f) => acc + f.sizeBytes);
    final detectedFormat = files.any(
      (f) => f.path.toLowerCase().endsWith('.gguf'),
    )
        ? ModelFormat.gguf
        : files.any((f) => f.path.toLowerCase().endsWith('.onnx'))
        ? ModelFormat.onnx
        : ModelFormat.safetensors;

    final taskId = _uuid.v4();
    final task = ModelDownloadTask(
      id: taskId,
      workspaceId: workspaceId,
      source: ModelAcquisitionSource.huggingFace,
      repoId: cleanRepo,
      modelName: displayName,
      variant: '${files.length} repository file(s)',
      format: detectedFormat,
      quantization: metadata?.precision ?? '',
      downloadUrl: files.first.downloadUrl,
      targetDirectory: repoDir,
      totalBytes: totalBytes,
      statusDetail: 'Downloading 0/${files.length} files…',
      canResume: true,
      isMultiFileRepo: true,
      revision: revision,
    );
    // Replace any stale paused/failed/cancelled entry for this same repo.
    final remaining = state.downloads
        .where(
          (d) =>
              d.status.isActive ||
              (d.repoId.toLowerCase() != cleanRepo.toLowerCase() &&
                  d.targetDirectory.toLowerCase() != repoDir.toLowerCase()),
        )
        .toList(growable: false);
    state = state.copyWith(downloads: [task, ...remaining]);
    _persistDownloads(force: true);

    bool isPermanentDownloadError(Object err) {
      final msg = err.toString().toLowerCase();
      return msg.contains('401') ||
          msg.contains('403') ||
          msg.contains('insufficient disk space') ||
          msg.contains('checksum mismatch') ||
          msg.contains('404');
    }

    final completer = Completer<WorkspaceModel?>();
    _enqueueDownload(taskId, () async {
      try {
        var cumulativeBytes = 0;
        final savedManifest = <String>[];
        for (var repoAttempt = 0; repoAttempt < 4; repoAttempt++) {
          cumulativeBytes = 0;
          savedManifest.clear();
          try {
            for (var idx = 0; idx < files.length; idx++) {
              if (_pausedRepoTaskIds.contains(taskId)) {
                _updateTask(
                  taskId,
                  (t) => t.copyWith(
                    status: DownloadStatus.paused,
                    statusDetail: 'Paused — click Resume to continue.',
                    speedBytesPerSec: 0,
                    etaSeconds: () => null,
                    canResume: true,
                  ),
                );
                completer.complete(null);
                return;
              }
              if (_cancelledRepoTaskIds.contains(taskId)) {
                completer.complete(null);
                return;
              }
              final f = files[idx];
              // Skip files already completely downloaded on disk (resume support).
              final safeSegments = f.path
                  .replaceAll('\\', '/')
                  .split('/')
                  .where((s) => s.isNotEmpty && s != '.' && s != '..')
                  .toList(growable: false);
              final existingFinal = safeSegments.isEmpty
                  ? null
                  : File(p.joinAll([repoDir, ...safeSegments]));
              final existingPart = existingFinal == null
                  ? null
                  : File('${existingFinal.path}.part');
              if (existingFinal != null &&
                  existingFinal.existsSync() &&
                  !(existingPart?.existsSync() ?? false)) {
                final onDiskSize = existingFinal.lengthSync();
                if (f.sizeBytes <= 0 || onDiskSize >= f.sizeBytes) {
                  cumulativeBytes += onDiskSize;
                  savedManifest.add(f.path);
                  _updateTask(
                    taskId,
                    (t) => t.copyWith(
                      status: DownloadStatus.downloading,
                      downloadedBytes: cumulativeBytes,
                      statusDetail:
                          'Resuming (${idx + 1}/${files.length}): ${f.name} already on disk',
                    ),
                  );
                  continue;
                }
              }
              final subTaskId = '$taskId-$idx';
              _activeSubDownloadIds[taskId] = subTaskId;
              final fileTask = ModelDownloadTask(
                id: subTaskId,
                workspaceId: workspaceId,
                source: ModelAcquisitionSource.huggingFace,
                repoId: cleanRepo,
                modelName: displayName,
                variant: f.path,
                format: f.format,
                quantization: f.quantization,
                downloadUrl: f.downloadUrl,
                targetDirectory: repoDir,
                totalBytes: f.sizeBytes,
                expectedSha256: f.sha256,
              );
              String? subError;
              final saved = await _acq.downloadArtifact(
                workspace: workspace,
                task: fileTask,
                authToken: authToken,
                onUpdate: (fn) {
                  if (_pausedRepoTaskIds.contains(taskId) ||
                      _cancelledRepoTaskIds.contains(taskId)) {
                    return;
                  }
                  final updated = fn(fileTask);
                  if (updated.errorMessage != null &&
                      updated.errorMessage!.trim().isNotEmpty) {
                    subError = updated.errorMessage!.trim();
                  }
                  final isVerifying =
                      updated.status == DownloadStatus.verifying;
                  final isRecovering = updated.statusDetail
                      .toLowerCase()
                      .contains('stalled');
                  final detail = isVerifying
                      ? 'Verifying ${idx + 1}/${files.length}: ${f.name} (SHA-256)…'
                      : isRecovering
                      ? '${idx + 1}/${files.length} ${f.name}: ${updated.statusDetail}'
                      : 'Downloading ${idx + 1}/${files.length}: ${f.name}';
                  final totalDone = cumulativeBytes + updated.downloadedBytes;
                  final remBytes = totalBytes > totalDone
                      ? totalBytes - totalDone
                      : 0;
                  final overallEta =
                      updated.speedBytesPerSec > 10 && remBytes > 0
                      ? (remBytes / updated.speedBytesPerSec).round()
                      : null;
                  _updateTask(
                    taskId,
                    (t) => t.copyWith(
                      status: isVerifying
                          ? DownloadStatus.verifying
                          : DownloadStatus.downloading,
                      downloadedBytes: totalDone,
                      speedBytesPerSec: isVerifying
                          ? 0
                          : updated.speedBytesPerSec,
                      etaSeconds: () => isVerifying ? null : overallEta,
                      statusDetail: detail,
                    ),
                  );
                },
              );
              if (_pausedRepoTaskIds.contains(taskId)) {
                _updateTask(
                  taskId,
                  (t) => t.copyWith(
                    status: DownloadStatus.paused,
                    statusDetail: 'Paused — click Resume to continue.',
                    speedBytesPerSec: 0,
                    etaSeconds: () => null,
                    canResume: true,
                  ),
                );
                completer.complete(null);
                return;
              }
              if (_cancelledRepoTaskIds.contains(taskId)) {
                completer.complete(null);
                return;
              }
              if (saved == null) {
                throw Exception(
                  subError != null
                      ? '${f.path}: $subError'
                      : 'Failed to download ${f.path} from $cleanRepo.',
                );
              }
              cumulativeBytes += f.sizeBytes > 0
                  ? f.sizeBytes
                  : (File(saved).existsSync() ? File(saved).lengthSync() : 0);
              savedManifest.add(f.path);
            }
            break; // All files succeeded
          } catch (attemptErr) {
            if (_pausedRepoTaskIds.contains(taskId) ||
                _cancelledRepoTaskIds.contains(taskId) ||
                isPermanentDownloadError(attemptErr) ||
                repoAttempt == 3) {
              rethrow;
            }
            final waitSec = 3 * (repoAttempt + 1);
            _updateTask(
              taskId,
              (t) => t.copyWith(
                status: DownloadStatus.downloading,
                speedBytesPerSec: 0,
                etaSeconds: () => null,
                statusDetail:
                    'Connection interrupted — auto-retrying (${repoAttempt + 1}/3) in ${waitSec}s…',
              ),
            );
            await Future<void>.delayed(Duration(seconds: waitSec));
            if (_pausedRepoTaskIds.contains(taskId) ||
                _cancelledRepoTaskIds.contains(taskId)) {
              completer.complete(null);
              return;
            }
          }
        }

        _updateTask(
          taskId,
          (t) => t.copyWith(
            status: DownloadStatus.completed,
            downloadedBytes: totalBytes > 0 ? totalBytes : cumulativeBytes,
            statusDetail: 'Acquired ${files.length} file(s).',
          ),
        );

        final capProfile =
            metadata?.capabilityProfile ??
            ModelCapabilityClassifier.classify(
              repoOrIdentifier: cleanRepo,
              pipelineTag: metadata?.pipelineTag ?? '',
              pipelineClassName: metadata?.pipelineClassName ?? '',
              architecture: metadata?.architecture ?? '',
              tags: metadata?.tags ?? const [],
              filePaths: savedManifest,
            );
        final modalityCaps = capProfile.toModalityCapabilities();
        final isImageGen = modalityCaps.contains(
          ModelModalityCapability.imageGeneration,
        );
        final linkedEngine = isImageGen
            ? await _ensureManagedRuntimeConnection()
            : null;

        final existing = state.models
            .where(
              (m) =>
                  m.localPath == repoDir ||
                  (m.sourceRepo.toLowerCase() == cleanRepo.toLowerCase() &&
                      m.format == detectedFormat),
            )
            .firstOrNull;
        final modelId = existing?.id ?? _uuid.v4();
        final registered = WorkspaceModel(
          id: modelId,
          workspaceId: workspaceId,
          name: existing?.name ?? displayName,
          modelIdentifier: cleanRepo,
          variant: '${files.length} repository file(s)',
          category: ModelCategory.localArtifact,
          source: ModelAcquisitionSource.huggingFace,
          format: detectedFormat,
          quantization: metadata?.precision ?? '',
          sourceRepo: cleanRepo,
          revision: metadata?.commitSha.isNotEmpty == true
              ? metadata!.commitSha
              : revision,
          architecture: metadata?.pipelineClassName.isNotEmpty == true
              ? metadata!.pipelineClassName
              : (metadata?.architecture ?? ''),
          parameterCount: metadata?.parameterCount ?? '',
          license: metadata?.license ?? '',
          localPath: repoDir,
          manifestJson: jsonEncode(savedManifest),
          capabilitiesJson: ModelModalityCapability.encodeSet(modalityCaps),
          providerConnectionId: linkedEngine?.id,
          validationStatus: 'verified',
          validationNotes:
              'Acquired complete repository (${files.length} file(s)) into $repoDir.',
          inferenceStatus: InferenceConfigStatus.configurationRequired,
          inferenceNotes: isImageGen
              ? 'Associated with ANTIC Managed Runtime under the hood. Load or generate in Playground to mark Ready.'
              : 'Repository acquired. Configure a compatible runtime to mark Ready.',
          metadataVerified: metadata?.verified ?? false,
          sizeBytes: cumulativeBytes > 0 ? cumulativeBytes : totalBytes,
          createdAt: existing?.createdAt ?? DateTime.now(),
        );
        await _repo.saveModel(registered);
        await _load();
        completer.complete(registered);
      } catch (e) {
        _updateTask(
          taskId,
          (t) => t.copyWith(
            status: DownloadStatus.failed,
            errorMessage: () => '$e',
          ),
        );
        completer.complete(null);
      } finally {
        _activeSubDownloadIds.remove(taskId);
        _pausedRepoTaskIds.remove(taskId);
        _cancelledRepoTaskIds.remove(taskId);
      }
    });
    return completer.future;
  }

  /// Loads and validates an image-generation model in ANTIC's managed runtime
  /// under the hood, updating its status honestly (Loading -> Ready / Error).
  Future<WorkspaceModel> loadAndValidateImageModel(WorkspaceModel model) async {
    final mgr = ref.read(managedRuntimeManagerProvider);
    final conn = await _ensureManagedRuntimeConnection();
    await _repo.saveModel(
      model.copyWith(
        providerConnectionId: () => conn.id,
        inferenceStatus: InferenceConfigStatus.loading,
        inferenceNotes: 'Loading model into ANTIC Managed Runtime…',
      ),
    );
    await _load();
    try {
      final targetPath = model.localPath.isNotEmpty
          ? model.localPath
          : model.modelIdentifier;
      final remoteDiffusers = await _prepareRemoteDiffusersHost(
        conn.endpointUrl,
      );
      String backendLabel;
      if (remoteDiffusers != null) {
        await mgr.loadAndValidateModel(
          modelPath: targetPath,
          remoteEndpointUrl: remoteDiffusers.proxyBaseUrl,
          extraHeaders: remoteDiffusers.headers,
        );
        backendLabel = 'Remote Host GPU Worker';
      } else {
        if (kIsWeb) {
          throw Exception(
            'Managed Diffusers runtime requires a connected desktop Host server on Web.',
          );
        }
        await mgr.installOrReuse();
        await mgr.start();
        await mgr.loadAndValidateModel(modelPath: targetPath);
        backendLabel = mgr.state.backend.label;
      }
      final readyModel = model.copyWith(
        providerConnectionId: () => conn.id,
        inferenceStatus: InferenceConfigStatus.ready,
        inferenceNotes:
            'Loaded and verified on ANTIC Managed Runtime ($backendLabel).',
      );
      await _repo.saveModel(readyModel);
      await _load();
      return readyModel;
    } catch (e) {
      final errModel = model.copyWith(
        providerConnectionId: () => conn.id,
        inferenceStatus: InferenceConfigStatus.unavailable,
        inferenceNotes:
            'Failed to load model: ${e.toString().replaceFirst('Exception: ', '')}',
      );
      await _repo.saveModel(errModel);
      await _load();
      return errModel;
    }
  }

  Future<void> unloadManagedRuntimeModel() async {
    await ref.read(managedRuntimeManagerProvider).stop();
  }

  Future<ProviderConnection> _ensureOllamaConnection(
    String endpointUrl, {
    List<ProviderConnection>? existing,
  }) async {
    final base = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    final list = existing ?? await _repo.listProviders(workspaceId);
    final match = list
        .where(
          (p) =>
              p.kind == ProviderKind.ollama &&
              p.endpointUrl.trim().replaceAll(RegExp(r'/$'), '') == base,
        )
        .firstOrNull;
    if (match != null) return match;

    final host = Uri.tryParse(base)?.host ?? 'local';
    final created = ProviderConnection(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      kind: ProviderKind.ollama,
      name: 'Ollama ($host)',
      endpointUrl: base,
      requestTemplate: ProviderRequestTemplateKind.ollamaChat,
      templateConfigJson: jsonEncode(
        ProviderTemplateConfig.defaultsFor(
          ProviderRequestTemplateKind.ollamaChat,
        ).toJson(),
      ),
      isConnected: true,
      lastVerifiedAt: DateTime.now(),
    );
    await _repo.saveProvider(created);
    return created;
  }

  void pauseDownload(String taskId) {
    _pausedRepoTaskIds.add(taskId);
    final subId = _activeSubDownloadIds[taskId];
    if (subId != null) {
      _acq.pauseDownload(subId);
    }
    _acq.pauseDownload(taskId);
    _updateTask(
      taskId,
      (t) => t.copyWith(
        status: DownloadStatus.paused,
        statusDetail: 'Paused — click Resume to continue.',
        speedBytesPerSec: 0,
        etaSeconds: () => null,
        canResume: true,
      ),
    );
  }

  void cancelDownload(String taskId) {
    _cancelledRepoTaskIds.add(taskId);
    final subId = _activeSubDownloadIds[taskId];
    if (subId != null) {
      _acq.cancelDownload(subId);
    }
    _acq.cancelDownload(taskId);
    final task = state.downloads.where((t) => t.id == taskId).firstOrNull;
    // Immediately remove the cancelled download card and persist.
    state = state.copyWith(
      downloads: state.downloads
          .where((t) => t.id != taskId)
          .toList(growable: false),
    );
    _persistDownloads(force: true);
    // Clean up partial .part files on disk asynchronously.
    if (!kIsWeb && task != null && task.targetDirectory.isNotEmpty) {
      unawaited(_cleanupPartialFiles(task));
    }
  }

  Future<void> _cleanupPartialFiles(ModelDownloadTask task) async {
    try {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (task.targetFilePath.isNotEmpty) {
        final part = File('${task.targetFilePath}.part');
        if (await part.exists()) await part.delete();
        for (var s = 0; s < 8; s++) {
          final seg = File('${task.targetFilePath}.part.seg$s');
          if (await seg.exists()) await seg.delete();
        }
        return;
      }
      if (task.targetDirectory.isEmpty) return;

      // Resolve the exact repo subfolder (never delete the parent `models/` root).
      Directory? repoDir;
      if (task.isMultiFileRepo && task.repoId.isNotEmpty) {
        final safeRepo = task.repoId.replaceAll(
          RegExp(r'[^a-zA-Z0-9._-]+'),
          '__',
        );
        final direct = Directory(task.targetDirectory);
        if (p.basename(direct.path).toLowerCase() == safeRepo.toLowerCase()) {
          repoDir = direct;
        } else {
          final nested = Directory(p.join(task.targetDirectory, safeRepo));
          if (await nested.exists()) repoDir = nested;
        }
      }

      if (repoDir != null && await repoDir.exists()) {
        final repoPathLower = repoDir.path.toLowerCase();
        final registered = state.models.any(
          (m) => m.localPath.toLowerCase() == repoPathLower,
        );
        if (!registered) {
          await repoDir.delete(recursive: true);
          return;
        }
      }

      final dir = repoDir ?? Directory(task.targetDirectory);
      if (!await dir.exists()) return;
      await for (final entity in dir.list(recursive: true)) {
        if (entity is File &&
            (entity.path.endsWith('.part') ||
                entity.path.contains('.part.seg'))) {
          await entity.delete();
        }
      }
    } catch (_) {}
  }

  void dismissFailedDownloads() {
    final failed = state.downloads
        .where((t) => t.status == DownloadStatus.failed)
        .toList(growable: false);
    state = state.copyWith(
      downloads: state.downloads
          .where((t) => t.status != DownloadStatus.failed)
          .toList(growable: false),
    );
    _persistDownloads(force: true);
    if (!kIsWeb) {
      for (final task in failed) {
        unawaited(_cleanupPartialFiles(task));
      }
    }
  }

  void dismissDownload(String taskId, {bool deletePartialFiles = true}) {
    final task = state.downloads.where((t) => t.id == taskId).firstOrNull;
    state = state.copyWith(
      downloads: state.downloads
          .where((t) => t.id != taskId)
          .toList(growable: false),
    );
    _persistDownloads(force: true);
    if (deletePartialFiles && !kIsWeb && task != null) {
      unawaited(_cleanupPartialFiles(task));
    }
  }

  Future<void> retryDownload(
    Workspace workspace,
    ModelDownloadTask task,
  ) async {
    dismissDownload(task.id, deletePartialFiles: false);
    if (task.source == ModelAcquisitionSource.ollamaLibrary) {
      return startOllamaPull(
        workspace: workspace,
        endpointUrl: task.targetDirectory,
        modelIdentifier: task.modelName,
      );
    }
    if (task.isMultiFileRepo &&
        task.source == ModelAcquisitionSource.huggingFace &&
        task.repoId.isNotEmpty) {
      try {
        final allFiles = await _acq.listHuggingFaceFiles(
          task.repoId,
          revision: task.revision,
        );
        final files = ModelAcquisitionService.selectEssentialDiffusersFiles(
          allFiles,
          repoId: task.repoId,
        );
        final meta = await _acq
            .inspectHuggingFaceRepo(
              task.repoId,
              revision: task.revision,
              knownFiles: [for (final f in files) f.path],
            )
            .catchError((_) => HfRepoMetadata(repoId: task.repoId));
        final modelsRoot = await _acq.defaultModelsDirectory(workspace);
        await acquireHuggingFaceRepository(
          workspace: workspace,
          repoId: task.repoId,
          files: files,
          targetDirectory: modelsRoot,
          metadata: meta,
          revision: task.revision,
        );
        return;
      } catch (e) {
        final failed = task.copyWith(
          status: DownloadStatus.failed,
          errorMessage: () => 'Could not resume ${task.repoId}: $e',
        );
        state = state.copyWith(downloads: [failed, ...state.downloads]);
        _persistDownloads(force: true);
        return;
      }
    }
    return startArtifactDownload(
      workspace: workspace,
      source: task.source,
      repoId: task.repoId,
      modelName: task.modelName,
      variant: task.variant,
      format: task.format,
      quantization: task.quantization,
      downloadUrl: task.downloadUrl,
      targetDirectory: task.targetDirectory,
      totalBytes: task.totalBytes,
      expectedSha256: task.expectedSha256,
    );
  }

  // ── Model Playground (strictly separate from Agent Conversations) ─────────

  Future<void> clearActivePlaygroundConversation() async {
    if (!ref.mounted) return;
    state = state.copyWith(
      activePlaygroundConvId: () => null,
      activePlaygroundMessages: const [],
      playgroundError: () => null,
    );
  }

  Future<void> selectPlaygroundConversation(String convId) async {
    final msgs = await _repo.listPlaygroundMessages(convId);
    if (!ref.mounted) return;
    final nextUnread = {...state.unreadPlaygroundConvIds}..remove(convId);
    state = state.copyWith(
      activePlaygroundConvId: () => convId,
      activePlaygroundMessages: msgs,
      unreadPlaygroundConvIds: nextUnread,
      playgroundError: () => null,
    );
  }

  Future<void> updateToolPolicy(PlaygroundToolPermissionPolicy policy) async {
    state = state.copyWith(toolPolicy: policy);
    try {
      await ref
          .read(agentRepositoryProvider)
          .writeStudioPref(
            workspaceId,
            'playground_tool_policy',
            policy.encode(),
          );
    } catch (_) {}
  }

  Future<void> setConversationMode(String convId, PlaygroundMode mode) async {
    final current = state.playgroundConversations
        .where((c) => c.id == convId)
        .firstOrNull;
    if (current == null || current.mode == mode) return;
    await _repo.savePlaygroundConversation(
      current.copyWith(mode: mode, updatedAt: DateTime.now()),
    );
    await _load();
  }

  Future<String> createPlaygroundConversation({
    required String modelId,
    String title = 'New Model Chat',
    String systemPrompt = '',
    double temperature = 0.7,
    double topP = 0.95,
    int maxTokens = 2048,
    String reasoningEffort = '',
    PlaygroundMode mode = PlaygroundMode.agentic,
  }) async {
    final id = _uuid.v4();
    await _repo.savePlaygroundConversation(
      ModelPlaygroundConversation(
        id: id,
        workspaceId: workspaceId,
        modelId: modelId,
        title: title,
        systemPrompt: systemPrompt,
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        reasoningEffort: reasoningEffort,
        mode: mode,
        updatedAt: DateTime.now(),
      ),
    );
    await _load();
    await selectPlaygroundConversation(id);
    return id;
  }

  /// Persists per-conversation model & generation settings (and supports
  /// switching models mid-conversation without losing message history).
  Future<void> updatePlaygroundConversationSettings({
    required String convId,
    String? modelId,
    String? systemPrompt,
    double? temperature,
    double? topP,
    int? maxTokens,
    String? reasoningEffort,
  }) async {
    final current = state.playgroundConversations
        .where((c) => c.id == convId)
        .firstOrNull;
    if (current == null) return;
    await _repo.savePlaygroundConversation(
      current.copyWith(
        modelId: modelId ?? current.modelId,
        systemPrompt: systemPrompt ?? current.systemPrompt,
        temperature: temperature ?? current.temperature,
        topP: topP ?? current.topP,
        maxTokens: maxTokens ?? current.maxTokens,
        reasoningEffort: reasoningEffort ?? current.reasoningEffort,
        updatedAt: DateTime.now(),
      ),
    );
    await _load();
  }

  Future<void> renamePlaygroundConversation(
    String convId,
    String newTitle,
  ) async {
    final trimmed = newTitle.trim();
    if (trimmed.isEmpty) return;
    var current = state.playgroundConversations
        .where((c) => c.id == convId)
        .firstOrNull;
    if (current == null) {
      final all = await _repo.listPlaygroundConversations(workspaceId);
      current = all.where((c) => c.id == convId).firstOrNull;
    }
    if (current == null) return;
    final updated = current.copyWith(title: trimmed, updatedAt: DateTime.now());
    await _repo.savePlaygroundConversation(updated);
    if (ref.mounted) {
      final nextList = [
        for (final c in state.playgroundConversations)
          if (c.id == convId) updated else c,
      ];
      state = state.copyWith(playgroundConversations: nextList);
    }
    await _load();
  }

  static bool _isDefaultChatTitle(String title) {
    final t = title.trim().toLowerCase();
    return t.isEmpty ||
        t == 'new model chat' ||
        t == 'new chat' ||
        t == 'untitled';
  }

  Future<void> deletePlaygroundConversation(String convId) async {
    _playgroundCancels.remove(convId)?.cancel('Conversation deleted');
    _clearConvStreamState(convId);
    _persistActivePlaygroundConvs(_playgroundCancels.keys.toSet());
    await _repo.deletePlaygroundConversation(convId);
    if (!ref.mounted) return;
    if (state.activePlaygroundConvId == convId) {
      state = state.copyWith(
        activePlaygroundConvId: () => null,
        activePlaygroundMessages: const [],
      );
    }
    await _load();
  }

  final Map<String, ({String? text, String? reasoning, bool relayToPeers})>
  _pendingConvStreamBuffers = {};
  final Map<String, Timer> _pendingConvStreamTimers = {};

  void _flushPendingConvStream(String convId) {
    _pendingConvStreamTimers.remove(convId)?.cancel();
    final pending = _pendingConvStreamBuffers.remove(convId);
    if (pending == null || !ref.mounted) return;
    _applyConvStreamStateNow(
      convId,
      text: pending.text,
      reasoning: pending.reasoning,
      relayToPeers: pending.relayToPeers,
    );
  }

  void _setConvStreamState(
    String convId, {
    String? text,
    String? reasoning,
    String? Function()? mediaStatus,
    String? Function()? mediaPartial,
    List<PlaygroundToolExecutionRecord>? tools,
    bool? sending,
    DateTime? startedAt,
    bool relayToPeers = true,
  }) {
    if (!ref.mounted) return;
    final isPureTokenDelta =
        sending == null &&
        tools == null &&
        mediaStatus == null &&
        mediaPartial == null &&
        startedAt == null &&
        (text != null || reasoning != null);
    if (isPureTokenDelta) {
      final prev = _pendingConvStreamBuffers[convId];
      _pendingConvStreamBuffers[convId] = (
        text: text ?? prev?.text,
        reasoning: reasoning ?? prev?.reasoning,
        relayToPeers: relayToPeers || (prev?.relayToPeers ?? false),
      );
      _pendingConvStreamTimers[convId] ??= Timer(
        const Duration(milliseconds: 45),
        () => _flushPendingConvStream(convId),
      );
      return;
    }
    _pendingConvStreamTimers.remove(convId)?.cancel();
    final pending = _pendingConvStreamBuffers.remove(convId);
    _applyConvStreamStateNow(
      convId,
      text: text ?? pending?.text,
      reasoning: reasoning ?? pending?.reasoning,
      mediaStatus: mediaStatus,
      mediaPartial: mediaPartial,
      tools: tools,
      sending: sending,
      startedAt: startedAt,
      relayToPeers: relayToPeers,
    );
  }

  void _applyConvStreamStateNow(
    String convId, {
    String? text,
    String? reasoning,
    String? Function()? mediaStatus,
    String? Function()? mediaPartial,
    List<PlaygroundToolExecutionRecord>? tools,
    bool? sending,
    DateTime? startedAt,
    bool relayToPeers = true,
  }) {
    if (!ref.mounted) return;
    final nextSending = sending == true
        ? {...state.sendingPlaygroundConvIds, convId}
        : (sending == false
              ? ({...state.sendingPlaygroundConvIds}..remove(convId))
              : null);
    final nextText = text != null
        ? {...state.streamingTextByConv, convId: text}
        : null;
    final nextReason = reasoning != null
        ? {...state.streamingReasoningByConv, convId: reasoning}
        : null;
    final nextStarted = startedAt != null
        ? {...state.thinkingStartedAtByConv, convId: startedAt}
        : null;
    Map<String, String>? nextMediaStatus;
    if (mediaStatus != null) {
      final v = mediaStatus();
      nextMediaStatus = {...state.streamingMediaStatusByConv};
      if (v == null || v.isEmpty) {
        nextMediaStatus.remove(convId);
      } else {
        nextMediaStatus[convId] = v;
      }
    }
    Map<String, String>? nextMediaPartial;
    if (mediaPartial != null) {
      final v = mediaPartial();
      nextMediaPartial = {...state.streamingMediaPartialByConv};
      if (v == null || v.isEmpty) {
        nextMediaPartial.remove(convId);
      } else {
        nextMediaPartial[convId] = v;
      }
    }
    state = state.copyWith(
      sendingPlaygroundConvIds: nextSending,
      streamingTextByConv: nextText,
      streamingReasoningByConv: nextReason,
      streamingMediaStatusByConv: nextMediaStatus,
      streamingMediaPartialByConv: nextMediaPartial,
      thinkingStartedAtByConv: nextStarted,
      liveToolTimelineByConv: tools != null
          ? {...state.liveToolTimelineByConv, convId: tools}
          : null,
    );
    if (relayToPeers && (text != null || reasoning != null || tools != null)) {
      final now = DateTime.now();
      final last = _lastPlaygroundRelayAt[convId];
      if (tools != null ||
          last == null ||
          now.difference(last).inMilliseconds >= 120) {
        _lastPlaygroundRelayAt[convId] = now;
        final started = state.thinkingStartedAtByConv[convId] ?? now;
        final liveTools = state.liveToolTimelineByConv[convId];
        WorkspaceSyncBus.instance.emitLocalStreamDelta(
          LiveAgentStreamSnapshot(
            workspaceId: workspaceId,
            agentId: '__playground__',
            conversationId: convId,
            reasoning: state.streamingReasoningByConv[convId] ?? '',
            text: state.streamingTextByConv[convId] ?? '',
            startedAtMs: started.millisecondsSinceEpoch,
            done: false,
            tools: liveTools == null || liveTools.isEmpty
                ? null
                : [for (final r in liveTools) r.toJson()],
          ),
        );
      }
    }
  }

  void _clearConvStreamState(
    String convId, {
    bool markUnreadIfNotActive = false,
    List<ModelPlaygroundMessage>? refreshedMessages,
    String? Function()? playgroundError,
  }) {
    _pendingConvStreamTimers.remove(convId)?.cancel();
    _pendingConvStreamBuffers.remove(convId);
    if (!ref.mounted) return;
    final nextSending = {...state.sendingPlaygroundConvIds}..remove(convId);
    final nextText = {...state.streamingTextByConv}..remove(convId);
    final nextReason = {...state.streamingReasoningByConv}..remove(convId);
    final nextMediaStatus = {...state.streamingMediaStatusByConv}..remove(convId);
    final nextMediaPartial = {...state.streamingMediaPartialByConv}..remove(convId);
    final nextStarted = {...state.thinkingStartedAtByConv}..remove(convId);
    final nextTools = {...state.liveToolTimelineByConv}..remove(convId);
    final isViewing = state.activePlaygroundConvId == convId;
    final nextUnread = {...state.unreadPlaygroundConvIds};
    if (markUnreadIfNotActive && !isViewing) {
      nextUnread.add(convId);
    }
    state = state.copyWith(
      activePlaygroundMessages: isViewing ? refreshedMessages : null,
      sendingPlaygroundConvIds: nextSending,
      unreadPlaygroundConvIds: nextUnread,
      streamingTextByConv: nextText,
      streamingReasoningByConv: nextReason,
      streamingMediaStatusByConv: nextMediaStatus,
      streamingMediaPartialByConv: nextMediaPartial,
      thinkingStartedAtByConv: nextStarted,
      liveToolTimelineByConv: nextTools,
      pendingApproval: () => null,
      playgroundError: playgroundError,
    );
  }

  Future<void> refresh() => _load();

  void clearPlaygroundError() {
    if (!ref.mounted) return;
    state = state.copyWith(playgroundError: () => null);
  }

  void cancelPlaygroundStream([String? convId]) {
    final target = convId ?? state.activePlaygroundConvId;
    if (target == null) return;
    final token = _playgroundCancels[target];
    if (token != null) {
      // Let sendPlaygroundPrompt's catch block preserve partial streamed
      // reasoning/text to SQLite before clearing streaming state.
      token.cancel('Stopped by user');
      return;
    }
    if (kIsWeb) {
      unawaited(() async {
        final ws = await ref
            .read(workspaceRepositoryProvider)
            .findById(workspaceId);
        await HostExecutionClient.cancelExecution(
          prefsStore: ref.read(appPrefsStoreProvider),
          workspace: ws,
          workspaceId: workspaceId,
          kind: 'playground',
          conversationId: target,
        );
      }());
    }
    _clearConvStreamState(target);
    _persistActivePlaygroundConvs(
      state.sendingPlaygroundConvIds.where((id) => id != target).toSet(),
    );
  }

  Future<void> sendPlaygroundPrompt({
    required WorkspaceModel model,
    required String prompt,
    required String systemPrompt,
    required double temperature,
    double topP = 0.95,
    int maxTokens = 2048,
    String reasoningEffort = '',
    List<PlaygroundAttachment> attachments = const [],
    PlaygroundMode mode = PlaygroundMode.agentic,
    String? workspaceRootPath,
    String? userName,
    String? workspaceName,
    PlaygroundImageParams? imageParams,
    String? conversationIdOverride,
    String? openingGreeting,
  }) async {
    final text = prompt.trim();
    if (text.isEmpty && attachments.isEmpty) return;

    var convId = conversationIdOverride ?? state.activePlaygroundConvId;
    if (convId == null) {
      convId = await createPlaygroundConversation(
        modelId: model.id,
        title: 'New Chat',
        systemPrompt: systemPrompt,
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        reasoningEffort: reasoningEffort,
        mode: mode,
      );
    } else {
      await updatePlaygroundConversationSettings(
        convId: convId,
        modelId: model.id,
        systemPrompt: systemPrompt,
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        reasoningEffort: reasoningEffort,
      );
    }

    // On Flutter Web connected to an ANTIC Desktop Host (`hostExecution: true`),
    // submit text/agentic turns directly to the Desktop Host so inference runs
    // 100% locally on the Host. If the browser loses Wi-Fi or Cloudflare drops,
    // Desktop NEVER stops thinking and the browser catches up on reconnect!
    final preCheckProvider = model.providerConnectionId == null
        ? null
        : state.providers
              .where((p) => p.id == model.providerConnectionId)
              .firstOrNull;
    final isImageLikeModel = ModelCapabilitiesResolver.resolve(
      model,
      connection: preCheckProvider,
    ).supports(ModelModalityCapability.imageGeneration);
    if (kIsWeb && !isImageLikeModel && attachments.isEmpty) {
      final ws = await ref
          .read(workspaceRepositoryProvider)
          .findById(workspaceId)
          .catchError((_) => null);
      final prefsStore = ref.read(appPrefsStoreProvider);
      if (await HostExecutionClient.supportsHostExecution(
        prefsStore: prefsStore,
        workspace: ws,
      )) {
        try {
          state = state.copyWith(
            sendingPlaygroundConvIds: {...state.sendingPlaygroundConvIds, convId},
            streamingTextByConv: {...state.streamingTextByConv, convId: ''},
            streamingReasoningByConv: {
              ...state.streamingReasoningByConv,
              convId: '',
            },
            thinkingStartedAtByConv: {
              ...state.thinkingStartedAtByConv,
              convId: DateTime.now(),
            },
            playgroundError: () => null,
          );
          final res = await HostExecutionClient.submitPlaygroundTurn(
            prefsStore: prefsStore,
            workspace: ws,
            workspaceId: workspaceId,
            payload: {
              'conversationId': convId,
              'modelId': model.id,
              'prompt': text,
              'systemPrompt': systemPrompt,
              'temperature': temperature,
              'topP': topP,
              'maxTokens': maxTokens,
              'reasoningEffort': reasoningEffort,
              'mode': mode.name,
              'userName': userName ?? '',
            },
          );
          final hostConvId =
              (res['conversationId']?.toString() ?? '').trim();
          if (hostConvId.isNotEmpty && hostConvId != convId && ref.mounted) {
            state = state.copyWith(activePlaygroundConvId: () => hostConvId);
          }
          return;
        } catch (e) {
          if (ModelProviderGateway.isTransientClientTransportError(e)) {
            if (ref.mounted) {
              _clearConvStreamState(
                convId,
                playgroundError: () =>
                    'Connection to host interrupted — waiting to reconnect…',
              );
            }
            return;
          }
          // Fall back to direct proxy streaming if Host endpoint returned a
          // non-transport error (e.g. 501 Not Implemented).
        }
      }
    }

    final userMsg = ModelPlaygroundMessage(
      id: _uuid.v4(),
      conversationId: convId,
      role: 'user',
      content: text,
      modelRef: model.modelIdentifier,
      attachments: attachments,
      createdAt: DateTime.now(),
    );
    await _repo.addPlaygroundMessage(userMsg);

    Future<void> recordErrorReply(String errMsg) async {
      await _repo.addPlaygroundMessage(
        ModelPlaygroundMessage(
          id: _uuid.v4(),
          conversationId: convId!,
          role: 'error',
          content: errMsg,
          modelRef: model.name,
          createdAt: DateTime.now().add(const Duration(milliseconds: 1)),
        ),
      );
      final afterErr = await _repo.listPlaygroundMessages(convId!);
      _clearConvStreamState(
        convId!,
        markUnreadIfNotActive: true,
        refreshedMessages: afterErr,
        playgroundError: () => errMsg,
      );
    }

    var provider = model.providerConnectionId == null
        ? null
        : state.providers
              .where((p) => p.id == model.providerConnectionId)
              .firstOrNull;
    if (provider == null && model.format == ModelFormat.ollamaBlob) {
      final ep = _extractOllamaEndpoint(model.localPath);
      provider = await _ensureOllamaConnection(ep);
      await _repo.saveModel(
        model.copyWith(providerConnectionId: () => provider!.id),
      );
      await _load();
    }

    // ── Image-Generation Chat Branch (Integrated directly in Model Playground) ──
    final preCaps = ModelCapabilitiesResolver.resolve(
      model,
      connection: provider,
    );
    final isImageGenModel = preCaps.supports(
      ModelModalityCapability.imageGeneration,
    );
    if (isImageGenModel) {
      final refImg = attachments
          .where((a) => a.kind == PlaygroundAttachmentKind.image)
          .firstOrNull;
      if (attachments.isNotEmpty) {
        final issues = ModelCapabilitiesResolver.checkAttachmentCompatibility(
          model: model,
          attachments: attachments,
          connection: provider,
        );
        if (issues.isNotEmpty) {
          await recordErrorReply(issues.first);
          return;
        }
      }
      if (refImg != null && !kIsWeb && !File(refImg.path).existsSync()) {
        await recordErrorReply(
          'Attached reference image "${refImg.name}" could not be found on disk.',
        );
        return;
      }
      final params = imageParams ?? const PlaygroundImageParams();
      final paramErrors =
          ModelSpecificationResolver.validateImageGenerationParams(
            model: model,
            steps: params.steps,
            cfgScale: params.cfgScale,
            negativePrompt: params.negativePrompt,
            batchSize: params.batchSize,
            denoiseStrength: params.denoiseStrength,
            hasReferenceImage: refImg != null,
            connection: provider,
          );
      if (paramErrors.isNotEmpty) {
        await recordErrorReply(paramErrors.join(' '));
        return;
      }

      final updatedHistory = await _repo.listPlaygroundMessages(convId);
      _playgroundCancels[convId]?.cancel('Superseded');
      final cancelToken = CancelToken();
      _playgroundCancels[convId] = cancelToken;

      state = state.copyWith(
        activePlaygroundMessages: state.activePlaygroundConvId == convId
            ? updatedHistory
            : null,
        sendingPlaygroundConvIds: {...state.sendingPlaygroundConvIds, convId},
        unreadPlaygroundConvIds: {...state.unreadPlaygroundConvIds}
          ..remove(convId),
        streamingTextByConv: {
          ...state.streamingTextByConv,
          convId: refImg != null
              ? 'Preparing image-to-image generation…'
              : 'Preparing text-to-image generation…',
        },
        streamingReasoningByConv: {
          ...state.streamingReasoningByConv,
          convId: '',
        },
        playgroundError: () => null,
      );

      try {
        final task = refImg != null
            ? MediaGenerationTask.imageToImage
            : MediaGenerationTask.textToImage;
        final useComfy = provider?.kind == ProviderKind.comfyUi;
        final rootPath =
            (workspaceRootPath != null && workspaceRootPath.trim().isNotEmpty)
            ? workspaceRootPath.trim()
            : (!kIsWeb ? Directory.systemTemp.path : '');

        ({String proxyBaseUrl, Map<String, String> headers, String mediaDir})?
            remoteDiffusers;
        ResolvedProxyEndpoint? remoteComfy;
        if (useComfy) {
          remoteComfy = await _resolveProxyEndpoint(
            provider?.endpointUrl ?? 'http://127.0.0.1:8188',
            kind: ProviderKind.comfyUi,
          );
        } else {
          provider ??= await _ensureManagedRuntimeConnection();
          remoteDiffusers = await _prepareRemoteDiffusersHost(
            provider.endpointUrl,
          );
          if (remoteDiffusers == null && !kIsWeb) {
            final mgr = ref.read(managedRuntimeManagerProvider);
            if (!mgr.state.status.isInstalled) {
              _setConvStreamState(
                convId,
                text: 'Installing ANTIC Managed Runtime under the hood…',
              );
              await mgr.installOrReuse(cancelToken: cancelToken);
            }
          }
        }

        final targetModel = model.localPath.isNotEmpty
            ? model.localPath
            : model.modelIdentifier;
        final req = MediaGenerationRequest(
          task: task,
          backend: useComfy
              ? MediaGenerationBackendKind.comfyUi
              : MediaGenerationBackendKind.anticManagedDiffusers,
          endpointUrl: provider?.endpointUrl ?? 'http://127.0.0.1:18420',
          checkpointName: targetModel,
          prompt: text,
          negativePrompt: params.negativePrompt,
          inputImagePath: refImg?.path,
          width: params.width,
          height: params.height,
          steps: params.steps,
          cfgScale: params.cfgScale,
          seed: params.seed,
          batchSize: params.batchSize,
          denoiseStrength: params.denoiseStrength,
          supportsNegativePrompt: params.supportsNegativePrompt,
        );

        final List<GeneratedMediaItem> outputs;
        if (useComfy) {
          final single = await ref
              .read(comfyUiMediaAdapterProvider)
              .generate(
                workspaceId: workspaceId,
                workspaceRootPath: rootPath,
                modelId: model.id,
                request: req,
                cancelToken: cancelToken,
                remoteProxyBaseUrl: remoteComfy?.proxied == true
                    ? remoteComfy!.endpointUrl
                    : null,
                remoteProxyHeaders: remoteComfy?.proxied == true
                    ? remoteComfy!.headers
                    : const {},
                onProgress: (prog) => _setConvStreamState(
                  convId!,
                  text: '${prog.stage} (${(prog.progress * 100).round()}%)',
                ),
              );
          outputs = [single];
        } else {
          outputs = await ref
              .read(managedDiffusersMediaAdapterProvider)
              .generate(
                workspaceId: workspaceId,
                workspaceRootPath: rootPath,
                modelId: model.id,
                request: req,
                cancelToken: cancelToken,
                remoteProxyBaseUrl: remoteDiffusers?.proxyBaseUrl,
                remoteProxyHeaders: remoteDiffusers?.headers ?? const {},
                remoteOutputDir: remoteDiffusers?.mediaDir,
                onProgress: (prog) {
                  if (ref.mounted) {
                    state = state.copyWith(mediaProgress: () => prog);
                  }
                  _setConvStreamState(
                    convId!,
                    text: '${prog.stage} (${(prog.progress * 100).round()}%)',
                  );
                },
              );
        }
        if (ref.mounted) {
          state = state.copyWith(mediaProgress: () => null);
        }

        final genAttachments = <PlaygroundAttachment>[];
        for (final item in outputs) {
          await _repo.saveGeneratedMedia(item);
          final size = kIsWeb
              ? 0
              : (await File(item.filePath).exists()
                    ? await File(item.filePath).length()
                    : 0);
          genAttachments.add(
            PlaygroundAttachment(
              id: item.id,
              name: p.basename(item.filePath),
              path: item.filePath,
              kind: PlaygroundAttachmentKind.image,
              mimeType: item.mimeType,
              sizeBytes: size,
            ),
          );
        }

        Map<String, dynamic>? runtimeDiag;
        if (outputs.isNotEmpty && outputs.first.paramsJson.isNotEmpty) {
          try {
            final parsed = jsonDecode(outputs.first.paramsJson);
            if (parsed is Map && parsed['diagnostics'] is Map) {
              runtimeDiag = Map<String, dynamic>.from(
                parsed['diagnostics'] as Map,
              );
            }
          } catch (_) {}
        }
        final refConfirmed = runtimeDiag?['reference_image_used'] == true;
        final outDims = runtimeDiag?['output_image_dimensions']?.toString();
        final dimsLabel = (outDims != null && outDims.isNotEmpty)
            ? outDims.replaceAll('x', '×')
            : '${params.width}×${params.height}';
        final seedPart = params.seed != null ? ', seed ${params.seed}' : '';
        final countLabel =
            '${outputs.length} image${outputs.length == 1 ? '' : 's'}';
        final String summaryLine;
        if (task == MediaGenerationTask.imageToImage) {
          if (refConfirmed) {
            summaryLine =
                'Image-to-Image · Generated $countLabel ($dimsLabel, ${params.steps} steps, '
                'strength ${params.denoiseStrength.toStringAsFixed(2)}$seedPart) · reference image applied.';
          } else {
            summaryLine =
                'Image-to-Image requested · Generated $countLabel ($dimsLabel, ${params.steps} steps$seedPart), '
                'but the runtime did not confirm reference-image conditioning.';
          }
        } else {
          summaryLine =
              'Text-to-Image · Generated $countLabel ($dimsLabel, ${params.steps} steps$seedPart).';
        }

        final mediaMsgId = _uuid.v4();
        await _repo.addPlaygroundMessage(
          ModelPlaygroundMessage(
            id: mediaMsgId,
            conversationId: convId,
            role: 'assistant',
            content: summaryLine,
            modelRef: model.name,
            attachments: genAttachments,
            createdAt: DateTime.now(),
          ),
        );
        if (provider != null) {
          try {
            final usageSvc = ref.read(aiUsageServiceProvider);
            final convTitle = state.playgroundConversations
                    .where((c) => c.id == convId)
                    .firstOrNull
                    ?.title ??
                'Image Generation';
            await usageSvc.recordRequestUsage(
              workspaceId: workspaceId,
              taskId: convId,
              taskTitle: convTitle,
              taskCategory: 'media_generation',
              messageId: mediaMsgId,
              model: model,
              provider: provider,
              iterationNumber: 1,
              rawUsage: AnticTokenUsage(
                imageCount: outputs.length,
                providerReported: true,
              ),
              durationMs: 0,
            );
            if (ref.mounted) ref.read(usageRefreshTickProvider.notifier).bump();
          } catch (_) {}
        }

        if (model.inferenceStatus != InferenceConfigStatus.ready) {
          await _repo.saveModel(
            model.copyWith(
              providerConnectionId: () => provider?.id,
              inferenceStatus: InferenceConfigStatus.ready,
              inferenceNotes:
                  'Verified via real image generation (${params.width}×${params.height}).',
            ),
          );
          await _load();
        }

        final after = await _repo.listPlaygroundMessages(convId);
        _clearConvStreamState(
          convId,
          markUnreadIfNotActive: true,
          refreshedMessages: after,
        );
      } catch (e) {
        if (cancelToken.isCancelled) {
          _clearConvStreamState(convId, playgroundError: () => null);
        } else {
          await recordErrorReply(e.toString().replaceFirst('Exception: ', ''));
        }
      } finally {
        if (_playgroundCancels[convId] == cancelToken) {
          _playgroundCancels.remove(convId);
        }
      }
      return;
    }

    if (provider == null) {
      await recordErrorReply(
        'No inference engine linked to "${model.name}". Configure a compatible engine from the Workspace Model Registry or Model Details.',
      );
      return;
    }

    // Validate outgoing attachment compatibility against the model's real capabilities.
    final attachIssues = ModelCapabilitiesResolver.checkAttachmentCompatibility(
      model: model,
      attachments: attachments,
      connection: provider,
    );
    if (attachIssues.isNotEmpty) {
      await recordErrorReply(attachIssues.join(' '));
      return;
    }

    // Validate text/VLM generation parameters without silently clamping.
    final textParamIssues =
        ModelSpecificationResolver.validateTextGenerationParams(
          model: model,
          temperature: temperature,
          topP: topP,
          maxTokens: maxTokens,
          connection: provider,
        );
    if (textParamIssues.isNotEmpty) {
      await recordErrorReply(textParamIssues.join(' '));
      return;
    }

    final updatedHistory = await _repo.listPlaygroundMessages(convId);
    _playgroundCancels[convId]?.cancel('Superseded');
    final cancelToken = CancelToken();
    _playgroundCancels[convId] = cancelToken;

    state = state.copyWith(
      activePlaygroundMessages: state.activePlaygroundConvId == convId
          ? updatedHistory
          : null,
      sendingPlaygroundConvIds: {...state.sendingPlaygroundConvIds, convId},
      unreadPlaygroundConvIds: {...state.unreadPlaygroundConvIds}
        ..remove(convId),
      streamingTextByConv: {...state.streamingTextByConv, convId: ''},
      streamingReasoningByConv: {...state.streamingReasoningByConv, convId: ''},
      thinkingStartedAtByConv: {
        ...state.thinkingStartedAtByConv,
        convId: DateTime.now(),
      },
      liveToolTimelineByConv: {
        ...state.liveToolTimelineByConv,
        convId: const [],
      },
      playgroundError: () => null,
    );
    _persistActivePlaygroundConvs(_playgroundCancels.keys.toSet());

    final caps = ModelCapabilitiesResolver.resolve(model, connection: provider);
    final reasoningCfg =
        caps.supportsReasoning &&
            reasoningEffort.isNotEmpty &&
            reasoningEffort.toLowerCase() != 'off'
        ? AnticReasoningConfig(
            enabled: true,
            effort: reasoningEffort.toLowerCase(),
          )
        : const AnticReasoningConfig(enabled: false);

    try {
      // Build actual multimodal + extracted-document messages from history
      // (skip error bubbles from prior failed turns).
      AgentRepository? agentRepo;
      var wsAgents = const <AgentEntity>[];
      AgentResourcesBundle? rootRes;
      if (mode == PlaygroundMode.agentic) {
        final repo = ref.read(agentRepositoryProvider);
        agentRepo = repo;
        wsAgents = await repo
            .listByWorkspace(workspaceId)
            .catchError((_) => const <AgentEntity>[]);
        final rootAgent = wsAgents
                .where(
                  (a) =>
                      a.type == AgentType.rootOrchestrator ||
                      a.parentId == null,
                )
                .firstOrNull ??
            wsAgents.firstOrNull;
        if (rootAgent != null) {
          try {
            rootRes = await repo.loadResources(rootAgent.id);
          } catch (_) {}
        }
      }
      final mentionRefs = mode == PlaygroundMode.agentic
          ? <AnticChatMentionRef>[
              for (final a in wsAgents)
                AnticChatMentionRef(
                  slug: AnticSlashCommandExpander.slugify(a.name),
                  kind: 'Agent',
                  label: a.name,
                  summary:
                      'id=${a.id}, type=${a.type.name}${a.description?.isNotEmpty == true ? ', ${a.description}' : ''}',
                ),
              for (final m in state.models)
                AnticChatMentionRef(
                  slug: AnticSlashCommandExpander.slugify(m.name),
                  kind: 'Model',
                  label: m.name,
                  summary: '${m.modelIdentifier} (${m.category.wireName})',
                ),
              if (rootRes != null) ...[
                for (final k in rootRes.knowledgeFiles)
                  AnticChatMentionRef(
                    slug: AnticSlashCommandExpander.slugify(k.name),
                    kind: 'Knowledge',
                    label: k.name,
                    summary: k.contentExcerpt.length > 400
                        ? '${k.contentExcerpt.substring(0, 400)}…'
                        : k.contentExcerpt,
                  ),
                for (final mcp in rootRes.mcpServers)
                  AnticChatMentionRef(
                    slug: AnticSlashCommandExpander.slugify(mcp.name),
                    kind: 'MCP',
                    label: mcp.name,
                    summary:
                        '${mcp.endpoint} (${mcp.transport}, enabled=${mcp.enabled})',
                  ),
              ],
            ]
          : const <AnticChatMentionRef>[];
      final outgoingMessages = <AnticInteractionMessage>[
        if (updatedHistory.where((m) => m.role != 'error').length == 1 &&
            openingGreeting != null &&
            openingGreeting.trim().isNotEmpty)
          AnticInteractionMessage.agent(openingGreeting.trim()),
      ];
      for (final m in updatedHistory) {
        if (m.role == 'error') continue;
        if (m.role == 'assistant') {
          outgoingMessages.add(AnticInteractionMessage.agent(m.content));
        } else {
          // Only attach image parts if the active model supports vision;
          // document text is always extracted and included.
          final safeAtts = m.attachments
              .where(
                (a) =>
                    a.kind == PlaygroundAttachmentKind.document ||
                    (a.kind == PlaygroundAttachmentKind.image &&
                        caps.supportsVision),
              )
              .toList(growable: false);
          final promptForModel = mode == PlaygroundMode.agentic
              ? AnticSlashCommandExpander.expandForModel(
                  m.content,
                  skills: rootRes?.skills ?? const [],
                  mentions: mentionRefs,
                )
              : m.content;
          final parts = await AttachmentProcessor.buildContentParts(
            promptText: promptForModel,
            attachments: safeAtts,
          );
          outgoingMessages.add(
            AnticInteractionMessage(
              role: AnticMessageRole.human,
              parts: parts.isEmpty
                  ? [AnticContentPart.text(promptForModel)]
                  : parts,
            ),
          );
        }
      }

      // Immediately name default-titled ("New Chat") conversations from the
      // user's first prompt BEFORE starting a potentially long turn so the
      // sidebar reflects the real topic right away (matching Agent Chat).
      final convBefore = state.playgroundConversations
          .where((c) => c.id == convId)
          .firstOrNull;
      if (convBefore != null &&
          _isDefaultChatTitle(convBefore.title) &&
          text.length >= 3 &&
          updatedHistory.isNotEmpty) {
        try {
          await _generateTitleWithModel(
            convId: convId,
            provider: provider,
            model: model,
            recentMessages: [updatedHistory.last],
          ).timeout(const Duration(seconds: 15), onTimeout: () {});
        } catch (_) {}
      }

      String finalText = '';
      String finalReasoning = '';
      List<PlaygroundToolExecutionRecord> executedTools = const [];
      final recordedUsageIds = <String>[];
      final usageService = ref.read(aiUsageServiceProvider);
      final convTitle = state.playgroundConversations
              .where((c) => c.id == convId)
              .firstOrNull
              ?.title ??
          model.name;

      if (mode == PlaygroundMode.agentic) {
        _setConvStreamState(convId, tools: const []);
        final rootPath =
            (workspaceRootPath != null && workspaceRootPath.trim().isNotEmpty)
            ? workspaceRootPath.trim()
            : (kIsWeb ? '/' : Directory.current.path);
        final wsObj = await ref
            .read(workspaceRepositoryProvider)
            .findById(workspaceId)
            .catchError((_) => null);
        final platformBridge = AnticPlatformToolBridge(
          workspaceId: workspaceId,
          agentRepo: agentRepo ?? ref.read(agentRepositoryProvider),
          modelRepo: _repo,
          speechRepo: ref.read(speechRepositoryProvider),
          workspaceRepo: ref.read(workspaceRepositoryProvider),
          prefsStore: ref.read(appPrefsStoreProvider),
          triggerStore: ref.read(agentTriggerStoreProvider),
          runtimeManager: ref.read(managedRuntimeManagerProvider),
          runtimeProvisioner: ref.read(hostRuntimeProvisionerProvider),
          modelGateway: _gateway,
          modelAcquisition: _acq,
          mcpClient: ref.read(mcpClientServiceProvider),
          workspaceService: ref.read(workspaceServiceProvider),
          hostPanelSync: ref.read(hostPanelSyncProvider),
          localHostController: ref.read(localHostControllerProvider.notifier),
          speechController:
              ref.read(workspaceSpeechControllerProvider(workspaceId).notifier),
          usageRepo: ref.read(usageRepositoryProvider),
          usageService: usageService,
          onGenerateMedia: wsObj == null
              ? null
              : ({
                  required modelId,
                  required prompt,
                  negativePrompt,
                  width,
                  height,
                  task = MediaGenerationTask.textToImage,
                  steps,
                  cfgScale,
                  seed,
                  batchSize,
                  denoiseStrength,
                  durationSeconds,
                  fps,
                  inputImagePath,
                  backend,
                  endpointUrl,
                  checkpointName,
                }) {
                  final targetM = state.models
                      .where((m) => m.id == modelId)
                      .firstOrNull;
                  final resolvedEndpoint =
                      (endpointUrl != null && endpointUrl.trim().isNotEmpty)
                          ? endpointUrl.trim()
                          : (targetM?.providerConnectionId != null
                                ? (state.providers
                                          .where(
                                            (p) =>
                                                p.id ==
                                                targetM!.providerConnectionId,
                                          )
                                          .firstOrNull
                                          ?.endpointUrl ??
                                      'http://127.0.0.1:18420')
                                : 'http://127.0.0.1:18420');
                  return generateMedia(
                    workspace: wsObj,
                    modelId: modelId,
                    request: MediaGenerationRequest(
                      endpointUrl: resolvedEndpoint,
                      checkpointName:
                          (checkpointName != null &&
                              checkpointName.trim().isNotEmpty)
                          ? checkpointName.trim()
                          : (targetM?.localPath.isNotEmpty == true
                                ? targetM!.localPath
                                : (targetM?.modelIdentifier ?? modelId)),
                      prompt: prompt,
                      negativePrompt: negativePrompt ?? '',
                      task: task,
                      backend:
                          backend ??
                          MediaGenerationBackendKind.anticManagedDiffusers,
                      width: width ?? 1024,
                      height: height ?? 1024,
                      steps: steps ?? 20,
                      cfgScale: cfgScale ?? 7.0,
                      seed: seed,
                      batchSize: batchSize ?? 1,
                      denoiseStrength: denoiseStrength ?? 0.75,
                      durationSeconds: durationSeconds ?? 2,
                      fps: fps ?? 8,
                      inputImagePath: inputImagePath,
                    ),
                  );
                },
          onMutated: (area, {agentId}) {
            if (area == 'agents' || area == 'agent_resources') {
              if (ref.mounted) {
                unawaited(
                  ref
                      .read(studioControllerProvider(workspaceId).notifier)
                      .reloadLocal(),
                );
                if (agentId != null) {
                  ref.invalidate(agentResourcesProvider(agentId));
                }
              }
            } else if (area == 'models' || area == 'playground_policy') {
              if (ref.mounted) unawaited(_load());
              WorkspaceSyncBus.instance.notifyRemoteApplied(workspaceId);
            } else if (area == 'speech') {
              WorkspaceSyncBus.instance.notifyRemoteApplied(workspaceId);
            } else if (area == 'usage') {
              if (ref.mounted) {
                ref.read(usageRefreshTickProvider.notifier).bump();
              }
              WorkspaceSyncBus.instance.notifyRemoteApplied(workspaceId);
            } else if (area == 'app_prefs') {
              WorkspaceSyncBus.instance.emitHostPrefsChanged();
              WorkspaceSyncBus.instance.notifyRemoteHostPrefsApplied();
            } else if (area == 'workspace') {
              if (ref.mounted) {
                ref.invalidate(openedWorkspaceProvider(workspaceId));
                ref.invalidate(workspaceListControllerProvider);
              }
              WorkspaceSyncBus.instance.emitHostWorkspacesChanged();
            }
          },
        );
        final hostSync = ref.read(hostPanelSyncProvider);
        final prefsStore = ref.read(appPrefsStoreProvider);
        final wsSnap = await ref
            .read(workspaceRepositoryProvider)
            .findById(workspaceId)
            .catchError((_) => null);
        final executor = PlaygroundToolExecutor(
          workspaceId: workspaceId,
          workspaceRootPath: rootPath,
          retrievalService: ref.read(conversationRetrievalServiceProvider),
          platformBridge: platformBridge,
          onSetConversationTitle: (newTitle) =>
              renamePlaygroundConversation(convId!, newTitle),
          remoteHostResolver: kIsWeb
              ? () async {
                  final origin = hostSync.isActive
                      ? hostSync.serverRoot
                      : (wsSnap != null && wsSnap.location.trim().isNotEmpty
                          ? (Uri.tryParse(wsSnap.location.trim())?.origin ?? '')
                          : '');
                  if (origin.isEmpty) return null;
                  final tok = await RemoteProxyResolver.resolveAuthToken(
                    prefsStore: prefsStore,
                    workspace: wsSnap,
                    serverOrigin: origin,
                  );
                  return (origin: origin, token: tok);
                }
              : null,
        );
        final runner = PlaygroundAgenticRunner(
          gateway: _gateway,
          executor: executor,
        );
        final composedAgenticSys =
            AnticRuntimePromptBuilder.composePlaygroundAgenticSystemPrompt(
          workspaceRootPath: rootPath,
          userSystemPrompt: systemPrompt,
          userName: userName,
          workspaceName: workspaceName,
        );
        _activeAgenticConvs.add(convId);
        try {
          final runResult = await runner.run(
            provider: provider,
            baseRequest: AnticInteractionRequest(
              modelIdentifier: model.modelIdentifier,
              systemInstructions: composedAgenticSys,
              temperature: temperature,
              topP: caps.supportsTopP ? topP : null,
              maxTokens: maxTokens,
              maxContextTokens: caps.maxContextTokens,
              reasoning: reasoningCfg,
              stream: true,
              messages: outgoingMessages,
            ),
            supportsNativeTools: caps.supportsNativeTools,
            policy: state.toolPolicy,
            cancelToken: cancelToken,
            maxContextTokens: caps.maxContextTokens,
            usageService: usageService,
            workspaceId: workspaceId,
            taskId: convId,
            taskTitle: convTitle,
            model: model,
            availableModels: state.models,
            availableProviders: state.providers,
            drainSteeredMessages: () async {
              final pending = _pendingSteersByConv.remove(convId);
              if (pending == null || pending.isEmpty) return const <String>[];
              return pending
                  .map(
                    (raw) => AnticSlashCommandExpander.expandForModel(
                      raw,
                      mentions: mentionRefs,
                    ),
                  )
                  .toList(growable: false);
            },
            onTimelineUpdate: (records) {
              _setConvStreamState(convId!, tools: records);
            },
            onReasoningDelta: (reasoning) {
              _setConvStreamState(
                convId!,
                reasoning: reasoning,
                startedAt: reasoning.isEmpty ? DateTime.now() : null,
              );
            },
            onTextDelta: (delta) {
              _setConvStreamState(convId!, text: delta);
            },
            onMediaGenerating: (status, partialB64) {
              _setConvStreamState(
                convId!,
                mediaStatus: () => status,
                mediaPartial: () => partialB64,
              );
            },
            onApprovalRequired: (approvalReq) async {
              if (!ref.mounted) return false;
              state = state.copyWith(pendingApproval: () => approvalReq);
              try {
                return await approvalReq.decision;
              } finally {
                if (ref.mounted) {
                  state = state.copyWith(pendingApproval: () => null);
                }
              }
            },
          );
          final split = _extractThinkTags(runResult.finalText);
          finalText = split.body;
          finalReasoning = [
            if (runResult.reasoningText.isNotEmpty) runResult.reasoningText,
            if (split.thinking.isNotEmpty) split.thinking,
          ].join('\n\n').trim();
          executedTools = runResult.toolRecords;
          recordedUsageIds.addAll(runResult.recordedUsageIds);
        } finally {
          _activeAgenticConvs.remove(convId);
          _pendingSteersByConv.remove(convId);
          executor.disposeAllProcesses();
        }
      } else {
        // Backend budget enforcement BEFORE Raw Model execution
        var effectiveModel = model;
        var effectiveProvider = provider;
        var budgetRerouted = false;
        final budgetDecision = await usageService.evaluateBudgetBeforeRequest(
          workspaceId: workspaceId,
          modelId: effectiveModel.id,
          taskId: convId,
          isCurrentlyLocal:
              AiUsageService.isProviderLocal(effectiveProvider.kind),
        );
        if (budgetDecision.isBlocked) {
          await usageService.recordRequestUsage(
            workspaceId: workspaceId,
            taskId: convId,
            taskTitle: convTitle,
            taskCategory: 'playground',
            model: effectiveModel,
            provider: effectiveProvider,
            iterationNumber: 1,
            rawUsage: const AnticTokenUsage(),
            durationMs: 0,
            status: UsageRequestStatus.budgetBlocked,
            errorMessage: budgetDecision.reason,
          );
          if (ref.mounted) ref.read(usageRefreshTickProvider.notifier).bump();
          throw Exception(
            budgetDecision.reason.isNotEmpty
                ? budgetDecision.reason
                : 'Request blocked by AI spending budget policy.',
          );
        } else if (budgetDecision.isRerouted &&
            budgetDecision.fallbackModelId != null) {
          final altModel = state.models
              .where((m) => m.id == budgetDecision.fallbackModelId)
              .firstOrNull;
          final altProv = altModel?.providerConnectionId == null
              ? null
              : state.providers
                  .where((p) => p.id == altModel!.providerConnectionId)
                  .firstOrNull;
          if (altModel != null && altProv != null) {
            effectiveModel = altModel;
            effectiveProvider = altProv;
            budgetRerouted = true;
          }
        }
        final rawStartedAt = DateTime.now();
        final streamBuf = StringBuffer();
        final reasoningBuf = StringBuffer();
        // Raw Model mode stays 100% unopinionated (no hidden user/workspace prompt injection),
        // while compacting overflowing history safely for small-context models.
        final effectiveCaps = ModelCapabilitiesResolver.resolve(
          effectiveModel,
          connection: effectiveProvider,
        );
        final rawMaxTokens =
            maxTokens > effectiveCaps.maxContextTokens ~/ 2
            ? (effectiveCaps.maxContextTokens ~/ 3).clamp(256, maxTokens)
            : maxTokens;
        final composedRawSys = AnticContextCompactor.compactSystemInstructions(
          systemPrompt.trim(),
          maxContextTokens: effectiveCaps.maxContextTokens,
        );
        var rawCompact = AnticContextCompactor.compact(
          outgoingMessages,
          policy: 'Adaptive',
          maxContextTokens: effectiveCaps.maxContextTokens,
          systemPromptChars: composedRawSys.length,
          maxOutputTokens: rawMaxTokens,
        );
        void handleRawStream(AnticStreamEvent ev) {
          if (ev.type == AnticStreamEventType.mediaGenerating) {
            _setConvStreamState(
              convId!,
              mediaStatus: () =>
                  ev.text.isNotEmpty ? ev.text : 'Generating image…',
              mediaPartial: () => ev.mediaImage?.base64Data,
            );
          } else if (ev.type == AnticStreamEventType.mediaGenerated) {
            _setConvStreamState(
              convId!,
              mediaStatus: () => null,
              mediaPartial: () => null,
            );
          } else if (ev.type == AnticStreamEventType.textDelta &&
              ev.text.isNotEmpty) {
            streamBuf.write(ev.text);
            if (ref.mounted) {
              final liveSplit = _extractThinkTags(streamBuf.toString());
              final combinedThink = [
                if (reasoningBuf.isNotEmpty) reasoningBuf.toString(),
                if (liveSplit.thinking.isNotEmpty) liveSplit.thinking,
              ].join('\n').trim();
              _setConvStreamState(
                convId!,
                text: liveSplit.body,
                reasoning: combinedThink,
              );
            }
          } else if (ev.type == AnticStreamEventType.reasoningDelta &&
              ev.text.isNotEmpty) {
            reasoningBuf.write(ev.text);
            _setConvStreamState(convId!, reasoning: reasoningBuf.toString());
          }
        }

        final rawReq = AnticInteractionRequest(
          modelIdentifier: effectiveModel.modelIdentifier,
          systemInstructions: composedRawSys,
          temperature: temperature,
          topP: effectiveCaps.supportsTopP ? topP : null,
          maxTokens: rawMaxTokens,
          maxContextTokens: effectiveCaps.maxContextTokens,
          stream: true,
          reasoning: reasoningCfg,
          messages: rawCompact.messages,
        );
        AnticInteractionResponse response;
        try {
          response = await _gateway.executeInteraction(
            provider: effectiveProvider,
            cancelToken: cancelToken,
            request: rawReq,
            onStreamEvent: handleRawStream,
          );
        } catch (e) {
          if (cancelToken.isCancelled ||
              streamBuf.isNotEmpty ||
              !AnticContextCompactor.isContextOverflowError(e)) {
            rethrow;
          }
          final aggrSys = AnticContextCompactor.compactSystemInstructions(
            systemPrompt.trim(),
            maxContextTokens: effectiveCaps.maxContextTokens,
            aggressive: true,
          );
          rawCompact = AnticContextCompactor.compact(
            outgoingMessages,
            policy: 'Adaptive',
            maxContextTokens: effectiveCaps.maxContextTokens,
            systemPromptChars: aggrSys.length,
            maxOutputTokens: rawMaxTokens,
            aggressive: true,
          );
          response = await _gateway.executeInteraction(
            provider: effectiveProvider,
            cancelToken: cancelToken,
            request: rawReq.copyWith(
              systemInstructions: aggrSys,
              messages: rawCompact.messages,
            ),
            onStreamEvent: handleRawStream,
          );
        }
        final rawText = response.text.isNotEmpty
            ? response.text
            : streamBuf.toString().trim();
        final split = _extractThinkTags(rawText);
        finalText = AnticGeneratedImage.appendBlocks(
          split.body,
          response.generatedImages,
        );
        final rawReason = response.reasoningText.isNotEmpty
            ? response.reasoningText
            : reasoningBuf.toString().trim();
        finalReasoning = [
          if (rawReason.isNotEmpty) rawReason,
          if (split.thinking.isNotEmpty) split.thinking,
        ].join('\n\n').trim();
        try {
          final fallbackIn =
              '$composedRawSys\n${outgoingMessages.map((m) => m.plainText).join('\n')}';
          final rec = await usageService.recordRequestUsage(
            workspaceId: workspaceId,
            taskId: convId,
            taskTitle: convTitle,
            taskCategory: 'playground',
            model: effectiveModel,
            provider: effectiveProvider,
            iterationNumber: 1,
            rawUsage: response.usage,
            fallbackPromptText: fallbackIn,
            fallbackOutputText: '$finalReasoning\n$finalText',
            durationMs: DateTime.now().difference(rawStartedAt).inMilliseconds,
            status: budgetRerouted
                ? UsageRequestStatus.budgetRerouted
                : UsageRequestStatus.completed,
          );
          recordedUsageIds.add(rec.id);
        } catch (_) {}
      }
      if (finalText.isNotEmpty || executedTools.isNotEmpty) {
        final assistantMsgId = _uuid.v4();
        final replyBody = finalText.isNotEmpty
            ? finalText
            : 'Completed ${executedTools.length} tool operation(s).';
        await _repo.addPlaygroundMessage(
          ModelPlaygroundMessage(
            id: assistantMsgId,
            conversationId: convId,
            role: 'assistant',
            content: replyBody,
            modelRef: model.name,
            reasoningText: finalReasoning,
            toolEvents: executedTools,
            createdAt: DateTime.now(),
          ),
        );
        if (recordedUsageIds.isNotEmpty) {
          await usageService.linkRecordsToMessage(
            recordIds: recordedUsageIds,
            messageId: assistantMsgId,
            taskTitle: convTitle,
          );
          if (ref.mounted) ref.read(usageRefreshTickProvider.notifier).bump();
        }
        if (ref.mounted) {
          unawaited(
            ref
                .read(workspaceSpeechControllerProvider(workspaceId).notifier)
                .notifyVoiceAssistantTurnComplete(
                  targetKey: 'playground',
                  messageId: assistantMsgId,
                  text: replyBody,
                ),
          );
        }
      }
      if (model.inferenceStatus != InferenceConfigStatus.ready) {
        final verifiedProvider = provider;
        await _repo.saveModel(
          model.copyWith(
            providerConnectionId: () => verifiedProvider.id,
            inferenceStatus: InferenceConfigStatus.ready,
            inferenceNotes:
                'Verified via live inference on ${verifiedProvider.name} (${verifiedProvider.endpointUrl}).',
          ),
        );
        await _load();
      }
      final after = await _repo.listPlaygroundMessages(convId);
      _clearConvStreamState(
        convId,
        markUnreadIfNotActive: true,
        refreshedMessages: after,
      );

      // Generate the conversation title ONCE after the first meaningful user
      // message and assistant response, then keep it stable unless the user
      // manually renames it.
      final convNow = state.playgroundConversations
          .where((c) => c.id == convId)
          .firstOrNull;
      final shouldGenerateTitle =
          convNow != null &&
          _isDefaultChatTitle(convNow.title) &&
          text.length >= 3 &&
          finalText.isNotEmpty;
      if (shouldGenerateTitle) {
        unawaited(
          _generateTitleWithModel(
            convId: convId,
            provider: provider,
            model: model,
            recentMessages: after,
          ),
        );
      }
    } catch (e) {
      if (!ref.mounted) return;
      final isCancelled = cancelToken.isCancelled;
      final partialText = (state.streamingTextByConv[convId] ?? '').trim();
      final partialReason =
          (state.streamingReasoningByConv[convId] ?? '').trim();
      final partialTools =
          state.liveToolTimelineByConv[convId] ??
          const <PlaygroundToolExecutionRecord>[];
      if (partialText.isNotEmpty ||
          partialReason.isNotEmpty ||
          partialTools.isNotEmpty) {
        await _repo.addPlaygroundMessage(
          ModelPlaygroundMessage(
            id: _uuid.v4(),
            conversationId: convId,
            role: 'assistant',
            content: partialText,
            reasoningText: partialReason,
            modelRef: model.name,
            toolEvents: partialTools,
            createdAt: DateTime.now(),
          ),
        );
      }
      if (isCancelled) {
        final after = await _repo.listPlaygroundMessages(convId);
        _clearConvStreamState(
          convId,
          refreshedMessages:
              state.activePlaygroundConvId == convId ? after : null,
          playgroundError: () => null,
        );
      } else if (kIsWeb &&
          ModelProviderGateway.isTransientClientTransportError(e)) {
        // Browser / Cloudflare network drop MUST NEVER persist `role: 'error'`
        // into the shared DB or propagate onto Local Desktop.
        final after = await _repo.listPlaygroundMessages(convId);
        _clearConvStreamState(
          convId,
          refreshedMessages:
              state.activePlaygroundConvId == convId ? after : null,
          playgroundError: () =>
              'Browser connection interrupted (${e.toString().replaceFirst('Exception: ', '')}) — waiting to reconnect without affecting local Host.',
        );
      } else {
        await recordErrorReply(e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      final isLatest = _playgroundCancels[convId] == cancelToken;
      if (isLatest) {
        _playgroundCancels.remove(convId);
        _lastPlaygroundRelayAt.remove(convId);
        WorkspaceSyncBus.instance.emitLocalStreamDelta(
          LiveAgentStreamSnapshot(
            workspaceId: workspaceId,
            agentId: '__playground__',
            conversationId: convId,
            reasoning: '',
            text: '',
            startedAtMs: DateTime.now().millisecondsSinceEpoch,
            done: true,
          ),
        );
        _persistActivePlaygroundConvs(_playgroundCancels.keys.toSet());
      }
      if (ref.mounted) {
        final activeCid = convId;
        final wasSteered = _steeringConvIds.remove(activeCid);
        final shouldAutoDrain = !cancelToken.isCancelled || wasSteered;
        if (shouldAutoDrain &&
            (state.queuedMessagesByConv[activeCid]?.isNotEmpty ?? false)) {
          unawaited(Future.microtask(() => _drainNextQueuedMessage(activeCid)));
        }
      }
    }
  }

  /// Enqueues a follow-up message while [convId] is currently working.
  void enqueuePlaygroundMessage({
    required String conversationId,
    required WorkspaceModel model,
    required String prompt,
    required String systemPrompt,
    required double temperature,
    required double topP,
    required int maxTokens,
    String reasoningEffort = '',
    List<PlaygroundAttachment> attachments = const [],
    PlaygroundMode mode = PlaygroundMode.agentic,
    String workspaceRootPath = '',
    PlaygroundImageParams? imageParams,
  }) {
    final text = prompt.trim();
    if (text.isEmpty && attachments.isEmpty) return;
    final item = QueuedPlaygroundMessage(
      id: _uuid.v4(),
      conversationId: conversationId,
      prompt: text,
      model: model,
      systemPrompt: systemPrompt,
      temperature: temperature,
      topP: topP,
      maxTokens: maxTokens,
      reasoningEffort: reasoningEffort,
      attachments: List<PlaygroundAttachment>.from(attachments),
      mode: mode,
      workspaceRootPath: workspaceRootPath,
      imageParams: imageParams,
      createdAt: DateTime.now(),
    );
    final updated = Map<String, List<QueuedPlaygroundMessage>>.from(
      state.queuedMessagesByConv,
    );
    updated[conversationId] = [...(updated[conversationId] ?? const []), item];
    state = state.copyWith(queuedMessagesByConv: updated);
  }

  /// Reorders pending queued messages via drag-and-drop (Antigravity-style).
  void reorderQueuedPlaygroundMessage(
    String conversationId,
    int oldIndex,
    int newIndex,
  ) {
    final current = List<QueuedPlaygroundMessage>.from(
      state.queuedMessagesByConv[conversationId] ?? const [],
    );
    if (oldIndex < 0 || oldIndex >= current.length) return;
    final target = newIndex.clamp(0, current.length - 1);
    final item = current.removeAt(oldIndex);
    current.insert(target, item);
    final updated = Map<String, List<QueuedPlaygroundMessage>>.from(
      state.queuedMessagesByConv,
    );
    updated[conversationId] = current;
    state = state.copyWith(queuedMessagesByConv: updated);
  }

  void editQueuedPlaygroundMessage(
    String conversationId,
    String messageId,
    String newPrompt,
  ) {
    final trimmed = newPrompt.trim();
    if (trimmed.isEmpty) {
      removeQueuedPlaygroundMessage(conversationId, messageId);
      return;
    }
    final current = state.queuedMessagesByConv[conversationId] ?? const [];
    final updated = Map<String, List<QueuedPlaygroundMessage>>.from(
      state.queuedMessagesByConv,
    );
    updated[conversationId] = [
      for (final m in current)
        if (m.id == messageId) m.copyWith(prompt: trimmed) else m,
    ];
    state = state.copyWith(queuedMessagesByConv: updated);
  }

  void removeQueuedPlaygroundMessage(String conversationId, String messageId) {
    final current = state.queuedMessagesByConv[conversationId] ?? const [];
    final next = current
        .where((m) => m.id != messageId)
        .toList(growable: false);
    final updated = Map<String, List<QueuedPlaygroundMessage>>.from(
      state.queuedMessagesByConv,
    );
    if (next.isEmpty) {
      updated.remove(conversationId);
    } else {
      updated[conversationId] = next;
    }
    state = state.copyWith(queuedMessagesByConv: updated);
  }

  /// Steers the conversation immediately: moves [messageId] to the front of
  /// the queue and cancels the in-flight generation so the queued message
  /// runs next right away.
  Future<void> steerQueuedPlaygroundMessage(
    String conversationId,
    String messageId,
  ) async {
    final current = List<QueuedPlaygroundMessage>.from(
      state.queuedMessagesByConv[conversationId] ?? const [],
    );
    final idx = current.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;

    // Antigravity-style graceful steering for active Agentic Mode loops:
    // immediately pop the queued prompt into chat and inject it cleanly right
    // after the current thinking/tool step finishes (never killing the loop!).
    if (state.sendingPlaygroundConvIds.contains(conversationId) &&
        _activeAgenticConvs.contains(conversationId)) {
      final target = current.removeAt(idx);
      final updated = Map<String, List<QueuedPlaygroundMessage>>.from(
        state.queuedMessagesByConv,
      );
      if (current.isEmpty) {
        updated.remove(conversationId);
      } else {
        updated[conversationId] = current;
      }
      state = state.copyWith(queuedMessagesByConv: updated);
      await _repo.addPlaygroundMessage(
        ModelPlaygroundMessage(
          id: _uuid.v4(),
          conversationId: conversationId,
          role: 'user',
          content: target.prompt,
          attachments: target.attachments,
          createdAt: DateTime.now(),
        ),
      );
      if (ref.mounted && state.activePlaygroundConvId == conversationId) {
        final refreshed = await _repo.listPlaygroundMessages(conversationId);
        if (ref.mounted && state.activePlaygroundConvId == conversationId) {
          state = state.copyWith(activePlaygroundMessages: refreshed);
        }
      }
      _pendingSteersByConv
          .putIfAbsent(conversationId, () => <String>[])
          .add(target.prompt);
      return;
    }

    final target = current.removeAt(idx);
    current.insert(0, target);
    final updated = Map<String, List<QueuedPlaygroundMessage>>.from(
      state.queuedMessagesByConv,
    );
    updated[conversationId] = current;
    state = state.copyWith(queuedMessagesByConv: updated);

    if (state.sendingPlaygroundConvIds.contains(conversationId)) {
      _steeringConvIds.add(conversationId);
      _playgroundCancels[conversationId]?.cancel('Steered by user');
    } else {
      _drainNextQueuedMessage(conversationId);
    }
  }

  void _drainNextQueuedMessage(String conversationId) {
    if (!ref.mounted) return;
    if (state.sendingPlaygroundConvIds.contains(conversationId)) return;
    final queue = List<QueuedPlaygroundMessage>.from(
      state.queuedMessagesByConv[conversationId] ?? const [],
    );
    if (queue.isEmpty) return;
    final next = queue.removeAt(0);
    final updated = Map<String, List<QueuedPlaygroundMessage>>.from(
      state.queuedMessagesByConv,
    );
    if (queue.isEmpty) {
      updated.remove(conversationId);
    } else {
      updated[conversationId] = queue;
    }
    state = state.copyWith(queuedMessagesByConv: updated);
    unawaited(
      sendPlaygroundPrompt(
        model: next.model,
        prompt: next.prompt,
        systemPrompt: next.systemPrompt,
        temperature: next.temperature,
        topP: next.topP,
        maxTokens: next.maxTokens,
        reasoningEffort: next.reasoningEffort,
        attachments: next.attachments,
        mode: next.mode,
        workspaceRootPath: next.workspaceRootPath,
        imageParams: next.imageParams,
        conversationIdOverride: conversationId,
      ),
    );
  }

  Future<void> _generateTitleWithModel({
    required String convId,
    required ProviderConnection provider,
    required WorkspaceModel model,
    required List<ModelPlaygroundMessage> recentMessages,
  }) async {
    final cleaned = await ChatTitleGenerator.generate(
      gateway: _gateway,
      provider: provider,
      model: model,
      recentMessages: [
        for (final m in recentMessages) (role: m.role, content: m.content),
      ],
    );
    if (cleaned != null && ref.mounted) {
      await renamePlaygroundConversation(convId, cleaned);
    }
  }

  static final RegExp _thinkTagRe = RegExp(
    r'<think>([\s\S]*?)</think>',
    caseSensitive: false,
  );

  static ({String thinking, String body}) _extractThinkTags(String raw) {
    if (!raw.contains('<')) return (thinking: '', body: raw);
    final matches = _thinkTagRe.allMatches(raw);
    if (matches.isEmpty) {
      final openIdx = raw.toLowerCase().indexOf('<think>');
      if (openIdx != -1) {
        return (
          thinking: raw.substring(openIdx + 7).trim(),
          body: raw.substring(0, openIdx).trim(),
        );
      }
      return (thinking: '', body: raw);
    }
    final thinkBuf = StringBuffer();
    for (final m in matches) {
      final t = m.group(1)?.trim() ?? '';
      if (t.isNotEmpty) {
        if (thinkBuf.isNotEmpty) thinkBuf.writeln('\n');
        thinkBuf.write(t);
      }
    }
    final body = raw.replaceAll(_thinkTagRe, '').trim();
    return (thinking: thinkBuf.toString(), body: body);
  }

  // ── Unified Media Generation (ComfyUI Image & Video) ──────────────────────

  Future<ComfyUiHealthResult> checkComfyUiHealth(String endpointUrl) async {
    final resolved = await _resolveProxyEndpoint(
      endpointUrl,
      kind: ProviderKind.comfyUi,
    );
    return ref.read(comfyUiMediaAdapterProvider).checkHealthAndCheckpoints(
      resolved.endpointUrl,
      headers: resolved.headers,
    );
  }

  Future<GeneratedMediaItem?> generateMedia({
    required Workspace workspace,
    required MediaGenerationRequest request,
    required String modelId,
  }) async {
    _mediaCancel?.cancel('Superseded');
    final token = CancelToken();
    _mediaCancel = token;
    state = state.copyWith(
      isGeneratingMedia: true,
      mediaError: () => null,
      mediaProgress: () =>
          const MediaGenerationProgress(stage: 'Starting…', progress: 0.05),
    );
    try {
      final root =
          workspace.location.trim().isNotEmpty &&
              workspace.deployment == DeploymentType.local
          ? workspace.location.trim()
          : (!kIsWeb ? Directory.systemTemp.path : '');
      final List<GeneratedMediaItem> items;
      if (request.backend == MediaGenerationBackendKind.anticManagedDiffusers) {
        final remoteDiffusers = await _prepareRemoteDiffusersHost(
          request.endpointUrl,
        );
        items = await ref
            .read(managedDiffusersMediaAdapterProvider)
            .generate(
              workspaceId: workspaceId,
              workspaceRootPath: root,
              modelId: modelId,
              request: request,
              cancelToken: token,
              remoteProxyBaseUrl: remoteDiffusers?.proxyBaseUrl,
              remoteProxyHeaders: remoteDiffusers?.headers ?? const {},
              remoteOutputDir: remoteDiffusers?.mediaDir,
              onProgress: (p) {
                if (ref.mounted) {
                  state = state.copyWith(mediaProgress: () => p);
                }
              },
            );
      } else {
        final remoteComfy = await _resolveProxyEndpoint(
          request.endpointUrl,
          kind: ProviderKind.comfyUi,
        );
        final single = await ref
            .read(comfyUiMediaAdapterProvider)
            .generate(
              workspaceId: workspaceId,
              workspaceRootPath: root,
              modelId: modelId,
              request: request,
              cancelToken: token,
              remoteProxyBaseUrl: remoteComfy.proxied
                  ? remoteComfy.endpointUrl
                  : null,
              remoteProxyHeaders: remoteComfy.proxied
                  ? remoteComfy.headers
                  : const {},
              onProgress: (p) {
                if (ref.mounted) {
                  state = state.copyWith(mediaProgress: () => p);
                }
              },
            );
        items = [single];
      }
      for (final item in items) {
        await _repo.saveGeneratedMedia(item);
      }
      await _load();
      if (ref.mounted) {
        state = state.copyWith(
          isGeneratingMedia: false,
          mediaProgress: () => null,
        );
      }
      return items.isNotEmpty ? items.first : null;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          isGeneratingMedia: false,
          mediaProgress: () => null,
          mediaError: () => token.isCancelled
              ? null
              : e.toString().replaceFirst('Exception: ', ''),
        );
      }
      return null;
    } finally {
      if (_mediaCancel == token) _mediaCancel = null;
    }
  }

  void cancelMediaGeneration() {
    _mediaCancel?.cancel('Cancelled by user');
    _mediaCancel = null;
    if (ref.mounted) {
      state = state.copyWith(
        isGeneratingMedia: false,
        mediaProgress: () => null,
      );
    }
  }

  Future<void> deleteGeneratedMedia(GeneratedMediaItem item) async {
    await _repo.deleteGeneratedMedia(item.id);
    if (!kIsWeb && item.filePath.isNotEmpty) {
      try {
        final f = File(item.filePath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    await _load();
  }

  /// Automatic end-to-end provisioning for a locally registered Diffusers
  /// image-generation model using ANTIC's shared installation-level runtime:
  /// 1. Validate capabilities, architecture & pipeline against compatibility registry
  /// 2. Check local hardware, VRAM & disk requirements
  /// 3. Install or reuse shared ANTIC Managed Runtime (never duplicates across workspaces)
  /// 4. Link workspace model to ANTIC Managed Runtime connection
  /// 5. Load model & execute real minimal inference health test
  /// 6. Mark model Ready ONLY after health test succeeds
  Future<ModelCompatibilityEvaluation> provisionManagedMediaModel({
    required WorkspaceModel model,
    void Function(ModelProvisioningUpdate update)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final mgr = ref.read(managedRuntimeManagerProvider);
    onProgress?.call(
      const ModelProvisioningUpdate(
        stepIndex: 1,
        totalSteps: 6,
        stage: 'Detecting hardware and checking compatibility…',
        fraction: 0.1,
      ),
    );
    final runtimeState = mgr.state.hardwareProfile == null
        ? await mgr.initialize()
        : mgr.state;
    final assessment = runtimeState.assessment!;

    final repoKey = model.sourceRepo.isNotEmpty
        ? model.sourceRepo
        : model.modelIdentifier;
    List<String> repoFiles = const [];
    if (!kIsWeb && model.localPath.isNotEmpty) {
      final localDir = Directory(model.localPath);
      if (await localDir.exists()) {
        final entries = await localDir.list().toList();
        repoFiles = entries
            .map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last)
            .toList(growable: false);
      }
    }
    final eval = ModelCompatibilityRegistry.evaluateForManagedRuntime(
      repoId: repoKey,
      hardware: assessment,
      pipelineClassName: model.architecture,
      repoFiles: repoFiles,
    );

    if (!eval.executableNow) {
      final reason = eval.blockingIssues.isNotEmpty
          ? eval.blockingIssues.join(' ')
          : eval.summary;
      await _repo.saveModel(
        model.copyWith(
          inferenceStatus: InferenceConfigStatus.incompatible,
          inferenceNotes: reason,
        ),
      );
      await _load();
      return eval;
    }

    onProgress?.call(
      const ModelProvisioningUpdate(
        stepIndex: 2,
        totalSteps: 6,
        stage: 'Preparing ANTIC Managed Runtime…',
        fraction: 0.25,
      ),
    );
    final reused = await mgr.installOrReuse(
      cancelToken: cancelToken,
      onProgress: (p) {
        onProgress?.call(
          ModelProvisioningUpdate(
            stepIndex: 3,
            totalSteps: 6,
            stage: p.stage,
            fraction: 0.25 + (p.fraction * 0.45),
            detail: p.detail,
          ),
        );
      },
    );

    onProgress?.call(
      ModelProvisioningUpdate(
        stepIndex: 4,
        totalSteps: 6,
        stage: reused
            ? 'Reused installed ANTIC Managed Runtime — starting worker…'
            : 'Starting ANTIC Managed Runtime worker…',
        fraction: 0.75,
        reusedExistingRuntime: reused,
      ),
    );
    await mgr.start();

    // Ensure a workspace provider connection points to the shared managed runtime.
    final providers = await _repo.listProviders(workspaceId);
    final existingConn = providers
        .where((p) => p.kind == ProviderKind.anticManagedRuntime)
        .firstOrNull;
    final ProviderConnection conn;
    if (existingConn != null) {
      conn = existingConn;
    } else {
      conn = ProviderConnection(
        id: _uuid.v4(),
        workspaceId: workspaceId,
        name: 'ANTIC Managed Runtime',
        kind: ProviderKind.anticManagedRuntime,
        endpointUrl: mgr.state.endpointUrl,
        isConnected: true,
        lastVerifiedAt: DateTime.now(),
      );
      await _repo.saveProvider(conn);
    }

    final targetPath = model.localPath.isNotEmpty
        ? model.localPath
        : model.modelIdentifier;
    await _repo.saveModel(
      model.copyWith(
        providerConnectionId: () => conn.id,
        inferenceStatus: InferenceConfigStatus.loading,
        inferenceNotes: 'Loading model and running inference health test…',
      ),
    );
    await _load();

    onProgress?.call(
      ModelProvisioningUpdate(
        stepIndex: 5,
        totalSteps: 6,
        stage: 'Loading model and running inference health test…',
        fraction: 0.88,
        reusedExistingRuntime: reused,
      ),
    );
    try {
      await mgr.loadAndValidateModel(
        modelPath: targetPath,
        cpuOffload: eval.requiresCpuOffload,
      );
      final specCaps =
          eval.spec?.supportedTasks ??
          const {ModelModalityCapability.imageGeneration};
      await _repo.saveModel(
        model.copyWith(
          providerConnectionId: () => conn.id,
          capabilitiesJson: ModelModalityCapability.encodeSet(specCaps),
          inferenceStatus: InferenceConfigStatus.ready,
          inferenceNotes:
              'Validated on ANTIC Managed Runtime (${mgr.state.backend.label}).',
        ),
      );
      await _load();
      onProgress?.call(
        ModelProvisioningUpdate(
          stepIndex: 6,
          totalSteps: 6,
          stage: 'Model is Ready for local image generation.',
          fraction: 1.0,
          reusedExistingRuntime: reused,
        ),
      );
      return eval;
    } catch (e) {
      await _repo.saveModel(
        model.copyWith(
          providerConnectionId: () => conn.id,
          inferenceStatus: InferenceConfigStatus.unavailable,
          inferenceNotes: 'Validation failed: $e',
        ),
      );
      await _load();
      rethrow;
    }
  }

  static const _recentGreetingsPrefKey = 'recent_welcome_greetings_v1';
  static const int _recentGreetingHistoryLimit = 11;
  static final List<String> _sessionRecentGreetings = [];
  static int _greetingStyleCursor = 0;
  static const _greetingStyleAngles = [
    'brief and direct (ask what the user wants to work on right now)',
    'open-ended and practical (invite a question, task, or file)',
    'minimalist and punchy (very short, plain wording)',
    'calm and straightforward (ready to assist with whatever comes next)',
    'friendly peer tone (natural and relaxed, never dramatic or cheesy)',
    'hands-on helper (ready to research, draft, organize, or run tools)',
    'curious and concise (invite the first topic clearly)',
    'focused and uncluttered (one clean prompt to get started)',
    'light and conversational (simple, grounded phrasing)',
    'action-ready (short invitation to share the next task)',
    'quiet confidence (helpful partner without hype or buzzwords)',
  ];

  /// Generates a fresh 2-line pre-chat welcome greeting (Line 1: headline,
  /// Line 2: contextual subtitle) streamed LIVE from the active text model
  /// (with reasoning disabled & tight token cap so it stays fast), explicitly
  /// diversifying away from the last 11 previously shown init greetings and
  /// never defaulting to weather, time-of-day, or quoting old chat titles.
  Future<({String headline, String subtitle})?> generateWelcomeGreeting({
    WorkspaceModel? preferredModel,
    required String userName,
    String? subjectName,
    List<String> recentTitles = const [],
    CancelToken? cancelToken,
    void Function(String headline, String subtitle)? onStreamUpdate,
  }) async {
    ProviderConnection? providerFor(WorkspaceModel m) {
      if (m.providerConnectionId == null) return null;
      return state.providers
          .where((p) => p.id == m.providerConnectionId)
          .firstOrNull;
    }

    bool isUsableTextModel(WorkspaceModel m) {
      final p = providerFor(m);
      if (p == null) return false;
      final caps = ModelCapabilitiesResolver.resolve(m, connection: p);
      return !(caps.supports(ModelModalityCapability.imageGeneration) &&
          !caps.supports(ModelModalityCapability.textGeneration));
    }

    final targetModel = (preferredModel != null && isUsableTextModel(preferredModel))
        ? preferredModel
        : (state.models
                .where(
                  (m) =>
                      m.inferenceStatus == InferenceConfigStatus.ready &&
                      isUsableTextModel(m),
                )
                .firstOrNull ??
            state.models.where(isUsableTextModel).firstOrNull);
    if (targetModel == null) return null;
    final provider = providerFor(targetModel);
    if (provider == null) return null;

    var effectiveProvider = provider;
    if (kIsWeb) {
      final resolved = await _resolveProxyEndpoint(
        provider.endpointUrl,
        kind: provider.kind,
      );
      if (resolved.proxied) {
        effectiveProvider = provider.copyWith(
          endpointUrl: resolved.endpointUrl,
        );
      } else if (!AiUsageService.isProviderLocal(provider.kind) &&
          !provider.endpointUrl.contains('127.0.0.1') &&
          !provider.endpointUrl.contains('localhost')) {
        // Direct third-party cloud domains block browser CORS; fall back
        // gracefully to curated greetings instead of emitting console errors.
        return null;
      }
    }

    // Load previously shown greetings (persisted + session, keeping the last 11)
    // so the model deliberately diversifies phrasing, structure, topic, and opener.
    final previousGreetings = <String>[];
    try {
      final rawPrev = await ref
          .read(appPrefsStoreProvider)
          .read(_recentGreetingsPrefKey);
      if (rawPrev != null && rawPrev.trim().isNotEmpty) {
        final decoded = jsonDecode(rawPrev);
        if (decoded is List) {
          for (final item in decoded) {
            final s = item.toString().trim();
            if (s.isNotEmpty && !previousGreetings.contains(s)) {
              previousGreetings.add(s);
            }
          }
        }
      }
    } catch (_) {}
    for (final s in _sessionRecentGreetings) {
      if (s.isNotEmpty) {
        previousGreetings.remove(s);
        previousGreetings.add(s);
      }
    }
    final recentAvoid = previousGreetings.length > _recentGreetingHistoryLimit
        ? previousGreetings.sublist(
            previousGreetings.length - _recentGreetingHistoryLimit,
          )
        : previousGreetings;

    final hour = DateTime.now().hour;
    final tod = hour >= 5 && hour < 12
        ? 'morning'
        : (hour >= 12 && hour < 18
              ? 'afternoon'
              : (hour >= 18 && hour < 23 ? 'evening' : 'late night'));
    final cleanUser = userName.trim();
    final cleanSubj = (subjectName ?? '').trim();
    final topics = recentTitles
        .map((t) => t.trim())
        .where((t) {
          final l = t.toLowerCase();
          return l.isNotEmpty &&
              l != 'new chat' &&
              l != 'new model chat' &&
              l != 'new conversation' &&
              l != 'chat';
        })
        .take(3)
        .toList();

    final styleCue =
        _greetingStyleAngles[_greetingStyleCursor++ % _greetingStyleAngles.length];

    final prompt = StringBuffer()
      ..write('Write exactly 2 short, fresh lines for a chat welcome screen.\n')
      ..write('Tone & angle for THIS greeting: $styleCue.\n')
      ..write('Line 1: A natural, original headline (max 10 words)')
      ..write(cleanUser.isNotEmpty ? ' addressing $cleanUser' : '')
      ..write('.')
      ..write(cleanSubj.isNotEmpty ? ' You are agent "$cleanSubj".' : '')
      ..write(
        '\nLine 2: A distinct, inviting follow-up line (max 14 words) encouraging them to dive in or start a goal.\n',
      )
      ..write(
        'Optional context: current local time is $tod (only weave time-of-day or atmosphere occasionally if it truly fits this angle — do NOT default to daytime/weather clichés every time).\n',
      );
    if (topics.isNotEmpty) {
      prompt.write(
        'Optional recent thread context: ${topics.join(" | ")}. '
        'Think smartly about whether any of those reflects a genuine project/goal: if yes, you may allude to the theme subtly and naturally in your own words; if they are just casual greetings or unrelated chatter, ignore them completely.\n',
      );
    }
    prompt
      ..write('STRICT RULES:\n')
      ..write(
        '- ONLY refer to real facts explicitly provided above. NEVER invent, hint at, or imply any past breakthrough, promise, goal, deadline, strategy, or prior project the user did not mention.\n',
      )
      ..write(
        '- If the user asks about anything you wrote in these 2 lines, you must be able to answer honestly from what you actually know — so keep both lines 100% grounded, plain, and self-contained.\n',
      )
      ..write(
        '- Avoid dramatic buzzwords like "breakthrough", "whole board", "chart the course", "unleash", or "promised yourself".\n',
      )
      ..write(
        '- Do NOT always talk about weather or time of day — vary phrasing naturally across greetings.\n',
      )
      ..write(
        '- NEVER quote previous chat titles verbatim and NEVER say "Picking up after...", "Continue...", or "tackle after...".\n',
      );
    if (recentAvoid.isNotEmpty) {
      prompt.write(
        '- Last ${recentAvoid.length} init greetings already shown (STRICTLY diversify — do NOT reuse their opening words, sentence pattern, theme, or template):\n',
      );
      for (final prev in recentAvoid) {
        prompt.write('  * $prev\n');
      }
    } else {
      prompt.write(
        '- Avoid generic templates like "Working late, X — Y is ready." or "Ask Y anything or delegate a task below.".\n',
      );
    }
    prompt.write(
      'Output ONLY those 2 lines separated by a newline. No labels, no quotes, no emojis.',
    );

    ({String headline, String subtitle}) parseTwoLines(String raw) {
      final body = _extractThinkTags(raw).body;
      final lines = body
          .split(RegExp(r'\r?\n'))
          .map(
            (l) => l
                .replaceFirst(RegExp(r'^(Line\s*[12]\s*[:\-]\s*)', caseSensitive: false), '')
                .replaceAll(RegExp(r'^["\u201C\u2018\s]+|["\u201D\u2019\s]+$'), '')
                .trim(),
          )
          .where((l) => l.isNotEmpty)
          .toList();
      final h = lines.isNotEmpty ? lines[0] : '';
      final s = lines.length >= 2 ? lines[1] : '';
      return (headline: h, subtitle: s);
    }

    try {
      final streamBuf = StringBuffer();
      final res = await _gateway
          .executeInteraction(
            provider: effectiveProvider,
            cancelToken: cancelToken,
            request: AnticInteractionRequest(
              modelIdentifier: targetModel.modelIdentifier,
              systemInstructions:
                  'Respond immediately with ONLY 2 short, original plain-text greeting lines separated by a newline. Diversify every greeting from the last 11 ones. Do not default to weather/daytime clichés, and never quote raw previous chat titles verbatim. No reasoning, no labels, no quotes.',
              temperature: 0.95,
              topP: 0.92,
              maxTokens: 220,
              reasoning: const AnticReasoningConfig(enabled: false, effort: 'off'),
              stream: true,
              messages: [AnticInteractionMessage.human(prompt.toString())],
            ),
            onStreamEvent: (ev) {
              if (cancelToken?.isCancelled == true) return;
              if (ev.type == AnticStreamEventType.textDelta && ev.text.isNotEmpty) {
                streamBuf.write(ev.text);
                final parsed = parseTwoLines(streamBuf.toString());
                if (parsed.headline.isNotEmpty || parsed.subtitle.isNotEmpty) {
                  onStreamUpdate?.call(parsed.headline, parsed.subtitle);
                }
              }
            },
          )
          .timeout(const Duration(seconds: 45));
      if (cancelToken?.isCancelled == true) return null;
      final finalRaw =
          res.text.trim().isNotEmpty ? res.text : streamBuf.toString();
      final parsed = parseTwoLines(finalRaw);
      if (parsed.headline.length < 4 || parsed.headline.length > 140) {
        return null;
      }
      final combined = parsed.subtitle.isNotEmpty
          ? '${parsed.headline} / ${parsed.subtitle}'
          : parsed.headline;
      final updatedHistory = <String>[...previousGreetings];
      updatedHistory.remove(combined);
      updatedHistory.add(combined);
      while (updatedHistory.length > _recentGreetingHistoryLimit) {
        updatedHistory.removeAt(0);
      }
      _sessionRecentGreetings
        ..clear()
        ..addAll(updatedHistory);
      try {
        await ref.read(appPrefsStoreProvider).write(
          _recentGreetingsPrefKey,
          jsonEncode(updatedHistory),
        );
      } catch (_) {}
      return parsed;
    } catch (_) {
      return null;
    }
  }
}

final modelHubControllerProvider =
    NotifierProvider.family<ModelHubController, ModelHubState, String>(
      ModelHubController.new,
    );
