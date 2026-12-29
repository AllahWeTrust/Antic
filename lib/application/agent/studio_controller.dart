import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Offset, Size;
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/agent/agent_trigger.dart';
import '../../domain/agent/agent_types.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/workspace.dart';
import '../../infrastructure/agent/agent_templates.dart';
import '../../infrastructure/agent/sample_agent_seeder.dart';
import '../app_prefs_provider.dart';
import '../providers.dart';
import '../server/local_host_controller.dart';
import '../server/workspace_sync_bus.dart';
import '../server/workspace_sync_service.dart';
import 'agent_execution_layer.dart';

/// A model configured at the workspace level (either running directly inside
/// ANTIC's built-in local runtime or via a configured remote provider).
class WorkspaceModelEntry {
  const WorkspaceModelEntry({
    required this.id,
    required this.name,
    required this.source,
    required this.isLocal,
  });

  final String id;
  final String name;
  final String source; // e.g. 'Local Runtime (Built-in)' or 'OpenAI'
  final bool isLocal;

  String get displayLabel =>
      isLocal ? '$name · Local (Built-in)' : '$name · $source';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'source': source,
    'isLocal': isLocal,
  };

  factory WorkspaceModelEntry.fromJson(Map<String, dynamic> j) =>
      WorkspaceModelEntry(
        id: j['id'] as String,
        name: j['name'] as String,
        source: j['source'] as String? ?? 'Local Runtime',
        isLocal: j['isLocal'] as bool? ?? true,
      );
}

const List<WorkspaceModelEntry> kDefaultWorkspaceModels = [
  WorkspaceModelEntry(
    id: 'local-llama-8b',
    name: 'Llama 3.3 8B (GGUF)',
    source: 'Local Runtime',
    isLocal: true,
  ),
  WorkspaceModelEntry(
    id: 'local-qwen-14b',
    name: 'Qwen 2.5 Coder 14B (GGUF)',
    source: 'Local Runtime',
    isLocal: true,
  ),
  WorkspaceModelEntry(
    id: 'cloud-gpt-4.1',
    name: 'gpt-4.1',
    source: 'OpenAI',
    isLocal: false,
  ),
  WorkspaceModelEntry(
    id: 'cloud-claude-3.7',
    name: 'claude-3.7-sonnet',
    source: 'Anthropic',
    isLocal: false,
  ),
];

/// State of one open floating/dockable agent chat window.
class ChatWindowState {
  const ChatWindowState({
    required this.agentId,
    required this.offset,
    required this.size,
    this.dock = ChatWindowDock.floating,
    required this.zOrder,
  });

  final String agentId;
  final Offset offset;
  final Size size;
  final ChatWindowDock dock;
  final int zOrder;

  ChatWindowState copyWith({
    Offset? offset,
    Size? size,
    ChatWindowDock? dock,
    int? zOrder,
  }) => ChatWindowState(
    agentId: agentId,
    offset: offset ?? this.offset,
    size: size ?? this.size,
    dock: dock ?? this.dock,
    zOrder: zOrder ?? this.zOrder,
  );
}

/// Persisted geometry, docking, and tab state for the Unified Agent Panel.
class AgentPanelState {
  const AgentPanelState({
    this.isOpen = false,
    this.agentId,
    this.openAgentIds = const [],
    this.activeTab = AgentPanelTab.chat,
    this.dock = AgentPanelDock.floating,
    this.floatingOffset = const Offset(86, 54),
    this.floatingSize = const Size(520, 560),
    this.dockWidth = 440,
    this.dockHeight = 340,
    this.collapsed = false,
    this.maximized = false,
  });

  final bool isOpen;
  final String? agentId;
  final List<String> openAgentIds;
  final AgentPanelTab activeTab;
  final AgentPanelDock dock;
  final Offset floatingOffset;
  final Size floatingSize;
  final double dockWidth;
  final double dockHeight;
  final bool collapsed;
  final bool maximized;

  AgentPanelState copyWith({
    bool? isOpen,
    String? Function()? agentId,
    List<String>? openAgentIds,
    AgentPanelTab? activeTab,
    AgentPanelDock? dock,
    Offset? floatingOffset,
    Size? floatingSize,
    double? dockWidth,
    double? dockHeight,
    bool? collapsed,
    bool? maximized,
  }) => AgentPanelState(
    isOpen: isOpen ?? this.isOpen,
    agentId: agentId != null ? agentId() : this.agentId,
    openAgentIds: openAgentIds ?? this.openAgentIds,
    activeTab: activeTab ?? this.activeTab,
    dock: dock ?? this.dock,
    floatingOffset: floatingOffset ?? this.floatingOffset,
    floatingSize: floatingSize ?? this.floatingSize,
    dockWidth: dockWidth ?? this.dockWidth,
    dockHeight: dockHeight ?? this.dockHeight,
    collapsed: collapsed ?? this.collapsed,
    maximized: maximized ?? this.maximized,
  );

  Map<String, dynamic> toPrefsJson() => {
    'open': isOpen,
    'agentId': agentId,
    'openAgentIds': openAgentIds,
    'tab': activeTab.wireName,
    'dock': dock.wireName,
    'fx': floatingOffset.dx,
    'fy': floatingOffset.dy,
    'fw': floatingSize.width,
    'fh': floatingSize.height,
    'dw': dockWidth,
    'dh': dockHeight,
    'collapsed': collapsed,
    'maximized': maximized,
  };

  static AgentPanelState fromPrefsJson(String? raw) {
    if (raw == null || raw.isEmpty) return const AgentPanelState();
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final rawOpenIds = (m['openAgentIds'] as List?)
              ?.map((e) => e?.toString() ?? '')
              .where((e) => e.isNotEmpty)
              .toList(growable: false) ??
          const <String>[];
      final restoredAgentId = (m['agentId'] as String?)?.trim();
      return AgentPanelState(
        isOpen: m['open'] == true &&
            (rawOpenIds.isNotEmpty ||
                (restoredAgentId != null && restoredAgentId.isNotEmpty)),
        agentId: restoredAgentId?.isNotEmpty == true ? restoredAgentId : null,
        openAgentIds: rawOpenIds,
        activeTab: AgentPanelTab.fromWire(m['tab'] as String?),
        dock: AgentPanelDock.fromWire(m['dock'] as String?),
        floatingOffset: Offset(
          (m['fx'] as num?)?.toDouble() ?? 86,
          (m['fy'] as num?)?.toDouble() ?? 54,
        ),
        floatingSize: Size(
          ((m['fw'] as num?)?.toDouble() ?? 520).clamp(320.0, 1200.0),
          ((m['fh'] as num?)?.toDouble() ?? 560).clamp(260.0, 960.0),
        ),
        dockWidth: ((m['dw'] as num?)?.toDouble() ?? 440).clamp(260.0, 2400.0),
        dockHeight: ((m['dh'] as num?)?.toDouble() ?? 340).clamp(180.0, 1600.0),
        collapsed: m['collapsed'] == true,
        maximized: m['maximized'] == true,
      );
    } catch (_) {
      return const AgentPanelState();
    }
  }
}

/// Active delegation pulse animated across Radial, Tree, and 3D Graph edges.
class ActiveDelegation {
  const ActiveDelegation({
    required this.id,
    required this.sourceAgentId,
    required this.targetAgentId,
    required this.label,
  });

  final String id;
  final String sourceAgentId;
  final String targetAgentId;
  final String label;
}

class StudioState {
  const StudioState({
    required this.workspaceId,
    this.agents = const [],
    this.agentModelLabels = const {},
    this.relationships = const [],
    this.viewMode = HierarchyViewMode.radial,
    this.treeOrientation = TreeOrientation.vertical,
    this.selectedAgentId,
    this.selectedAgentIds = const {},
    this.connectingFromId,
    this.collapsedIds = const {},
    this.customPositions = const {},
    this.openChatWindows = const [],
    this.agentPanel = const AgentPanelState(),
    this.workspaceModels = kDefaultWorkspaceModels,
    this.thinkingAgentIds = const {},
    this.activeDelegations = const [],
    this.sidebarDock = SidebarDockSide.left,
    this.sidebarEdgeOffset = 0.0,
    this.sidebarExpanded = false,
    this.inspectorOpen = false,
    this.activeSection = StudioSection.agentStudio,
    this.canvasZoom = 0.92,
    this.canvasPan = Offset.zero,
    this.isLoading = true,
    this.isRemoteSyncing = false,
    this.error,
    this.remoteSyncError,
  });

  final String workspaceId;
  final List<AgentEntity> agents;
  final Map<String, String> agentModelLabels;
  final List<AgentRelationship> relationships;
  final HierarchyViewMode viewMode;
  final TreeOrientation treeOrientation;
  final String? selectedAgentId;
  final Set<String> selectedAgentIds;

  /// When non-null, clicking another node creates a relationship edge from this node.
  final String? connectingFromId;
  final Set<String> collapsedIds;

  /// Persisted per-view custom node positions (`viewMode -> {agentId: (x, y)}`).
  final Map<HierarchyViewMode, Map<String, (double, double)>> customPositions;
  final List<ChatWindowState> openChatWindows;
  final AgentPanelState agentPanel;
  final List<WorkspaceModelEntry> workspaceModels;
  final Set<String> thinkingAgentIds;
  final List<ActiveDelegation> activeDelegations;
  final SidebarDockSide sidebarDock;
  final double sidebarEdgeOffset;
  final bool sidebarExpanded;
  final bool inspectorOpen;
  final StudioSection activeSection;
  final double canvasZoom;
  final Offset canvasPan;
  final bool isLoading;
  final bool isRemoteSyncing;
  final Object? error;
  final String? remoteSyncError;

  AgentEntity? get selectedAgent => selectedAgentId == null
      ? null
      : agents.where((a) => a.id == selectedAgentId).firstOrNull;

  AgentEntity? get panelAgent {
    final id = agentPanel.agentId;
    if (id == null) return null;
    return agents.where((a) => a.id == id).firstOrNull;
  }

