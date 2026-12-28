import 'dart:async';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/media/media_generation.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';
import '../../domain/speech/speech_entities.dart';
import '../../domain/speech/speech_repository.dart';
import '../../domain/speech/speech_types.dart';
import '../../domain/usage/usage_entities.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';
import '../../domain/workspace/workspace_query.dart';
import '../../domain/workspace/workspace_repository.dart';

/// Live ephemeral streaming snapshot relayed over WebSocket between Desktop
/// and connected Web clients so both devices render the exact same live
/// thinking trace, response tokens, and elapsed timer simultaneously.
class LiveAgentStreamSnapshot {
  const LiveAgentStreamSnapshot({
    required this.workspaceId,
    required this.agentId,
    required this.conversationId,
    required this.reasoning,
    required this.text,
    required this.startedAtMs,
    this.done = false,
    this.tools,
  });

  final String workspaceId;
  final String agentId;
  final String conversationId;
  final String reasoning;
  final String text;
  final int startedAtMs;
  final bool done;
  final List<Map<String, dynamic>>? tools;

  Map<String, dynamic> toJson() => {
    'workspaceId': workspaceId,
    'agentId': agentId,
    'conversationId': conversationId,
    'reasoning': reasoning,
    'text': text,
    'startedAtMs': startedAtMs,
    'done': done,
    if (tools != null) 'tools': tools,
  };