  StudioState copyWith({
    List<AgentEntity>? agents,
    Map<String, String>? agentModelLabels,
    List<AgentRelationship>? relationships,
    HierarchyViewMode? viewMode,
    TreeOrientation? treeOrientation,
    String? Function()? selectedAgentId,
    Set<String>? selectedAgentIds,
    String? Function()? connectingFromId,
    Set<String>? collapsedIds,
    Map<HierarchyViewMode, Map<String, (double, double)>>? customPositions,
    List<ChatWindowState>? openChatWindows,
    AgentPanelState? agentPanel,
    List<WorkspaceModelEntry>? workspaceModels,
    Set<String>? thinkingAgentIds,
    List<ActiveDelegation>? activeDelegations,
    SidebarDockSide? sidebarDock,
    double? sidebarEdgeOffset,
    bool? sidebarExpanded,
    bool? inspectorOpen,
    StudioSection? activeSection,
    double? canvasZoom,
    Offset? canvasPan,
    bool? isLoading,
    bool? isRemoteSyncing,
    Object? Function()? error,
    String? Function()? remoteSyncError,
  }) => StudioState(
    workspaceId: workspaceId,
    agents: agents ?? this.agents,
    agentModelLabels: agentModelLabels ?? this.agentModelLabels,
    relationships: relationships ?? this.relationships,
    viewMode: viewMode ?? this.viewMode,
    treeOrientation: treeOrientation ?? this.treeOrientation,
    selectedAgentId: selectedAgentId != null
        ? selectedAgentId()
        : this.selectedAgentId,
    selectedAgentIds: selectedAgentIds ?? this.selectedAgentIds,
    connectingFromId: connectingFromId != null
        ? connectingFromId()
        : this.connectingFromId,
    collapsedIds: collapsedIds ?? this.collapsedIds,
    customPositions: customPositions ?? this.customPositions,
    openChatWindows: openChatWindows ?? this.openChatWindows,
    agentPanel: agentPanel ?? this.agentPanel,
    workspaceModels: workspaceModels ?? this.workspaceModels,
    thinkingAgentIds: thinkingAgentIds ?? this.thinkingAgentIds,
    activeDelegations: activeDelegations ?? this.activeDelegations,
    sidebarDock: sidebarDock ?? this.sidebarDock,
    sidebarEdgeOffset: sidebarEdgeOffset ?? this.sidebarEdgeOffset,
    sidebarExpanded: sidebarExpanded ?? this.sidebarExpanded,
    inspectorOpen: inspectorOpen ?? this.inspectorOpen,
    activeSection: activeSection ?? this.activeSection,
    canvasZoom: canvasZoom ?? this.canvasZoom,
    canvasPan: canvasPan ?? this.canvasPan,
    isLoading: isLoading ?? this.isLoading,
    isRemoteSyncing: isRemoteSyncing ?? this.isRemoteSyncing,
    error: error != null ? error() : this.error,
    remoteSyncError: remoteSyncError != null
        ? remoteSyncError()
        : this.remoteSyncError,
  );
}

class CreateAgentInput {
  const CreateAgentInput({
    required this.name,
    this.description,
    required this.iconKey,
    this.type = AgentType.specialized,
    this.parentId,
    this.primaryModelId,
    this.modelProvider = 'OpenAI',
    this.modelName = 'gpt-4.1',
    this.readKnowledge = true,
    this.executeTools = true,
    this.canDelegate = false,
    this.canCommunicate = true,
  });

  final String name;
  final String? description;
  final String iconKey;
  final AgentType type;
  final String? parentId;
  final String? primaryModelId;
  final String modelProvider;
  final String modelName;
  final bool readKnowledge;
  final bool executeTools;
  final bool canDelegate;
  final bool canCommunicate;
}

class StudioController extends Notifier<StudioState> {
  StudioController(this.workspaceId);

  final String workspaceId;
  static const _uuid = Uuid();
  int _nextZ = 1;
  final List<Timer> _pulseTimers = [];
  final Set<String> _locallyExecutingAgentIds = {};
  Timer? _remotePushDebounce;
  Timer? _wsReconnectTimer;
  Timer? _wsPingTimer;
  WebSocketChannel? _syncSocket;
  StreamSubscription<dynamic>? _syncSocketSub;
  StreamSubscription<String>? _syncBusSub;
  StreamSubscription<String>? _remoteAppliedSub;
  StreamSubscription<LiveAgentStreamSnapshot>? _localStreamDeltaSub;
  String? _lastRemoteSyncSig;
  bool _initialRemotePullDone = false;
  bool _remoteSyncInFlight = false;
  bool _pendingRemotePull = false;
  bool _pendingRemotePush = false;
  bool _awaitingWsPong = false;
  int _localMutationSeq = 0;
  Workspace? _pendingPullWorkspace;

  AgentRepository get _repo => ref.read(agentRepositoryProvider);

  @override
  StudioState build() {
    _syncBusSub = WorkspaceSyncBus.instance.stream.listen((changedWsId) {
      if ((changedWsId == workspaceId || changedWsId == '*') && ref.mounted) {
        _scheduleRemotePush();
      }
    });
    _remoteAppliedSub =
        WorkspaceSyncBus.instance.remoteAppliedStream.listen((changedWsId) {
      if (changedWsId == workspaceId && ref.mounted && !_remoteSyncInFlight) {
        ref.read(usageRefreshTickProvider.notifier).bump();
        unawaited(_reloadFromLocalRepo());
      }
    });
    _localStreamDeltaSub =
        WorkspaceSyncBus.instance.localStreamDeltaStream.listen((snap) {
      if (snap.workspaceId != workspaceId || !ref.mounted) return;
      final payload = snap.toJson();
      // Remote Web/Client: relay live thinking/text tokens to Host + peer browsers over WS.
      // (Desktop Host relays localStreamDeltaStream directly in _IoLocalHostController
      // for ALL workspaces without duplicating WS frames.)
      final wsSock = _syncSocket;
      if (wsSock != null) {
        try {
          wsSock.sink.add(
            jsonEncode({'type': 'agent_stream_delta', ...payload}),
          );
        } catch (_) {}
      }
    });
    ref.onDispose(() {
      for (final t in _pulseTimers) {
        t.cancel();
      }
      _remotePushDebounce?.cancel();
      _wsReconnectTimer?.cancel();
      _wsPingTimer?.cancel();
      unawaited(_syncBusSub?.cancel());
      unawaited(_remoteAppliedSub?.cancel());
      unawaited(_localStreamDeltaSub?.cancel());
      unawaited(_syncSocketSub?.cancel());
      unawaited(_syncSocket?.sink.close());
    });
    Future.microtask(_load);
    return StudioState(workspaceId: workspaceId);
  }

  /// Derives every agent's [AgentType] strictly from its position in the
  /// hierarchy:
  /// - No parent (`parentId == null`) → [AgentType.rootOrchestrator]
  /// - Has at least one child → [AgentType.orchestrator]
  /// - Leaf node → [AgentType.specialized]
  static List<AgentEntity> deriveHierarchyTypes(List<AgentEntity> agents) {
    final parentsWithChildren = <String>{
      for (final a in agents)
        if (a.parentId != null) a.parentId!,
    };
    return [
      for (final a in agents)
        a.copyWith(
          type: a.parentId == null
              ? AgentType.rootOrchestrator
              : parentsWithChildren.contains(a.id)
              ? AgentType.orchestrator
              : AgentType.specialized,
        ),
    ];
  }

  Future<List<AgentEntity>> _syncHierarchyTypes(List<AgentEntity> raw) async {
    final derived = deriveHierarchyTypes(raw);
    for (var i = 0; i < raw.length; i++) {
      if (raw[i].type != derived[i].type) {
        await _repo.saveAgent(derived[i]);
      }
    }
    return derived;
  }

  WorkspaceSyncService get _syncService => WorkspaceSyncService(
    agentRepo: _repo,
    modelRepo: ref.read(modelRepositoryProvider),
    prefsStore: ref.read(appPrefsStoreProvider),
    speechRepo: ref.read(speechRepositoryProvider),
    workspaceRepo: ref.read(workspaceRepositoryProvider),
    usageRepo: ref.read(usageRepositoryProvider),
  );

  String? _initialRemoteSyncError;

  Future<void> _pullRemoteAgentsIfConnected(Workspace? ws) async {
    if (ws == null ||
        (ws.deployment != DeploymentType.custom &&
            ws.deployment != DeploymentType.cloud)) {
      _initialRemoteSyncError = null;
      _initialRemotePullDone = true;
      return;
    }
    _remoteSyncInFlight = true;
    try {
      final res = await _syncService.pullFromRemoteDetailed(ws);
      if (res.outcome == RemoteSyncOutcome.notRemote) {
        _initialRemoteSyncError = null;
        _initialRemotePullDone = true;
        return;
      }
      if (res.isOk && res.signature != null) {
        _initialRemoteSyncError = null;
        _lastRemoteSyncSig = res.signature;
        _initialRemotePullDone = true;
        if (ref.mounted) {
          state = state.copyWith(remoteSyncError: () => null);
        }
        unawaited(_connectRemoteWebSocket(ws));
      } else {
        _initialRemoteSyncError = res.errorMessage;
        if (ref.mounted) {
          state = state.copyWith(remoteSyncError: () => res.errorMessage);
        }
        _scheduleWsReconnect(ws);
      }
    } finally {
      _remoteSyncInFlight = false;
      if (!_initialRemotePullDone) {
        // Never flush pre-pull local edits over an un-pulled remote workspace.
        _pendingRemotePush = false;
      }
    }
  }

  Future<void> retryRemoteSync() async {
    final ws = await ref.read(workspaceRepositoryProvider).findById(workspaceId);
    if (ws == null) return;
    if (ref.mounted) {
      state = state.copyWith(isRemoteSyncing: true);
    }
    try {
      await _pullRemoteAgentsIfConnected(ws);
      await _reloadFromLocalRepo();
    } finally {
      if (ref.mounted) {
        state = state.copyWith(isRemoteSyncing: false);
      }
    }
  }

  Future<void> _connectRemoteWebSocket(Workspace ws) async {
    if (!ref.mounted ||
        (ws.deployment != DeploymentType.custom &&
            ws.deployment != DeploymentType.cloud)) {
      return;
    }
    final loc = ws.location.trim();
    if (loc.isEmpty) return;
    Uri httpOrigin;
    try {
      httpOrigin = parseServerAddress(loc);
    } catch (_) {
      return;
    }
    final wsScheme = httpOrigin.scheme == 'https' ? 'wss' : 'ws';
    final wsUri = Uri(
      scheme: wsScheme,
      host: httpOrigin.host,
      port: httpOrigin.hasPort ? httpOrigin.port : null,
      path: '/api/v1/workspaces/${Uri.encodeComponent(workspaceId)}/ws',
    );
    _wsPingTimer?.cancel();
    await _syncSocketSub?.cancel();
    try {
      await _syncSocket?.sink.close();
    } catch (_) {}

    try {
      final token = await _syncService.resolveToken(ws, httpOrigin.origin);
      final channel = WebSocketChannel.connect(wsUri);
      _syncSocket = channel;
      await channel.ready;
      if (!ref.mounted || _syncSocket != channel) {
        try {
          await channel.sink.close();
        } catch (_) {}
        return;
      }
      if (token.isNotEmpty) {
        channel.sink.add(jsonEncode({'type': 'auth', 'token': token}));
      }
      // Keep Cloudflare Tunnel wss:// connections alive and detect half-open
      // dropped sockets via pong watchdog (Cloudflare drops idle sockets ~100s).
      _awaitingWsPong = false;
      _wsPingTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        if (!ref.mounted || _syncSocket != channel) {
          _wsPingTimer?.cancel();
          return;
        }
        if (_awaitingWsPong) {
          _wsPingTimer?.cancel();
          try {
            unawaited(channel.sink.close());
          } catch (_) {}
          _scheduleWsReconnect(ws);
          return;
        }
        _awaitingWsPong = true;
        try {
          channel.sink.add(jsonEncode({'type': 'ping'}));
        } catch (_) {
          _wsPingTimer?.cancel();
          _scheduleWsReconnect(ws);
        }
      });
      _syncSocketSub = channel.stream.listen(
        (raw) {
          if (!ref.mounted) return;
          try {
            final msg = jsonDecode(raw.toString());
            if (msg is Map && msg['type'] == 'pong') {
              _awaitingWsPong = false;
              return;
            }
            if (msg is Map &&
                (msg['type'] == 'workspace_changed' ||
                    msg['type'] == 'ready')) {
              _awaitingWsPong = false;
              unawaited(_pullRemoteChangeCoalesced(ws));
            } else if (msg is Map && msg['type'] == 'runtime_changed') {
              _awaitingWsPong = false;
              WorkspaceSyncBus.instance.notifyRemoteRuntimeChanged();
            } else if (msg is Map && msg['type'] == 'agent_stream_delta') {
              _awaitingWsPong = false;
              final snap = LiveAgentStreamSnapshot.tryFromJson(
                Map<String, dynamic>.from(msg),
              );
              if (snap != null) {
                WorkspaceSyncBus.instance.notifyRemoteStreamDelta(snap);
              }
            }
          } catch (_) {}
        },
        onDone: () => _scheduleWsReconnect(ws),
        onError: (_) => _scheduleWsReconnect(ws),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleWsReconnect(ws);
    }
  }

  /// Pulls the latest remote snapshot without ever dropping a WebSocket
  /// `workspace_changed` notification that arrives while another sync or
  /// debounced push is already in flight.
  Future<void> _pullRemoteChangeCoalesced(Workspace ws) async {
    if (!ref.mounted) return;
    if (_remoteSyncInFlight || _remotePushDebounce?.isActive == true) {
      _pendingRemotePull = true;
      _pendingPullWorkspace = ws;
      return;
    }
    _remoteSyncInFlight = true;
    try {
      do {
        _pendingRemotePull = false;
        final target = _pendingPullWorkspace ?? ws;
        _pendingPullWorkspace = null;
        final pullStartSeq = _localMutationSeq;
        final res = await _syncService.pullFromRemoteDetailed(
          target,
          previousSignature: _lastRemoteSyncSig,
          shouldAbortImport: () =>
              _localMutationSeq != pullStartSeq ||
              _remotePushDebounce?.isActive == true ||
              _pendingRemotePush,
        );
        if (!ref.mounted) return;
        final abortedForLocal =
            _localMutationSeq != pullStartSeq ||
            _remotePushDebounce?.isActive == true ||
            _pendingRemotePush;
        if (abortedForLocal) {
          _pendingRemotePush = true;
          break;
        }
        if (res.isOk &&
            res.signature != null &&
            res.signature != _lastRemoteSyncSig) {
          _lastRemoteSyncSig = res.signature;
          state = state.copyWith(remoteSyncError: () => null);
          await _reloadFromLocalRepo();
        } else if (!res.isOk) {
          state = state.copyWith(
            remoteSyncError: () => res.errorMessage,
          );
        }
      } while (_pendingRemotePull &&
          ref.mounted &&
          _remotePushDebounce?.isActive != true);
    } finally {
      _remoteSyncInFlight = false;
      if (_pendingRemotePush && ref.mounted) {
        _pendingRemotePush = false;
        unawaited(Future.microtask(_pushRemoteAgentsIfConnected));
      } else if (_pendingRemotePull &&
          ref.mounted &&
          _remotePushDebounce?.isActive != true) {
        final nextWs = _pendingPullWorkspace ?? ws;
        _pendingPullWorkspace = null;
        unawaited(Future.microtask(() => _pullRemoteChangeCoalesced(nextWs)));
      }
    }
  }

  void _scheduleWsReconnect(Workspace ws) {
    if (!ref.mounted) return;
    _wsReconnectTimer?.cancel();
    _wsReconnectTimer = Timer(const Duration(seconds: 3), () {
      if (ref.mounted) unawaited(_connectRemoteWebSocket(ws));
    });
  }

  /// Debounced push to the host `antic-server` whenever any edit occurs on a
  /// connected remote workspace, OR instant WebSocket broadcast when editing on
  /// the host Desktop machine so all connected browsers update immediately.
  void _scheduleRemotePush() {
    if (!ref.mounted) return;
    _localMutationSeq++;
    ref
        .read(localHostControllerProvider.notifier)
        .notifyWorkspaceChanged(workspaceId);
    if (!_initialRemotePullDone) return;
    _remotePushDebounce?.cancel();
    _remotePushDebounce = Timer(const Duration(milliseconds: 350), () {
      if (ref.mounted) unawaited(_pushRemoteAgentsIfConnected());
    });
  }

  Future<void> _pushRemoteAgentsIfConnected() async {
    if (!_initialRemotePullDone) return;
    if (_remoteSyncInFlight) {
      _pendingRemotePush = true;
      return;
    }
    _remoteSyncInFlight = true;
    try {
      do {
        _pendingRemotePush = false;
        final ws =
            await ref.read(workspaceRepositoryProvider).findById(workspaceId);
        if (ws == null) return;
        final sig = await _syncService.pushToRemoteWithSignature(ws);
        if (sig != null) {
          // Update signature so the next poll does not redundantly reload our own push.
          _lastRemoteSyncSig = sig;
        }
      } while (_pendingRemotePush && ref.mounted);
    } catch (_) {
    } finally {
      _remoteSyncInFlight = false;
      if (_pendingRemotePush && ref.mounted) {
        unawaited(Future.microtask(_pushRemoteAgentsIfConnected));
      } else if (_pendingRemotePull && ref.mounted) {
        final nextWs = _pendingPullWorkspace;
        _pendingPullWorkspace = null;
        if (nextWs != null) {
          unawaited(Future.microtask(() => _pullRemoteChangeCoalesced(nextWs)));
        }
      }
    }
  }

  /// Validates `agent_active_conv_<id>` and `AgentStatus.active` against actual
  /// conversation messages & staleness (5m max without updates) so crashed,
  /// restarted, or already-finished turns NEVER leave agents permanently stuck
  /// spinning or `Active`.
  Future<({List<AgentEntity> agents, Set<String> thinkingIds})>
  _reconcileActiveThinkingAgents(
    List<AgentEntity> agents, {
    required bool suppressSync,
  }) async {
    final thinking = <String>{};
    final updatedAgents = List<AgentEntity>.from(agents);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    const staleThresholdMs = 5 * 60 * 1000;

    Future<void> healAgent(int idx, AgentEntity a, bool clearPref) async {
      if (clearPref) {
        try {
          await _repo.writeStudioPref(
            workspaceId,
            'agent_active_conv_${a.id}',
            '',
          );
        } catch (_) {}
      }
      if (a.status == AgentStatus.active) {
        final healed = a.copyWith(status: AgentStatus.idle);
        updatedAgents[idx] = healed;
        try {
          await _repo.saveAgent(healed);
        } catch (_) {}
      }
    }

    for (var i = 0; i < updatedAgents.length; i++) {
      final a = updatedAgents[i];
      final raw = await _repo.readStudioPref(
        workspaceId,
        'agent_active_conv_${a.id}',
      );
      final trimmed = (raw ?? '').trim();
      if (trimmed.isEmpty) {
        if (a.status == AgentStatus.active) {
          if (suppressSync) {
            await WorkspaceSyncBus.instance.runSuppressed(
              workspaceId,
              () => healAgent(i, a, false),
            );
          } else {
            await healAgent(i, a, false);
          }
        }
        continue;
      }
      final sep = trimmed.indexOf('|');
      final convId = sep > 0 ? trimmed.substring(0, sep) : trimmed;
      final startedMs =
          sep > 0 ? int.tryParse(trimmed.substring(sep + 1)) : null;
      final isTooOld = startedMs != null && (nowMs - startedMs) > staleThresholdMs;
      var alreadyFinished = false;
      try {
        final msgs = await _repo.listMessages(convId);
        if (msgs.isEmpty || msgs.last.role != 'user') {
          alreadyFinished = true;
        }
      } catch (_) {}

      if (alreadyFinished || isTooOld) {
        if (suppressSync) {
          await WorkspaceSyncBus.instance.runSuppressed(
            workspaceId,
            () => healAgent(i, a, true),
          );
        } else {
          await healAgent(i, a, true);
        }
      } else {
        thinking.add(a.id);
      }
    }
    return (agents: updatedAgents, thinkingIds: thinking);
  }

  Future<void> _reloadFromLocalRepo() async {
    try {
      final rawAgents = await _repo.listByWorkspace(workspaceId);
      final syncedAgents = await WorkspaceSyncBus.instance.runSuppressed(
        workspaceId,
        () => _syncHierarchyTypes(rawAgents),
      );
      final reconciled = await _reconcileActiveThinkingAgents(
        syncedAgents,
        suppressSync: true,
      );
      final agents = reconciled.agents;
      final rels = await _repo.listRelationships(workspaceId);
      final modelLabels = await _loadModelLabels(agents);
      final dockRaw = await _repo.readStudioPref(workspaceId, 'sidebar_dock');
      final edgeOffsetRaw = await _repo.readStudioPref(
        workspaceId,
        'sidebar_edge_offset',
      );
      final expRaw = await _repo.readStudioPref(
        workspaceId,
        'sidebar_expanded',
      );
      final viewRaw = await _repo.readStudioPref(workspaceId, 'view_mode');
      final secRaw = await _repo.readStudioPref(workspaceId, 'active_section');
      final customPos = <HierarchyViewMode, Map<String, (double, double)>>{};
      for (final mode in HierarchyViewMode.values) {
        final rawPos = await _repo.readStudioPref(
          workspaceId,
          'node_positions_${mode.wireName}',
        );
        if (rawPos != null && rawPos.trim().isNotEmpty) {
          try {
            final decoded = jsonDecode(rawPos);
            if (decoded is Map) {
              final map = <String, (double, double)>{};
              for (final e in decoded.entries) {
                final v = e.value;
                if (v is List && v.length >= 2 && v[0] is num && v[1] is num) {
                  map[e.key.toString()] = (
                    (v[0] as num).toDouble(),
                    (v[1] as num).toDouble(),
                  );
                } else if (v is Map && v['x'] is num && v['y'] is num) {
                  map[e.key.toString()] = (
                    (v['x'] as num).toDouble(),
                    (v['y'] as num).toDouble(),
                  );
                }
              }
              customPos[mode] = map;
            }
          } catch (_) {}
        } else {
          customPos[mode] = const {};
        }
      }
      if (!ref.mounted) return;
      final delegationThinking = <String>{
        for (final d in state.activeDelegations) d.targetAgentId,
      };
      final syncedThinking = <String>{
        ...delegationThinking,
        ..._locallyExecutingAgentIds,
        ...reconciled.thinkingIds,
      };
      final liveAgents = [
        for (final a in agents)
          _locallyExecutingAgentIds.contains(a.id) &&
                  a.status != AgentStatus.active
              ? a.copyWith(status: AgentStatus.active)
              : a,
      ];
      state = state.copyWith(
        agents: liveAgents,
        agentModelLabels: modelLabels,
        relationships: rels,
        customPositions: customPos,
        thinkingAgentIds: syncedThinking,
        sidebarDock: dockRaw != null ? SidebarDockSide.fromWire(dockRaw) : null,
        sidebarEdgeOffset: double.tryParse(edgeOffsetRaw ?? ''),
        sidebarExpanded: expRaw != null ? expRaw == 'true' : null,
        viewMode: viewRaw != null ? HierarchyViewMode.fromWire(viewRaw) : null,
        activeSection: secRaw != null ? _parseStudioSection(secRaw) : null,
      );
      for (final a in agents) {
        ref.invalidate(agentResourcesProvider(a.id));
      }
    } catch (_) {}
  }

  Future<void> _load() async {
    try {
      // Only seed sample agents for demo workspaces. Real user-created
      // workspaces start empty unless the user explicitly loads a template.
      final ws = await ref.read(workspaceRepositoryProvider).findById(workspaceId);
      if (ws?.isDemo == true) {
        await SampleAgentSeeder(_repo).seedIfEmpty(workspaceId);
      }
      await _pullRemoteAgentsIfConnected(ws);
      final rawAgents = await _repo.listByWorkspace(workspaceId);
      final agents = await WorkspaceSyncBus.instance.runSuppressed(
        workspaceId,
        () => _syncHierarchyTypes(rawAgents),
      );
      final rels = await _repo.listRelationships(workspaceId);
      final dockRaw = await _repo.readStudioPref(workspaceId, 'sidebar_dock');
      final edgeOffsetRaw = await _repo.readStudioPref(
        workspaceId,
        'sidebar_edge_offset',
      );
      final expRaw = await _repo.readStudioPref(
        workspaceId,
        'sidebar_expanded',
      );
      final viewRaw = await _repo.readStudioPref(workspaceId, 'view_mode');
      final secRaw = await _repo.readStudioPref(workspaceId, 'active_section');
      final panelRaw = await _repo.readStudioPref(
        workspaceId,
        'agent_panel_prefs',
      );

      final loadedPositions = <HierarchyViewMode, Map<String, (double, double)>>{};
      for (final mode in HierarchyViewMode.values) {
        final raw = await _repo.readStudioPref(
          workspaceId,
          'node_positions_${mode.wireName}',
        );
        if (raw != null && raw.isNotEmpty) {
          try {
            final decoded = jsonDecode(raw) as Map<String, dynamic>;
            loadedPositions[mode] = {
              for (final e in decoded.entries)
                if (e.value is List && (e.value as List).length == 2)
                  e.key: (
                    ((e.value as List)[0] as num).toDouble(),
                    ((e.value as List)[1] as num).toDouble(),
                  ),
            };
          } catch (_) {
            // Ignore malformed pref and fall back to computed layout.
          }
        }
      }

      final modelsRaw = await _repo.readStudioPref(
        workspaceId,
        'workspace_models',
      );
      List<WorkspaceModelEntry> models = kDefaultWorkspaceModels;
      if (modelsRaw != null && modelsRaw.isNotEmpty) {
        try {
          final list = jsonDecode(modelsRaw) as List<dynamic>;
          models = list
              .whereType<Map<String, dynamic>>()
              .map(WorkspaceModelEntry.fromJson)
              .toList(growable: false);
        } catch (_) {}
      }

      final modelLabels = await _loadModelLabels(agents);
      final reconciled = await _reconcileActiveThinkingAgents(
        agents,
        suppressSync: true,
      );
      if (!ref.mounted) return;
      final healedAgents = reconciled.agents;
      final defaultSelected = healedAgents.length > 1
          ? healedAgents[1].id
          : healedAgents.firstOrNull?.id;
      final initialThinking = reconciled.thinkingIds;
      state = state.copyWith(
        agents: healedAgents,
        agentModelLabels: modelLabels,
        relationships: rels,
        thinkingAgentIds: initialThinking,
        customPositions: loadedPositions,
        agentPanel: () {
          final restored = AgentPanelState.fromPrefsJson(panelRaw);
          final validIds = agents.map((a) => a.id).toSet();
          final cleanOpen = restored.openAgentIds
              .where(validIds.contains)
              .toList(growable: false);
          final cleanActive =
              restored.agentId != null && validIds.contains(restored.agentId)
                  ? restored.agentId
                  : (cleanOpen.isNotEmpty ? cleanOpen.first : null);
          return restored.copyWith(
            isOpen: restored.isOpen && cleanActive != null,
            agentId: () => cleanActive,
            openAgentIds: cleanOpen.isNotEmpty
                ? cleanOpen
                : (cleanActive != null ? [cleanActive] : const []),
          );
        }(),
        workspaceModels: models.isEmpty ? kDefaultWorkspaceModels : models,
        viewMode: viewRaw == null
            ? state.viewMode
            : HierarchyViewMode.fromWire(viewRaw),
        activeSection: secRaw == null
            ? state.activeSection
            : _parseStudioSection(secRaw),
        sidebarDock: SidebarDockSide.fromWire(dockRaw),
        sidebarEdgeOffset:
            double.tryParse(edgeOffsetRaw ?? '')?.clamp(0.0, 1.0) ?? 0.0,
        sidebarExpanded: expRaw == 'true',
        selectedAgentId: () => state.selectedAgentId ?? defaultSelected,
        isLoading: false,
        error: () => null,
        remoteSyncError: () => _initialRemoteSyncError,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(isLoading: false, error: () => e);
    }
  }

  Future<void> refresh() => _load();

  /// Reloads Studio state from the local Drift repository WITHOUT pulling a
  /// stale snapshot from a remote server (safe immediately after local tool
  /// mutations before the debounced sync push completes).
  Future<void> reloadLocal() => _reloadFromLocalRepo();

  /// Loads one of the curated templates from [AgentTemplateCatalog].
  Future<void> loadTemplate(String templateId) async {
    await AgentTemplateCatalog.applyTemplate(_repo, workspaceId, templateId);
    await _reloadFromLocalRepo();
    _scheduleRemotePush();
  }

  Future<void> addWorkspaceModel({
    required String name,
    required String source,
    required bool isLocal,
  }) async {
    final entry = WorkspaceModelEntry(
      id: _uuid.v4(),
      name: name.trim(),
      source: isLocal ? 'Local Runtime' : source.trim(),
      isLocal: isLocal,
    );
    final next = [...state.workspaceModels, entry];
    state = state.copyWith(workspaceModels: next);
    await _repo.writeStudioPref(
      workspaceId,
      'workspace_models',
      jsonEncode(next.map((m) => m.toJson()).toList()),
    );
  }

  Future<void> removeWorkspaceModel(String modelId) async {
    final next = state.workspaceModels
        .where((m) => m.id != modelId)
        .toList(growable: false);
    state = state.copyWith(workspaceModels: next);
    await _repo.writeStudioPref(
      workspaceId,
      'workspace_models',
      jsonEncode(next.map((m) => m.toJson()).toList()),
    );
  }

  static StudioSection _parseStudioSection(String raw) => switch (raw.trim().toLowerCase()) {
    'models' => StudioSection.models,
    'workspace' => StudioSection.workspace,
    'settings' => StudioSection.settings,
    _ => StudioSection.agentStudio,
  };

  void setSection(StudioSection section) {
    state = state.copyWith(activeSection: section);
    final wire = switch (section) {
      StudioSection.agentStudio => 'agent_studio',
      StudioSection.models => 'models',
      StudioSection.workspace => 'workspace',
      StudioSection.settings => 'settings',
    };
    unawaited(_repo.writeStudioPref(workspaceId, 'active_section', wire));
  }

  Future<void> setViewMode(HierarchyViewMode mode) async {
    state = state.copyWith(viewMode: mode, connectingFromId: () => null);
    await _repo.writeStudioPref(workspaceId, 'view_mode', mode.wireName);
    _scheduleRemotePush();
  }

  void toggleTreeOrientation() => state = state.copyWith(
    treeOrientation: state.treeOrientation == TreeOrientation.vertical
        ? TreeOrientation.horizontal
        : TreeOrientation.vertical,
  );

  void selectAgent(String? agentId, {bool openPanel = false}) {
    if (agentId == null) {
      // Clicking empty canvas clears node selection without destroying the open panel.
      state = state.copyWith(
        selectedAgentId: () => null,
        selectedAgentIds: const {},
      );
      return;
    }
    final shouldUpdatePanel = openPanel || state.agentPanel.isOpen;
    final nextTabs = state.agentPanel.openAgentIds.contains(agentId)
        ? state.agentPanel.openAgentIds
        : [...state.agentPanel.openAgentIds, agentId];
    state = state.copyWith(
      selectedAgentId: () => agentId,
      selectedAgentIds: {agentId},
      agentPanel: shouldUpdatePanel
          ? state.agentPanel.copyWith(
              isOpen: true,
              agentId: () => agentId,
              openAgentIds: nextTabs,
              collapsed: false,
            )
          : state.agentPanel,
    );
  }

  /// Ctrl+Click / Cmd+Click multi-selection toggle across Radial, Tree, and Graph.
  void toggleSelectAgent(String agentId) {
    final next = <String>{
      ...state.selectedAgentIds,
      if (state.selectedAgentId != null) state.selectedAgentId!,
    };
    if (next.contains(agentId)) {
      next.remove(agentId);
    } else {
      next.add(agentId);
    }
    state = state.copyWith(
      selectedAgentIds: next,
      selectedAgentId: () => next.isEmpty ? null : next.last,
    );
  }

  void clearSelection() {
    state = state.copyWith(
      selectedAgentId: () => null,
      selectedAgentIds: const {},
    );
  }

  void setInspectorOpen(bool open) {
    final targetId = state.selectedAgentId ?? state.agentPanel.agentId;
    if (open && targetId != null) {
      openAgentPanel(targetId, tab: AgentPanelTab.configure);
    } else {
      closeAgentPanel();
    }
  }

  void openAgentPanel(String agentId, {AgentPanelTab? tab}) {
    final nextTabs = state.agentPanel.openAgentIds.contains(agentId)
        ? state.agentPanel.openAgentIds
        : [...state.agentPanel.openAgentIds, agentId];
    final nextPanel = state.agentPanel.copyWith(
      isOpen: true,
      agentId: () => agentId,
      openAgentIds: nextTabs,
      activeTab: tab ?? state.agentPanel.activeTab,
      collapsed: false,
    );
    state = state.copyWith(
      selectedAgentId: () => agentId,
      agentPanel: nextPanel,
    );
    if (tab != null) _persistAgentPanel(nextPanel);
  }

  void focusAgentTab(String agentId) {
    if (!state.agentPanel.openAgentIds.contains(agentId)) return;
    state = state.copyWith(
      selectedAgentId: () => agentId,
      agentPanel: state.agentPanel.copyWith(
        agentId: () => agentId,
        collapsed: false,
      ),
    );
  }

  void closeAgentTab(String agentId) {
    final nextTabs = state.agentPanel.openAgentIds
        .where((id) => id != agentId)
        .toList(growable: false);
    if (nextTabs.isEmpty) {
      state = state.copyWith(
        agentPanel: state.agentPanel.copyWith(
          isOpen: false,
          agentId: () => null,
          openAgentIds: const [],
          maximized: false,
        ),
      );
      return;
    }
    final nextActive = state.agentPanel.agentId == agentId
        ? nextTabs.last
        : state.agentPanel.agentId;
    state = state.copyWith(
      agentPanel: state.agentPanel.copyWith(
        agentId: () => nextActive,
        openAgentIds: nextTabs,
      ),
    );
  }

  void saveCanvasCamera(double zoom, Offset pan) {
    state = state.copyWith(canvasZoom: zoom, canvasPan: pan);
  }

  void setAgentPanelTab(AgentPanelTab tab) {
    final nextPanel = state.agentPanel.copyWith(activeTab: tab);
    state = state.copyWith(agentPanel: nextPanel);
    _persistAgentPanel(nextPanel);
  }

  void closeAgentPanel() {
    state = state.copyWith(
      agentPanel: state.agentPanel.copyWith(isOpen: false, maximized: false),
    );
  }

  void toggleAgentPanelCollapsed() {
    final nextCollapsed = !state.agentPanel.collapsed;
    state = state.copyWith(
      agentPanel: state.agentPanel.copyWith(
        collapsed: nextCollapsed,
        maximized: nextCollapsed ? false : state.agentPanel.maximized,
      ),
    );
  }

  void toggleAgentPanelMaximized() {
    final nextMax = !state.agentPanel.maximized;
    state = state.copyWith(
      agentPanel: state.agentPanel.copyWith(
        maximized: nextMax,
        collapsed: nextMax ? false : state.agentPanel.collapsed,
      ),
    );
  }

  void updateAgentPanelGeometry({
    Offset? floatingOffset,
    Size? floatingSize,
    AgentPanelDock? dock,
    double? dockWidth,
    double? dockHeight,
    bool persist = true,
  }) {
    final nextPanel = state.agentPanel.copyWith(
      floatingOffset: floatingOffset,
      floatingSize: floatingSize,
      dock: dock,
      dockWidth: dockWidth?.clamp(260.0, 2400.0),
      dockHeight: dockHeight?.clamp(180.0, 1600.0),
      maximized: dock != null ? false : state.agentPanel.maximized,
    );
    state = state.copyWith(agentPanel: nextPanel);
    if (persist) _persistAgentPanel(nextPanel);
  }

  Future<void> _persistAgentPanel(AgentPanelState panel) async {
    await _repo.writeStudioPref(
      workspaceId,
      'agent_panel_prefs',
      jsonEncode(panel.toPrefsJson()),
    );
    _scheduleRemotePush();
  }

  void toggleBranchCollapse(String agentId) {
    final next = {...state.collapsedIds};
    if (!next.remove(agentId)) next.add(agentId);
    state = state.copyWith(collapsedIds: next);
  }

  Future<void> setSidebarDock(
    SidebarDockSide side, {
    double? edgeOffset,
  }) async {
    final nextOffset =
        (edgeOffset ?? state.sidebarEdgeOffset).clamp(0.0, 1.0);
    state = state.copyWith(
      sidebarDock: side,
      sidebarEdgeOffset: nextOffset,
    );
    await _repo.writeStudioPref(workspaceId, 'sidebar_dock', side.wireName);
    await _repo.writeStudioPref(
      workspaceId,
      'sidebar_edge_offset',
      nextOffset.toStringAsFixed(4),
    );
    _scheduleRemotePush();
  }

  Future<void> toggleSidebarExpanded() async {
    final next = !state.sidebarExpanded;
    state = state.copyWith(sidebarExpanded: next);
    await _repo.writeStudioPref(workspaceId, 'sidebar_expanded', '$next');
    _scheduleRemotePush();
  }

  void startConnecting(String sourceAgentId) =>
      state = state.copyWith(connectingFromId: () => sourceAgentId);

  void cancelConnecting() =>
      state = state.copyWith(connectingFromId: () => null);

  /// Prevents circular parent-child relationships.
  bool wouldCreateCycle(String agentId, String? newParentId) {
    if (newParentId == null) return false;
    if (newParentId == agentId) return true;
    final byId = {for (final a in state.agents) a.id: a};
    String? cur = newParentId;
    final visited = <String>{agentId};
    while (cur != null) {
      if (!visited.add(cur)) return true;
      cur = byId[cur]?.parentId;
    }
    return false;
  }

  Future<AgentEntity> createAgent(CreateAgentInput input) async {
    final name = input.name.trim();
    if (name.isEmpty) {
      throw const HierarchyValidationException('Enter an agent name.');
    }
    final now = DateTime.now();
    final id = _uuid.v4();
    final agent = AgentEntity(
      id: id,
      workspaceId: workspaceId,
      parentId: input.parentId,
      name: name,
      description: input.description?.trim().isEmpty == true
          ? null
          : input.description?.trim(),
      iconKey: input.iconKey,
      type: input.parentId == null
          ? AgentType.rootOrchestrator
          : AgentType.specialized,
      status: AgentStatus.idle,
      createdAt: now,
      updatedAt: now,
      isSample: false,
    );
    await _repo.saveAgent(agent);
    await _repo.saveSoul(
      AgentSoul(agentId: id, purpose: agent.description ?? ''),
    );
    await _repo.saveBrain(
      AgentBrain(
        agentId: id,
        primaryModelId: input.primaryModelId,
        provider: input.modelProvider,
        modelName: input.modelName,
      ),
    );
    await _repo.savePermissions(
      AgentPermissions(
        agentId: id,
        readKnowledge: input.readKnowledge,
        executeTools: input.executeTools,
        canDelegate: input.canDelegate,
        canCommunicate: input.canCommunicate,
      ),
    );
    final agents = await _syncHierarchyTypes(
      await _repo.listByWorkspace(workspaceId),
    );
    if (ref.mounted) {
      state = state.copyWith(
        agents: agents,
        agentModelLabels: {
          ...state.agentModelLabels,
          if (input.modelName.trim().isNotEmpty) id: input.modelName.trim(),
        },
        selectedAgentId: () => id,
        inspectorOpen: true,
      );
    }
    _scheduleRemotePush();
    return agent;
  }

  Future<Map<String, String>> _loadModelLabels(List<AgentEntity> agents) async {
    final labels = <String, String>{};
    for (final a in agents) {
      try {
        final res = await _repo.loadResources(a.id);
        final m = res.brain.modelName.trim();
        if (m.isNotEmpty) labels[a.id] = m;
      } catch (_) {}
    }
    return labels;
  }

  Future<void> refreshAgentModelLabel(String agentId) async {
    try {
      final res = await _repo.loadResources(agentId);
      if (!ref.mounted) return;
      final next = Map<String, String>.from(state.agentModelLabels);
      final m = res.brain.modelName.trim();
      if (m.isEmpty) {
        next.remove(agentId);
      } else {
        next[agentId] = m;
      }
      state = state.copyWith(agentModelLabels: next);
    } catch (_) {}
  }

  Future<void> updateAgent(AgentEntity updated) async {
    if (updated.name.trim().isEmpty) {
      throw const HierarchyValidationException('Agent name cannot be empty.');
    }
    if (wouldCreateCycle(updated.id, updated.parentId)) {
      throw const HierarchyValidationException(
        'Invalid hierarchy: an agent cannot be placed under itself or its own descendant.',
      );
    }
    final saved = updated.copyWith(
      name: updated.name.trim(),
      updatedAt: DateTime.now(),
    );
    await _repo.saveAgent(saved);
    final agents = await _syncHierarchyTypes(
      await _repo.listByWorkspace(workspaceId),
    );
    if (ref.mounted) {
      state = state.copyWith(agents: agents);
    }
    _scheduleRemotePush();
  }

  Future<AgentEntity> duplicateAgent(String sourceId) async {
    final src = state.agents.where((a) => a.id == sourceId).firstOrNull;
    if (src == null) {
      throw const HierarchyValidationException('Agent not found.');
    }
    final res = await _repo.loadResources(src.id);
    return createAgent(
      CreateAgentInput(
        name: '${src.name} (Copy)',
        description: src.description,
        iconKey: src.iconKey,
        type: src.type == AgentType.rootOrchestrator
            ? AgentType.orchestrator
            : src.type,
        parentId: src.parentId,
        modelProvider: res.brain.provider,
        modelName: res.brain.modelName,
        readKnowledge: res.permissions.readKnowledge,
        executeTools: res.permissions.executeTools,
        canDelegate: res.permissions.canDelegate,
        canCommunicate: res.permissions.canCommunicate,
      ),
    );
  }

  Future<void> deleteAgent(String agentId) async {
    await _repo.deleteAgent(agentId);
    final agents = await _syncHierarchyTypes(
      await _repo.listByWorkspace(workspaceId),
    );
    final rels = await _repo.listRelationships(workspaceId);
    if (!ref.mounted) return;
    final remainingTabs = state.agentPanel.openAgentIds
        .where((id) => id != agentId)
        .toList(growable: false);
    final deletedWasPanel = state.agentPanel.agentId == agentId;
    final nextSelected = state.selectedAgentId == agentId
        ? agents.firstOrNull?.id
        : state.selectedAgentId;
    final nextLabels = Map<String, String>.from(state.agentModelLabels)
      ..remove(agentId);
    final nextThinking = {...state.thinkingAgentIds}..remove(agentId);
    final nextChats = state.openChatWindows
        .where((w) => w.agentId != agentId)
        .toList(growable: false);
    state = state.copyWith(
      agents: agents,
      agentModelLabels: nextLabels,
      thinkingAgentIds: nextThinking,
      openChatWindows: nextChats,
      relationships: rels,
      selectedAgentId: () => nextSelected,
      selectedAgentIds: nextSelected == null ? const {} : {nextSelected},
      agentPanel: deletedWasPanel
          ? state.agentPanel.copyWith(
              isOpen: remainingTabs.isNotEmpty && state.agentPanel.isOpen,
              agentId: () => remainingTabs.lastOrNull ?? agents.firstOrNull?.id,
              openAgentIds: remainingTabs,
            )
          : state.agentPanel.copyWith(openAgentIds: remainingTabs),
      connectingFromId: () =>
          state.connectingFromId == agentId ? null : state.connectingFromId,
    );
    _scheduleRemotePush();
  }

  Future<void> deleteAgents(Set<String> agentIds) async {
    if (agentIds.isEmpty) return;
    for (final id in agentIds) {
      await _repo.deleteAgent(id);
    }
    final agents = await _syncHierarchyTypes(
      await _repo.listByWorkspace(workspaceId),
    );
    final rels = await _repo.listRelationships(workspaceId);
    if (!ref.mounted) return;
    final remainingTabs = state.agentPanel.openAgentIds
        .where((id) => !agentIds.contains(id))
        .toList(growable: false);
    final panelDeleted =
        state.agentPanel.agentId != null &&
        agentIds.contains(state.agentPanel.agentId);
    final nextLabels = Map<String, String>.from(state.agentModelLabels)
      ..removeWhere((k, _) => agentIds.contains(k));
    final nextThinking = {...state.thinkingAgentIds}..removeAll(agentIds);
    final nextChats = state.openChatWindows
        .where((w) => !agentIds.contains(w.agentId))
        .toList(growable: false);
    state = state.copyWith(
      agents: agents,
      agentModelLabels: nextLabels,
      thinkingAgentIds: nextThinking,
      openChatWindows: nextChats,
      relationships: rels,
      selectedAgentId: () => null,
      selectedAgentIds: const {},
      agentPanel: panelDeleted
          ? state.agentPanel.copyWith(
              isOpen: remainingTabs.isNotEmpty && state.agentPanel.isOpen,
              agentId: () => remainingTabs.lastOrNull,
              openAgentIds: remainingTabs,
            )
          : state.agentPanel.copyWith(openAgentIds: remainingTabs),
      connectingFromId: () =>
          agentIds.contains(state.connectingFromId)
              ? null
              : state.connectingFromId,
    );
    _scheduleRemotePush();
  }

  Future<void> duplicateAgents(Set<String> agentIds) async {
    if (agentIds.isEmpty) return;
    final createdIds = <String>{};
    for (final id in agentIds) {
      final src = state.agents.where((a) => a.id == id).firstOrNull;
      if (src == null) continue;
      final copy = await duplicateAgent(id);
      createdIds.add(copy.id);
    }
    if (ref.mounted && createdIds.isNotEmpty) {
      state = state.copyWith(
        selectedAgentIds: createdIds,
        selectedAgentId: () => createdIds.last,
      );
    }
  }

  Future<void> setAgentsStatus(Set<String> agentIds, AgentStatus status) async {
    if (agentIds.isEmpty) return;
    final now = DateTime.now();
    for (final a in state.agents) {
      if (!agentIds.contains(a.id)) continue;
      await _repo.saveAgent(a.copyWith(status: status, updatedAt: now));
    }
    final agents = await _repo.listByWorkspace(workspaceId);
    if (ref.mounted) {
      state = state.copyWith(agents: agents);
    }
    _scheduleRemotePush();
  }

  Future<void> reparentAgents(
    Set<String> agentIds,
    String? newParentId,
  ) async {
    if (agentIds.isEmpty) return;
    final now = DateTime.now();
    for (final a in state.agents) {
      if (!agentIds.contains(a.id)) continue;
      if (a.id == newParentId || wouldCreateCycle(a.id, newParentId)) continue;
      await _repo.saveAgent(
        a.copyWith(parentId: () => newParentId, updatedAt: now),
      );
    }
    final agents = await _syncHierarchyTypes(
      await _repo.listByWorkspace(workspaceId),
    );
    if (ref.mounted) {
      state = state.copyWith(agents: agents);
    }
    _scheduleRemotePush();
  }

  Future<void> updateMultipleNodePositions(
    HierarchyViewMode mode,
    Map<String, (double, double)> updates,
  ) async {
    if (updates.isEmpty) return;
    final modeMap = <String, (double, double)>{
      ...?state.customPositions[mode],
      ...updates,
    };
    final nextCustom = <HierarchyViewMode, Map<String, (double, double)>>{
      ...state.customPositions,
      mode: modeMap,
    };
    state = state.copyWith(
      customPositions: nextCustom,
      agents: mode == HierarchyViewMode.graph
          ? [
              for (final a in state.agents)
                if (updates.containsKey(a.id))
                  a.copyWith(
                    posX: () => updates[a.id]!.$1,
                    posY: () => updates[a.id]!.$2,
                  )
                else
                  a,
            ]
          : state.agents,
    );
    final encoded = jsonEncode({
      for (final e in modeMap.entries) e.key: [e.value.$1, e.value.$2],
    });
    await _repo.writeStudioPref(
      workspaceId,
      'node_positions_${mode.wireName}',
      encoded,
    );
    if (mode == HierarchyViewMode.graph) {
      for (final e in updates.entries) {
        await _repo.updatePosition(e.key, e.value.$1, e.value.$2);
      }
    }
  }

  Future<void> updateNodePosition(
    HierarchyViewMode mode,
    String agentId,
    double x,
    double y,
  ) async {
    final modeMap = <String, (double, double)>{
      ...?state.customPositions[mode],
      agentId: (x, y),
    };
    final nextCustom = <HierarchyViewMode, Map<String, (double, double)>>{
      ...state.customPositions,
      mode: modeMap,
    };

    // Optimistically update in memory so it stays put immediately.
    state = state.copyWith(
      customPositions: nextCustom,
      agents: mode == HierarchyViewMode.graph
          ? [
              for (final a in state.agents)
                if (a.id == agentId)
                  a.copyWith(posX: () => x, posY: () => y)
                else
                  a,
            ]
          : state.agents,
    );

    final encoded = jsonEncode({
      for (final e in modeMap.entries) e.key: [e.value.$1, e.value.$2],
    });
    await _repo.writeStudioPref(
      workspaceId,
      'node_positions_${mode.wireName}',
      encoded,
    );
    if (mode == HierarchyViewMode.graph) {
      await _repo.updatePosition(agentId, x, y);
    }
    _scheduleRemotePush();
  }

  Future<void> resetPositionsForMode(HierarchyViewMode mode) async {
    final nextCustom = <HierarchyViewMode, Map<String, (double, double)>>{
      ...state.customPositions,
      mode: const {},
    };
    final nextAgents = mode == HierarchyViewMode.graph
        ? [
            for (final a in state.agents)
              a.copyWith(posX: () => null, posY: () => null),
          ]
        : state.agents;
    state = state.copyWith(customPositions: nextCustom, agents: nextAgents);
    await _repo.writeStudioPref(
      workspaceId,
      'node_positions_${mode.wireName}',
      '{}',
    );
    if (mode == HierarchyViewMode.graph) {
      for (final a in nextAgents) {
        await _repo.saveAgent(a);
      }
    }
    _scheduleRemotePush();
  }

  Future<void> createRelationship({
    required String sourceId,
    required String targetId,
    required RelationshipType type,
    String? label,
  }) async {
    if (sourceId == targetId) return;
    final rel = AgentRelationship(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      sourceAgentId: sourceId,
      targetAgentId: targetId,
      type: type,
      label: label?.trim().isEmpty == true ? type.label : label?.trim(),
      isSample: false,
    );
    await _repo.saveRelationship(rel);
    final rels = await _repo.listRelationships(workspaceId);
    if (ref.mounted) {
      state = state.copyWith(relationships: rels, connectingFromId: () => null);
    }
    _scheduleRemotePush();
  }

  Future<void> deleteRelationship(String relationshipId) async {
    await _repo.deleteRelationship(relationshipId);
    final rels = await _repo.listRelationships(workspaceId);
    if (ref.mounted) {
      state = state.copyWith(relationships: rels);
    }
    _scheduleRemotePush();
  }

  // ---- Floating / Dockable Multi-Agent Chat Windows ----

  void openChatWindow(String agentId) {
    final existing = state.openChatWindows
        .where((w) => w.agentId == agentId)
        .firstOrNull;
    if (existing != null) {
      focusChatWindow(agentId);
      return;
    }
    final cascade = (state.openChatWindows.length % 5) * 28.0;
    final win = ChatWindowState(
      agentId: agentId,
      offset: Offset(86.0 + cascade, 54.0 + cascade),
      size: const Size(440, 480),
      zOrder: _nextZ++,
    );
    state = state.copyWith(
      openChatWindows: [...state.openChatWindows, win],
    );
  }

  void closeChatWindow(String agentId) {
    state = state.copyWith(
      openChatWindows: state.openChatWindows
          .where((w) => w.agentId != agentId)
          .toList(growable: false),
    );
  }

  void focusChatWindow(String agentId) {
    final z = _nextZ++;
    state = state.copyWith(
      openChatWindows: [
        for (final w in state.openChatWindows)
          if (w.agentId == agentId) w.copyWith(zOrder: z) else w,
      ],
    );
  }

  void updateChatWindow(
    String agentId, {
    Offset? offset,
    Size? size,
    ChatWindowDock? dock,
  }) {
    state = state.copyWith(
      openChatWindows: [
        for (final w in state.openChatWindows)
          if (w.agentId == agentId)
            w.copyWith(offset: offset, size: size, dock: dock)
          else
            w,
      ],
    );
  }

  /// Delegates a prompt from [fromAgentId] to [toAgentId], persisting it into
  /// an `agent`-channel conversation (resuming [resumeConversationId] if given
  /// or starting a new thread) and animating the delegation pulse on canvas.
  Future<String> delegatePrompt({
    required String fromAgentId,
    required String toAgentId,
    required String prompt,
    String? resumeConversationId,
  }) async {
    final now = DateTime.now();
    final fromAgent = state.agents.where((a) => a.id == fromAgentId).firstOrNull;
    final toAgent = state.agents.where((a) => a.id == toAgentId).firstOrNull;

    // Enforce delegation & inbound invocation permissions at execution time.
    final fromRes = await _repo.loadResources(fromAgentId);
    final toRes = await _repo.loadResources(toAgentId);
    if (!fromRes.permissions.canDelegate ||
        !fromRes.permissions.canCommunicate) {
      await _repo.saveExecutionLog(
        AgentExecutionLog(
          id: _uuid.v4(),
          agentId: fromAgentId,
          workspaceId: workspaceId,
          executionType: ExecutionType.agentDelegation,
          status: ExecutionStatus.blocked,
          summary: 'Delegation to ${toAgent?.name ?? toAgentId} blocked',
          startedAt: now,
          completedAt: now,
          durationMs: 0,
          peerAgentId: toAgentId,
          errorDetail:
              'Delegation or peer communication is disabled in Permissions.',
          eventsJson: jsonEncode([
            'Blocked delegation from ${fromAgent?.name ?? fromAgentId} to ${toAgent?.name ?? toAgentId}',
          ]),
        ),
      );
      ref.invalidate(agentResourcesProvider(fromAgentId));
      throw const HierarchyValidationException(
        'Delegation blocked: enable "Delegate tasks" and "Communicate with peer agents" in Permissions.',
      );
    }
    if (!toRes.permissions.allowInboundInvocation) {
      await _repo.saveExecutionLog(
        AgentExecutionLog(
          id: _uuid.v4(),
          agentId: fromAgentId,
          workspaceId: workspaceId,
          executionType: ExecutionType.agentDelegation,
          status: ExecutionStatus.blocked,
          summary: 'Target ${toAgent?.name ?? toAgentId} rejected invocation',
          startedAt: now,
          completedAt: now,
          durationMs: 0,
          peerAgentId: toAgentId,
          errorDetail: 'Target agent has inbound invocation disabled.',
          eventsJson: jsonEncode([
            'Blocked: ${toAgent?.name ?? toAgentId} does not allow inbound invocation',
          ]),
        ),
      );
      ref.invalidate(agentResourcesProvider(fromAgentId));
      throw HierarchyValidationException(
        'Delegation blocked: ${toAgent?.name ?? 'Target agent'} does not allow inbound invocation.',
      );
    }

    final convId = resumeConversationId ?? _uuid.v4();
    if (resumeConversationId == null) {
      await _repo.saveConversation(
        AgentConversation(
          id: convId,
          agentId: toAgentId,
          title: 'Delegated from ${fromAgent?.name ?? 'Orchestrator'}',
          channel: ConversationChannel.agent,
          peerAgentId: fromAgentId,
          updatedAt: now,
        ),
      );
    }
    await _repo.addMessage(
      AgentMessage(
        id: _uuid.v4(),
        conversationId: convId,
        role: 'delegator',
        content: 'From ${fromAgent?.name ?? 'Orchestrator'}: $prompt',
        createdAt: now,
      ),
    );
    // Trigger a brief (~2.8s) delegation handoff pulse across Radial/Tree/Graph,
    // then clear the beam automatically so ONLY the target agent shows its live
    // Thinking halo & badge while executing (never animating delegation nonstop
    // while the subordinate agent is thinking!).
    final pulseId = _uuid.v4();
    final wasFromExecuting = _locallyExecutingAgentIds.remove(fromAgentId);
    _locallyExecutingAgentIds.add(toAgentId);
    Timer? handoffTimer;
    if (ref.mounted) {
      final nextThinking = {...state.thinkingAgentIds}
        ..remove(fromAgentId)
        ..add(toAgentId);
      state = state.copyWith(
        thinkingAgentIds: nextThinking,
        activeDelegations: [
          ...state.activeDelegations,
          ActiveDelegation(
            id: pulseId,
            sourceAgentId: fromAgentId,
            targetAgentId: toAgentId,
            label: prompt,
          ),
        ],
      );
      handoffTimer = Timer(const Duration(milliseconds: 2800), () {
        _pulseTimers.remove(handoffTimer);
        if (!ref.mounted) return;
        final remaining = state.activeDelegations
            .where((d) => d.id != pulseId)
            .toList(growable: false);
        if (remaining.length != state.activeDelegations.length) {
          state = state.copyWith(activeDelegations: remaining);
        }
      });
      _pulseTimers.add(handoffTimer);
    }
    if (toAgent != null) {
      await _repo.saveAgent(toAgent.copyWith(status: AgentStatus.active));
      _scheduleRemotePush();
    }

    String childReplyText = '';
    String? execErr;
    var childExecStatus = ExecutionStatus.completed;
    String? childModelRef;
    final execStart = DateTime.now();

    try {
      final modelRepo = ref.read(modelRepositoryProvider);
      final models = await modelRepo.listModels(workspaceId);
      final providers = await modelRepo.listProviders(workspaceId);
      final matchedModel = (toRes.brain.primaryModelId != null
              ? models
                  .where((m) => m.id == toRes.brain.primaryModelId)
                  .firstOrNull
              : null) ??
          models
              .where(
                (m) =>
                    m.modelIdentifier == toRes.brain.modelName ||
                    m.name == toRes.brain.modelName,
              )
              .firstOrNull ??
          models.firstOrNull;
      final provider = matchedModel?.providerConnectionId == null
          ? providers.firstOrNull
          : (providers
                  .where((p) => p.id == matchedModel!.providerConnectionId)
                  .firstOrNull ??
              providers.firstOrNull);

      if (toAgent != null && matchedModel != null && provider != null) {
        childModelRef = matchedModel.modelIdentifier;
        final convMessages = await _repo.listMessages(convId);
        final history = [
          for (final m in convMessages.where((m) => m.role != 'error'))
            m.role == 'assistant'
                ? AnticInteractionMessage.agent(m.content)
                : AnticInteractionMessage.human(m.content),
        ];
        final effort = toRes.brain.reasoningMode.trim();
        final reasoningCfg = AnticReasoningConfig(
          enabled: effort.isNotEmpty && effort.toLowerCase() != 'off',
          effort: effort.isEmpty ? 'Low' : effort,
        );
        final execLayer = AgentExecutionLayer(
          gateway: ref.read(modelProviderGatewayProvider),
          toolExecutor: BuiltinAgentToolExecutor(_repo),
          repo: _repo,
        );
        final ws = await ref
            .read(workspaceRepositoryProvider)
            .findById(workspaceId)
            .catchError((_) => null);
        final usageSvc = ref.read(aiUsageServiceProvider);
        final turn = await execLayer.runTurn(
          agent: toAgent,
          model: matchedModel,
          provider: provider,
          resources: toRes,
          initialMessages: history,
          reasoning: reasoningCfg,
          stream: true,
          workspaceName: ws?.name ?? '',
          workspaceAgents: state.agents,
          usageService: usageSvc,
          taskId: convId,
          taskTitle: 'Delegated: ${toAgent.name}',
          taskCategory: 'delegation',
          availableModels: models,
          availableProviders: providers,
        );
        final rawText = turn.finalResponse.text.trim();
        final rawReason = turn.finalResponse.reasoningText.trim();
        final storedReply = rawReason.isNotEmpty && !rawText.contains('<think>')
            ? '<think>$rawReason</think>\n$rawText'
            : rawText;
        childReplyText = rawText.isNotEmpty
            ? rawText
            : 'Delegated task completed by ${toAgent.name}.';
        final childMsgId = _uuid.v4();
        await _repo.addMessage(
          AgentMessage(
            id: childMsgId,
            conversationId: convId,
            role: 'assistant',
            content: storedReply.isNotEmpty ? storedReply : childReplyText,
            createdAt: DateTime.now(),
          ),
        );
        if (turn.recordedUsageIds.isNotEmpty) {
          await usageSvc.linkRecordsToMessage(
            recordIds: turn.recordedUsageIds,
            messageId: childMsgId,
            taskTitle: 'Delegated: ${toAgent.name}',
          );
          if (ref.mounted) ref.read(usageRefreshTickProvider.notifier).bump();
        }
      } else {
        childReplyText =
            'Delegated task recorded for ${toAgent?.name ?? toAgentId} (no connected model assigned yet).';
      }
    } catch (e) {
      childExecStatus = ExecutionStatus.failed;
      execErr = e.toString().replaceFirst('Exception: ', '');
      childReplyText = 'Subordinate agent ${toAgent?.name ?? toAgentId} error: $execErr';
    } finally {
      final elapsedMs = DateTime.now().difference(execStart).inMilliseconds;
      await _repo.saveExecutionLog(
        AgentExecutionLog(
          id: _uuid.v4(),
          agentId: fromAgentId,
          workspaceId: workspaceId,
          executionType: ExecutionType.agentDelegation,
          status: childExecStatus,
          summary: 'Delegated to ${toAgent?.name ?? toAgentId}: $prompt',
          startedAt: now,
          completedAt: DateTime.now(),
          durationMs: elapsedMs,
          peerAgentId: toAgentId,
          modelRef: childModelRef,
          errorDetail: execErr,
          eventsJson: jsonEncode([
            'Delegated task to ${toAgent?.name ?? toAgentId}',
            'Conversation thread: $convId',
          ]),
        ),
      );
      await _repo.saveExecutionLog(
        AgentExecutionLog(
          id: _uuid.v4(),
          agentId: toAgentId,
          workspaceId: workspaceId,
          executionType: ExecutionType.agentDelegation,
          status: childExecStatus,
          summary: 'Executed task from ${fromAgent?.name ?? fromAgentId}: $prompt',
          startedAt: now,
          completedAt: DateTime.now(),
          durationMs: elapsedMs,
          peerAgentId: fromAgentId,
          modelRef: childModelRef,
          errorDetail: execErr,
          eventsJson: jsonEncode([
            'Received & executed delegated prompt from ${fromAgent?.name ?? fromAgentId}',
            'Conversation thread: $convId',
          ]),
        ),
      );
      if (toAgent != null) {
        final freshTo = await _repo.findById(toAgentId);
        if (freshTo != null) {
          await _repo.saveAgent(
            freshTo.copyWith(
              status: childExecStatus == ExecutionStatus.failed
                  ? AgentStatus.error
                  : AgentStatus.idle,
            ),
          );
        }
      }
      handoffTimer?.cancel();
      if (handoffTimer != null) _pulseTimers.remove(handoffTimer);
      _locallyExecutingAgentIds.remove(toAgentId);
      if (wasFromExecuting) {
        _locallyExecutingAgentIds.add(fromAgentId);
      }
      if (ref.mounted) {
        // Clear any remaining handoff beam and subordinate thinking ring once
        // the child finishes, returning focus to the orchestrator if it was
        // mid-turn synthesizing the response.
        final remaining = state.activeDelegations
            .where((d) => d.id != pulseId)
            .toList(growable: false);
        final stillThinking = <String>{
          ..._locallyExecutingAgentIds,
          for (final d in remaining) d.targetAgentId,
          for (final a in state.agents)
            if (a.status == AgentStatus.active && a.id != toAgentId) a.id,
        };
        state = state.copyWith(
          activeDelegations: remaining,
          thinkingAgentIds: stillThinking,
        );
        ref.invalidate(agentResourcesProvider(fromAgentId));
        ref.invalidate(agentResourcesProvider(toAgentId));
        _scheduleRemotePush();
      }
    }

    return '[${toAgent?.name ?? toAgentId} response] $childReplyText';
  }

  final Map<String, Future<void>> _statusSaveQueues = {};

  /// Updates an agent's live execution status (`active` while processing,
  /// `idle` when finished, `error` if the last run failed), persists it so
  /// connected Web / Desktop clients see the live active/thinking indicator
  /// immediately over WebSocket, and keeps the canvas thinking indicator
  /// strictly synchronized with execution.
  void setAgentExecutionStatus(String agentId, AgentStatus status) {
    if (!ref.mounted) return;
    final isRunning = status == AgentStatus.active;
    final stillFromDelegations = <String>{
      for (final d in state.activeDelegations) d.targetAgentId,
    };
    final nextThinking = {...state.thinkingAgentIds};
    if (isRunning) {
      _locallyExecutingAgentIds.add(agentId);
      nextThinking.add(agentId);
    } else {
      _locallyExecutingAgentIds.remove(agentId);
      nextThinking.remove(agentId);
      nextThinking.addAll(stillFromDelegations);
      nextThinking.addAll(_locallyExecutingAgentIds);
    }
    AgentEntity? updatedAgent;
    final nextAgents = <AgentEntity>[
      for (final a in state.agents)
        if (a.id == agentId)
          (a.status != status
              ? (updatedAgent = a.copyWith(status: status))
              : a)
        else
          a,
    ];
    state = state.copyWith(
      thinkingAgentIds: nextThinking,
      agents: nextAgents,
    );
    if (updatedAgent != null) {
      final toSave = updatedAgent;
      final prev = _statusSaveQueues[agentId] ?? Future<void>.value();
      final next = prev.catchError((_) {}).then((_) async {
        try {
          await _repo.saveAgent(toSave);
          if (ref.mounted) _scheduleRemotePush();
        } catch (_) {}
      });
      _statusSaveQueues[agentId] = next;
      unawaited(
        next.whenComplete(() {
          if (identical(_statusSaveQueues[agentId], next)) {
            _statusSaveQueues.remove(agentId);
          }
        }).catchError((_) {}),
      );
    }
  }

  /// Pulse a single agent as "thinking" briefly when a user sends a prompt.
  void pulseAgentThinking(String agentId) {
    if (!ref.mounted) return;
    state = state.copyWith(
      thinkingAgentIds: {...state.thinkingAgentIds, agentId},
    );
    late final Timer timer;
    timer = Timer(const Duration(seconds: 3), () {
      _pulseTimers.remove(timer);
      if (!ref.mounted) return;
      final stillFromDelegations = <String>{
        for (final d in state.activeDelegations) d.targetAgentId,
        for (final a in state.agents)
          if (a.status == AgentStatus.active) a.id,
      };
      final next = {...state.thinkingAgentIds}..remove(agentId);
      next.addAll(stillFromDelegations);
      state = state.copyWith(thinkingAgentIds: next);
    });
    _pulseTimers.add(timer);
  }
}

final studioControllerProvider = NotifierProvider.autoDispose
    .family<StudioController, StudioState, String>(StudioController.new);

/// Lazy-loaded per-agent resources bundle.
final agentResourcesProvider = FutureProvider.autoDispose
    .family<AgentResourcesBundle, String>(
      (ref, agentId) => ref.watch(agentRepositoryProvider).loadResources(agentId),
    );

/// Lazy-loaded per-agent triggers list for sidebar badges & live sync.
final agentTriggersProvider = FutureProvider.autoDispose
    .family<List<AgentTrigger>, ({String workspaceId, String agentId})>(
      (ref, key) => ref
          .watch(agentTriggerStoreProvider)
          .listForAgent(key.workspaceId, key.agentId),
    );