  static LiveAgentStreamSnapshot? tryFromJson(Map<String, dynamic> map) {
    final wsId = map['workspaceId']?.toString().trim() ?? '';
    final agentId = map['agentId']?.toString().trim() ?? '';
    final convId = map['conversationId']?.toString().trim() ?? '';
    if (wsId.isEmpty || agentId.isEmpty || convId.isEmpty) return null;
    final rawTools = map['tools'];
    final parsedTools = rawTools is List
        ? [
            for (final item in rawTools.whereType<Map>())
              Map<String, dynamic>.from(item),
          ]
        : null;
    return LiveAgentStreamSnapshot(
      workspaceId: wsId,
      agentId: agentId,
      conversationId: convId,
      reasoning: map['reasoning']?.toString() ?? '',
      text: map['text']?.toString() ?? '',
      startedAtMs: (map['startedAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      done: map['done'] == true,
      tools: parsedTools,
    );
  }
}

/// App-wide bus that fires whenever ANY workspace-scoped entity (agent, Soul,
/// Brain, Memory, Chat, Message, Model, Provider, Playground Chat, Speech
/// setting, or Studio pref) is mutated in local persistence.
///
/// Suppressed automatically while [WorkspaceSyncService.importSnapshot] is
/// applying an incoming remote snapshot so imports never trigger echo loops.
class WorkspaceSyncBus {
  WorkspaceSyncBus._();

  static final WorkspaceSyncBus instance = WorkspaceSyncBus._();

  final StreamController<String> _controller =
      StreamController<String>.broadcast();
  final StreamController<String> _remoteAppliedController =
      StreamController<String>.broadcast();
  final StreamController<LiveAgentStreamSnapshot> _localStreamDeltaController =
      StreamController<LiveAgentStreamSnapshot>.broadcast();
  final StreamController<LiveAgentStreamSnapshot> _remoteStreamDeltaController =
      StreamController<LiveAgentStreamSnapshot>.broadcast();
  final StreamController<void> _hostPrefsController =
      StreamController<void>.broadcast();
  final StreamController<void> _remoteHostPrefsAppliedController =
      StreamController<void>.broadcast();
  final StreamController<void> _hostWorkspacesController =
      StreamController<void>.broadcast();
  final StreamController<void> _remoteHostWorkspacesAppliedController =
      StreamController<void>.broadcast();
  final StreamController<void> _remoteRuntimeChangedController =
      StreamController<void>.broadcast();
  final Map<String, int> _suppressed = {};
  int _hostSuppressed = 0;

  Stream<String> get stream => _controller.stream;

  /// Fires whenever a remote snapshot has been imported into [workspaceId]
  /// so live UI drawers (Triggers, Agent Resources, etc.) reload immediately.
  Stream<String> get remoteAppliedStream => _remoteAppliedController.stream;

  /// Outbound live streaming snapshots produced by this device.
  Stream<LiveAgentStreamSnapshot> get localStreamDeltaStream =>
      _localStreamDeltaController.stream;

  /// Inbound live streaming snapshots received from another device via WS.
  Stream<LiveAgentStreamSnapshot> get remoteStreamDeltaStream =>
      _remoteStreamDeltaController.stream;

  /// Fires on local Global App Settings changes (profile, theme, palettes).
  Stream<void> get hostPrefsStream => _hostPrefsController.stream;

  /// Fires when remote Global App Settings were applied from Host <-> Web Panel.
  Stream<void> get remoteHostPrefsAppliedStream =>
      _remoteHostPrefsAppliedController.stream;

  /// Fires on local Workspace registry changes (create / edit / delete).
  Stream<void> get hostWorkspacesStream => _hostWorkspacesController.stream;

  /// Fires when remote Workspace registry changes were applied.
  Stream<void> get remoteHostWorkspacesAppliedStream =>
      _remoteHostWorkspacesAppliedController.stream;

  /// Fires when the Host's Managed Inference Runtime state changed over WS.
  Stream<void> get remoteRuntimeChangedStream =>
      _remoteRuntimeChangedController.stream;

  bool isSuppressed(String workspaceId) => (_suppressed[workspaceId] ?? 0) > 0;
  bool get hasAnySuppression => _suppressed.isNotEmpty;
  bool get isHostSuppressed => _hostSuppressed > 0;

  void emit(String workspaceId) {
    if (workspaceId.isEmpty || isSuppressed(workspaceId)) return;
    if (!_controller.isClosed) _controller.add(workspaceId);
  }

  void notifyRemoteApplied(String workspaceId) {
    if (workspaceId.isEmpty) return;
    if (!_remoteAppliedController.isClosed) {
      _remoteAppliedController.add(workspaceId);
    }
  }

  void emitLocalStreamDelta(LiveAgentStreamSnapshot snapshot) {
    if (!_localStreamDeltaController.isClosed) {
      _localStreamDeltaController.add(snapshot);
    }
  }

  void notifyRemoteStreamDelta(LiveAgentStreamSnapshot snapshot) {
    if (!_remoteStreamDeltaController.isClosed) {
      _remoteStreamDeltaController.add(snapshot);
    }
  }

  void emitHostPrefsChanged() {
    if (isHostSuppressed) return;
    if (!_hostPrefsController.isClosed) _hostPrefsController.add(null);
  }

  void notifyRemoteHostPrefsApplied() {
    if (!_remoteHostPrefsAppliedController.isClosed) {
      _remoteHostPrefsAppliedController.add(null);
    }
  }

  void emitHostWorkspacesChanged() {
    if (isHostSuppressed) return;
    if (!_hostWorkspacesController.isClosed) _hostWorkspacesController.add(null);
  }

  void notifyRemoteHostWorkspacesApplied() {
    if (!_remoteHostWorkspacesAppliedController.isClosed) {
      _remoteHostWorkspacesAppliedController.add(null);
    }
  }

  void notifyRemoteRuntimeChanged() {
    if (!_remoteRuntimeChangedController.isClosed) {
      _remoteRuntimeChangedController.add(null);
    }
  }

  Future<T> runHostSuppressed<T>(Future<T> Function() fn) async {
    _hostSuppressed++;
    try {
      return await fn();
    } finally {
      _hostSuppressed = _hostSuppressed > 0 ? _hostSuppressed - 1 : 0;
    }
  }

  Future<T> runSuppressed<T>(String workspaceId, Future<T> Function() fn) async {
    _suppressed[workspaceId] = (_suppressed[workspaceId] ?? 0) + 1;
    try {
      return await fn();
    } finally {
      final next = (_suppressed[workspaceId] ?? 1) - 1;
      if (next <= 0) {
        _suppressed.remove(workspaceId);
      } else {
        _suppressed[workspaceId] = next;
      }
    }
  }
}

/// Decorator over [AgentRepository] that emits [WorkspaceSyncBus] events on
/// every write/delete across all agent tables.
class SyncingAgentRepository implements AgentRepository {
  SyncingAgentRepository(this._inner);

  final AgentRepository _inner;
  final Map<String, String> _agentToWorkspace = {};
  final Map<String, String> _convToWorkspace = {};

  void _emitForAgent(String agentId) {
    final wsId = _agentToWorkspace[agentId];
    if (wsId != null) {
      WorkspaceSyncBus.instance.emit(wsId);
    } else {
      if (WorkspaceSyncBus.instance.hasAnySuppression) return;
      unawaited(
        _inner.findById(agentId).then((a) {
          if (a != null) {
            _agentToWorkspace[a.id] = a.workspaceId;
            WorkspaceSyncBus.instance.emit(a.workspaceId);
          }
        }),
      );
    }
  }

  @override
  Future<List<AgentEntity>> listByWorkspace(String workspaceId) async {
    final list = await _inner.listByWorkspace(workspaceId);
    for (final a in list) {
      _agentToWorkspace[a.id] = a.workspaceId;
    }
    return list;
  }

  @override
  Future<AgentEntity?> findById(String agentId) async {
    final a = await _inner.findById(agentId);
    if (a != null) _agentToWorkspace[a.id] = a.workspaceId;
    return a;
  }

  @override
  Future<void> saveAgent(AgentEntity agent) async {
    _agentToWorkspace[agent.id] = agent.workspaceId;
    await _inner.saveAgent(agent);
    WorkspaceSyncBus.instance.emit(agent.workspaceId);
  }

  @override
  Future<void> updatePosition(String agentId, double? x, double? y) async {
    await _inner.updatePosition(agentId, x, y);
    _emitForAgent(agentId);
  }

  @override
  Future<void> deleteAgent(String agentId) async {
    final wsId = _agentToWorkspace[agentId] ?? (await _inner.findById(agentId))?.workspaceId;
    await _inner.deleteAgent(agentId);
    if (wsId != null) WorkspaceSyncBus.instance.emit(wsId);
  }

  @override
  Future<List<AgentRelationship>> listRelationships(String workspaceId) =>
      _inner.listRelationships(workspaceId);

  @override
  Future<void> saveRelationship(AgentRelationship relationship) async {
    await _inner.saveRelationship(relationship);
    WorkspaceSyncBus.instance.emit(relationship.workspaceId);
  }

  @override
  Future<void> deleteRelationship(String relationshipId) async {
    await _inner.deleteRelationship(relationshipId);
    for (final wsId in _agentToWorkspace.values.toSet()) {
      WorkspaceSyncBus.instance.emit(wsId);
    }
  }

  @override
  Future<AgentResourcesBundle> loadResources(String agentId) async {
    final bundle = await _inner.loadResources(agentId);
    final wsId = _agentToWorkspace[agentId];
    if (wsId != null) {
      for (final c in bundle.conversations) {
        _convToWorkspace[c.id] = wsId;
      }
    }
    return bundle;
  }

  @override
  Future<void> saveSoul(AgentSoul soul) async {
    await _inner.saveSoul(soul);
    _emitForAgent(soul.agentId);
  }

  @override
  Future<void> saveBrain(AgentBrain brain) async {
    await _inner.saveBrain(brain);
    _emitForAgent(brain.agentId);
  }

  @override
  Future<void> savePermissions(AgentPermissions permissions) async {
    await _inner.savePermissions(permissions);
    _emitForAgent(permissions.agentId);
  }

  @override
  Future<void> saveMemory(AgentMemoryItem item) async {
    await _inner.saveMemory(item);
    _emitForAgent(item.agentId);
  }

  @override
  Future<void> deleteMemory(String memoryId) async {
    await _inner.deleteMemory(memoryId);
    for (final wsId in _agentToWorkspace.values.toSet()) {
      WorkspaceSyncBus.instance.emit(wsId);
    }
  }

  @override
  Future<void> saveConversation(AgentConversation conversation) async {
    await _inner.saveConversation(conversation);
    final wsId = _agentToWorkspace[conversation.agentId];
    if (wsId != null) _convToWorkspace[conversation.id] = wsId;
    _emitForAgent(conversation.agentId);
  }

  @override
  Future<void> deleteConversation(String conversationId) async {
    final wsId = _convToWorkspace[conversationId];
    await _inner.deleteConversation(conversationId);
    if (wsId != null) {
      WorkspaceSyncBus.instance.emit(wsId);
    } else {
      for (final w in _agentToWorkspace.values.toSet()) {
        WorkspaceSyncBus.instance.emit(w);
      }
    }
  }

  @override
  Future<List<AgentMessage>> listMessages(String conversationId) =>
      _inner.listMessages(conversationId);

  @override
  Future<void> addMessage(AgentMessage message) async {
    await _inner.addMessage(message);
    final wsId = _convToWorkspace[message.conversationId];
    if (wsId != null) {
      WorkspaceSyncBus.instance.emit(wsId);
    } else {
      for (final w in _agentToWorkspace.values.toSet()) {
        WorkspaceSyncBus.instance.emit(w);
      }
    }
  }

  @override
  Future<void> saveSkill(AgentSkill skill) async {
    await _inner.saveSkill(skill);
    _emitForAgent(skill.agentId);
  }

  @override
  Future<void> deleteSkill(String skillId) async {
    await _inner.deleteSkill(skillId);
    for (final w in _agentToWorkspace.values.toSet()) {
      WorkspaceSyncBus.instance.emit(w);
    }
  }

  @override
  Future<void> saveTool(AgentTool tool) async {
    await _inner.saveTool(tool);
    _emitForAgent(tool.agentId);
  }

  @override
  Future<void> deleteTool(String toolId) async {
    await _inner.deleteTool(toolId);
    for (final w in _agentToWorkspace.values.toSet()) {
      WorkspaceSyncBus.instance.emit(w);
    }
  }

  @override
  Future<void> saveMcpServer(AgentMcpServer server) async {
    await _inner.saveMcpServer(server);
    _emitForAgent(server.agentId);
  }

  @override
  Future<void> deleteMcpServer(String serverId) async {
    await _inner.deleteMcpServer(serverId);
    for (final w in _agentToWorkspace.values.toSet()) {
      WorkspaceSyncBus.instance.emit(w);
    }
  }

  @override
  Future<void> saveKnowledgeFile(AgentKnowledgeFile file) async {
    await _inner.saveKnowledgeFile(file);
    _emitForAgent(file.agentId);
  }

  @override
  Future<void> deleteKnowledgeFile(String fileId) async {
    await _inner.deleteKnowledgeFile(fileId);
    for (final w in _agentToWorkspace.values.toSet()) {
      WorkspaceSyncBus.instance.emit(w);
    }
  }

  @override
  Future<void> saveExecutionLog(AgentExecutionLog log) async {
    await _inner.saveExecutionLog(log);
    WorkspaceSyncBus.instance.emit(log.workspaceId);
  }

  @override
  Future<List<AgentExecutionLog>> listExecutionLogs(String agentId) =>
      _inner.listExecutionLogs(agentId);

  @override
  Future<String?> readStudioPref(String workspaceId, String key) =>
      _inner.readStudioPref(workspaceId, key);

  @override
  Future<void> writeStudioPref(
    String workspaceId,
    String key,
    String value,
  ) async {
    await _inner.writeStudioPref(workspaceId, key, value);
    if (key != 'model_downloads_v1' && key != 'agent_panel_prefs') {
      WorkspaceSyncBus.instance.emit(workspaceId);
    }
  }

  @override
  Future<Map<String, String>> listAllStudioPrefs(String workspaceId) =>
      _inner.listAllStudioPrefs(workspaceId);
}

/// Decorator over [ModelRepository] that emits [WorkspaceSyncBus] events on
/// every model, provider, playground chat, message, or media mutation.
class SyncingModelRepository implements ModelRepository {
  SyncingModelRepository(this._inner);

  final ModelRepository _inner;
  final Map<String, String> _modelToWorkspace = {};
  final Map<String, String> _providerToWorkspace = {};
  final Map<String, String> _pgConvToWorkspace = {};
  final Map<String, String> _mediaToWorkspace = {};

  @override
  Future<List<ProviderConnection>> listProviders(String workspaceId) async {
    final list = await _inner.listProviders(workspaceId);
    for (final p in list) {
      _providerToWorkspace[p.id] = p.workspaceId;
    }
    return list;
  }

  @override
  Future<void> saveProvider(ProviderConnection provider) async {
    _providerToWorkspace[provider.id] = provider.workspaceId;
    await _inner.saveProvider(provider);
    WorkspaceSyncBus.instance.emit(provider.workspaceId);
  }

  @override
  Future<void> deleteProvider(String providerId) async {
    final wsId = _providerToWorkspace.remove(providerId);
    await _inner.deleteProvider(providerId);
    if (wsId != null) WorkspaceSyncBus.instance.emit(wsId);
  }

  @override
  Future<List<WorkspaceModel>> listModels(String workspaceId) async {
    final list = await _inner.listModels(workspaceId);
    for (final m in list) {
      _modelToWorkspace[m.id] = m.workspaceId;
    }
    return list;
  }

  @override
  Future<void> saveModel(WorkspaceModel model) async {
    _modelToWorkspace[model.id] = model.workspaceId;
    await _inner.saveModel(model);
    WorkspaceSyncBus.instance.emit(model.workspaceId);
  }

  @override
  Future<void> deleteModel(String modelId) async {
    final wsId = _modelToWorkspace.remove(modelId);
    await _inner.deleteModel(modelId);
    if (wsId != null) WorkspaceSyncBus.instance.emit(wsId);
  }

  @override
  Future<WorkspaceModel?> findReusableModelOnHost({
    required List<String> hostWorkspaceIds,
    String checksumSha256 = '',
    String sourceRepo = '',
    String variant = '',
    String modelIdentifier = '',
  }) => _inner.findReusableModelOnHost(
    hostWorkspaceIds: hostWorkspaceIds,
    checksumSha256: checksumSha256,
    sourceRepo: sourceRepo,
    variant: variant,
    modelIdentifier: modelIdentifier,
  );

  @override
  Future<int> countReferencesToLocalPath(
    String localPath, {
    String? excludeModelId,
  }) => _inner.countReferencesToLocalPath(
    localPath,
    excludeModelId: excludeModelId,
  );

  @override
  Future<List<ModelPlaygroundConversation>> listPlaygroundConversations(
    String workspaceId,
  ) async {
    final list = await _inner.listPlaygroundConversations(workspaceId);
    for (final c in list) {
      _pgConvToWorkspace[c.id] = c.workspaceId;
    }
    return list;
  }

  @override
  Future<void> savePlaygroundConversation(
    ModelPlaygroundConversation conv,
  ) async {
    _pgConvToWorkspace[conv.id] = conv.workspaceId;
    await _inner.savePlaygroundConversation(conv);
    WorkspaceSyncBus.instance.emit(conv.workspaceId);
  }

  @override
  Future<void> deletePlaygroundConversation(String conversationId) async {
    final wsId = _pgConvToWorkspace.remove(conversationId);
    await _inner.deletePlaygroundConversation(conversationId);
    if (wsId != null) WorkspaceSyncBus.instance.emit(wsId);
  }

  @override
  Future<List<ModelPlaygroundMessage>> listPlaygroundMessages(
    String conversationId,
  ) => _inner.listPlaygroundMessages(conversationId);

  @override
  Future<void> addPlaygroundMessage(ModelPlaygroundMessage message) async {
    await _inner.addPlaygroundMessage(message);
    final wsId = _pgConvToWorkspace[message.conversationId];
    if (wsId != null) WorkspaceSyncBus.instance.emit(wsId);
  }

  @override
  Future<List<GeneratedMediaItem>> listGeneratedMedia(String workspaceId) async {
    final list = await _inner.listGeneratedMedia(workspaceId);
    for (final item in list) {
      _mediaToWorkspace[item.id] = item.workspaceId;
    }
    return list;
  }

  @override
  Future<void> saveGeneratedMedia(GeneratedMediaItem item) async {
    _mediaToWorkspace[item.id] = item.workspaceId;
    await _inner.saveGeneratedMedia(item);
    WorkspaceSyncBus.instance.emit(item.workspaceId);
  }

  @override
  Future<void> deleteGeneratedMedia(String mediaId) async {
    final wsId = _mediaToWorkspace.remove(mediaId);
    await _inner.deleteGeneratedMedia(mediaId);
    if (wsId != null) WorkspaceSyncBus.instance.emit(wsId);
  }
}

/// Decorator over [SpeechRepository] that emits [WorkspaceSyncBus] events on
/// every speech connection or workspace voice setting change.
class SyncingSpeechRepository implements SpeechRepository {
  SyncingSpeechRepository(this._inner);

  final SpeechRepository _inner;
  final Map<String, String> _connToWorkspace = {};

  @override
  Future<List<SpeechProviderConnection>> listConnections(
    String workspaceId,
  ) async {
    final list = await _inner.listConnections(workspaceId);
    for (final c in list) {
      _connToWorkspace[c.id] = c.workspaceId;
    }
    return list;
  }

  @override
  Future<void> saveConnection(SpeechProviderConnection connection) async {
    _connToWorkspace[connection.id] = connection.workspaceId;
    await _inner.saveConnection(connection);
    WorkspaceSyncBus.instance.emit(connection.workspaceId);
  }

  @override
  Future<void> deleteConnection(String connectionId) async {
    final wsId = _connToWorkspace.remove(connectionId);
    await _inner.deleteConnection(connectionId);
    if (wsId != null) WorkspaceSyncBus.instance.emit(wsId);
  }

  @override
  Future<List<String>> listWorkspaceIdsUsingKind(
    SpeechProviderKind kind, {
    String? excludeWorkspaceId,
  }) => _inner.listWorkspaceIdsUsingKind(
    kind,
    excludeWorkspaceId: excludeWorkspaceId,
  );

  @override
  Future<WorkspaceSpeechSettings> getSettings(String workspaceId) =>
      _inner.getSettings(workspaceId);

  @override
  Future<void> saveSettings(WorkspaceSpeechSettings settings) async {
    await _inner.saveSettings(settings);
    WorkspaceSyncBus.instance.emit(settings.workspaceId);
  }
}

/// Decorator over [WorkspaceRepository] that notifies [WorkspaceSyncBus] when
/// workspaces are created, edited, or deleted.
class SyncingWorkspaceRepository implements WorkspaceRepository {
  SyncingWorkspaceRepository(this._inner);

  final WorkspaceRepository _inner;

  @override
  Future<WorkspacePage> fetchPage({
    WorkspaceQuery query = const WorkspaceQuery(),
    String? cursor,
    int limit = 20,
  }) => _inner.fetchPage(query: query, cursor: cursor, limit: limit);

  @override
  Future<Workspace?> findById(String id) => _inner.findById(id);

  @override
  Future<Workspace?> findByLocation(
    DeploymentType deployment,
    String location,
  ) => _inner.findByLocation(deployment, location);

  @override
  Future<void> save(Workspace workspace) async {
    await _inner.save(workspace);
    WorkspaceSyncBus.instance.emitHostWorkspacesChanged();
    WorkspaceSyncBus.instance.emit(workspace.id);
  }

  @override
  Future<void> markUsed(String id, DateTime at) => _inner.markUsed(id, at);

  @override
  Future<void> updateStatus(String id, ConnectionStatus status) =>
      _inner.updateStatus(id, status);

  @override
  Future<void> delete(String id) async {
    await _inner.delete(id);
    WorkspaceSyncBus.instance.emitHostWorkspacesChanged();
  }
}

/// Decorator over [UsageRepository] that notifies [WorkspaceSyncBus] on writes.
class SyncingUsageRepository implements UsageRepository {
  SyncingUsageRepository(this._inner);

  final UsageRepository _inner;

  @override
  Future<void> saveUsageRecord(AiUsageRecord record) async {
    await _inner.saveUsageRecord(record);
    WorkspaceSyncBus.instance.emit(record.workspaceId);
  }

  @override
  Future<void> linkRecordsToMessage({
    required List<String> recordIds,
    required String messageId,
    String? taskTitle,
  }) async {
    await _inner.linkRecordsToMessage(
      recordIds: recordIds,
      messageId: messageId,
      taskTitle: taskTitle,
    );
    if (recordIds.isNotEmpty) {
      WorkspaceSyncBus.instance.emit('*');
    }
  }

  @override
  Future<List<AiUsageRecord>> listUsageRecords({
    String? workspaceId,
    String? taskId,
    String? messageId,
    String? modelId,
    String? agentId,
    bool? isLocal,
    DateTime? from,
    DateTime? to,
    int? limit,
    int offset = 0,
  }) => _inner.listUsageRecords(
    workspaceId: workspaceId,
    taskId: taskId,
    messageId: messageId,
    modelId: modelId,
    agentId: agentId,
    isLocal: isLocal,
    from: from,
    to: to,
    limit: limit,
    offset: offset,
  );

  @override
  Future<void> deleteUsageRecordsForWorkspace(String workspaceId) async {
    await _inner.deleteUsageRecordsForWorkspace(workspaceId);
    WorkspaceSyncBus.instance.emit(workspaceId);
  }

  @override
  Future<List<ModelPricingRate>> listPricingRates() => _inner.listPricingRates();

  @override
  Future<void> savePricingRate(ModelPricingRate rate) async {
    await _inner.savePricingRate(rate);
    WorkspaceSyncBus.instance.emit('*');
  }

  @override
  Future<void> deletePricingRate(String id) async {
    await _inner.deletePricingRate(id);
    WorkspaceSyncBus.instance.emit('*');
  }

  @override
  Future<List<UsageBudgetRule>> listBudgetRules({String? workspaceId}) =>
      _inner.listBudgetRules(workspaceId: workspaceId);

  @override
  Future<void> saveBudgetRule(UsageBudgetRule rule) async {
    await _inner.saveBudgetRule(rule);
    WorkspaceSyncBus.instance.emit(rule.workspaceId);
  }

  @override
  Future<void> deleteBudgetRule(String id) async {
    String? targetWsId;
    try {
      final existing = await _inner.listBudgetRules();
      for (final r in existing) {
        if (r.id == id) {
          targetWsId = r.workspaceId;
          break;
        }
      }
    } catch (_) {}
    await _inner.deleteBudgetRule(id);
    WorkspaceSyncBus.instance.emit(targetWsId ?? '*');
  }
}
