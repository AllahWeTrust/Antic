import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/agent/agent_types.dart';
import '../../domain/media/media_generation.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';
import '../../domain/model/model_types.dart';
import '../../domain/playground/playground_tools.dart';
import '../../domain/speech/speech_entities.dart';
import '../../domain/speech/speech_repository.dart';
import '../../domain/speech/speech_routing.dart';
import '../../domain/speech/speech_types.dart';
import '../../domain/usage/usage_entities.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/workspace.dart';
import '../../domain/workspace/workspace_repository.dart';
import '../app_prefs_provider.dart';
import 'workspace_sync_bus.dart';

enum RemoteSyncOutcome { notRemote, synced, unauthorized, unreachable }

class RemoteSyncResult {
  const RemoteSyncResult({
    required this.outcome,
    this.signature,
    this.origin = '',
    this.errorMessage,
  });

  final RemoteSyncOutcome outcome;
  final String? signature;
  final String origin;
  final String? errorMessage;

  bool get isOk => outcome == RemoteSyncOutcome.synced;
}

/// Full-fidelity Workspace Sync Serializer & HTTP Client.
///
/// Exports and imports 100% of a workspace's state so connecting from another
/// device or browser (Vercel / `antic-server` / Desktop) mirrors:
/// - Agents & hierarchy relationships
/// - Per-agent Soul, Brain, Permissions, Memory, Conversations + Messages,
///   Skills, Tools, MCP servers, Knowledge files, Execution logs
/// - Model Hub providers, acquired/registered models, and Model Playground
///   conversations + messages
/// - Studio workspace preferences
class WorkspaceSyncService {
  const WorkspaceSyncService({
    required this.agentRepo,
    required this.modelRepo,
    required this.prefsStore,
    this.speechRepo,
    this.workspaceRepo,
    this.usageRepo,
  });

  final AgentRepository agentRepo;
  final ModelRepository modelRepo;
  final AppPrefsStore prefsStore;
  final SpeechRepository? speechRepo;
  final WorkspaceRepository? workspaceRepo;
  final UsageRepository? usageRepo;

  /// Per-workspace async mutex ensuring `exportSnapshot` and `importSnapshot`
  /// never interleave on the same workspace (preventing partial-import exports).
  static final Map<String, Future<void>> _workspaceIoChains = {};

  static Future<T> _serializedWorkspaceIo<T>(
    String workspaceId,
    Future<T> Function() fn,
  ) {
    final prev = _workspaceIoChains[workspaceId] ?? Future<void>.value();
    final completer = Completer<T>();
    final next = prev.catchError((_) {}).then((_) async {
      try {
        completer.complete(await fn());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    _workspaceIoChains[workspaceId] = next.whenComplete(() {
      if (identical(_workspaceIoChains[workspaceId], next)) {
        _workspaceIoChains.remove(workspaceId);
      }
    });
    return completer.future;
  }

  /// Exports the complete workspace state as a JSON-serializable map.
  Future<Map<String, dynamic>> exportSnapshot(String workspaceId) =>
      _serializedWorkspaceIo(workspaceId, () => _exportSnapshotInternal(workspaceId));

  Future<Map<String, dynamic>> _exportSnapshotInternal(String workspaceId) async {
    final agents = await agentRepo.listByWorkspace(workspaceId);
    final rels = await agentRepo.listRelationships(workspaceId);

    final agentResources = <String, dynamic>{};
    for (final a in agents) {
      final bundle = await agentRepo.loadResources(a.id);
      final convList = <Map<String, dynamic>>[];
      for (final c in bundle.conversations) {
        final msgs = await agentRepo.listMessages(c.id);
        convList.add({
          'id': c.id,
          'agentId': c.agentId,
          'title': c.title,
          'updatedAt': c.updatedAt.toIso8601String(),
          'channel': c.channel.name,
          'peerAgentId': c.peerAgentId,
          'messages': [
            for (final m in msgs)
              {
                'id': m.id,
                'conversationId': m.conversationId,
                'role': m.role,
                'content': m.content,
                'createdAt': m.createdAt.toIso8601String(),
              },
          ],
        });
      }
      agentResources[a.id] = {
        'soul': {
          'agentId': bundle.soul.agentId,
          'purpose': bundle.soul.purpose,
          'personality': bundle.soul.personality,
          'systemInstructions': bundle.soul.systemInstructions,
          'behavioralPrinciples': bundle.soul.behavioralPrinciples,
          'constraints': bundle.soul.constraints,
          'identityNotes': bundle.soul.identityNotes,
        },
        'brain': {
          'agentId': bundle.brain.agentId,
          'provider': bundle.brain.provider,
          'modelName': bundle.brain.modelName,
          'fallbackModel': bundle.brain.fallbackModel,
          'primaryModelId': bundle.brain.primaryModelId,
          'fallbackModelId': bundle.brain.fallbackModelId,
          'reasoningMode': bundle.brain.reasoningMode,
          'autonomyLevel': bundle.brain.autonomyLevel,
          'planningBehavior': bundle.brain.planningBehavior,
          'taskDecomposition': bundle.brain.taskDecomposition,
          'contextManagement': bundle.brain.contextManagement,
          'decisionStrategy': bundle.brain.decisionStrategy,
          'responseStyle': bundle.brain.responseStyle,
          'errorHandling': bundle.brain.errorHandling,
          'delegationStrategy': bundle.brain.delegationStrategy,
          'temperature': bundle.brain.temperature,
          'topP': bundle.brain.topP,
          'maxTokens': bundle.brain.maxTokens,
          'toolCallingEnabled': bundle.brain.toolCallingEnabled,
          'memoryRetrievalMode': bundle.brain.memoryRetrievalMode,
          'memoryRetentionPolicy': bundle.brain.memoryRetentionPolicy,
          'scheduleMode': bundle.brain.scheduleMode,
          'scheduleExpression': bundle.brain.scheduleExpression,
          'isLocalModel': bundle.brain.isLocalModel,
          'apiCredentialRef': bundle.brain.apiCredentialRef,
        },
        'permissions': {
          'agentId': bundle.permissions.agentId,
          'readKnowledge': bundle.permissions.readKnowledge,
          'executeTools': bundle.permissions.executeTools,
          'canDelegate': bundle.permissions.canDelegate,
          'canCommunicate': bundle.permissions.canCommunicate,
          'allowExternalNetwork': bundle.permissions.allowExternalNetwork,
          'allowInboundInvocation': bundle.permissions.allowInboundInvocation,
          'restrictToHierarchy': bundle.permissions.restrictToHierarchy,
          'writeWorkspaceFiles': bundle.permissions.writeWorkspaceFiles,
          'accessSharedKnowledge': bundle.permissions.accessSharedKnowledge,
          'accessMemory': bundle.permissions.accessMemory,
          'allowToolWrite': bundle.permissions.allowToolWrite,
          'allowToolDelete': bundle.permissions.allowToolDelete,
          'allowManualExecution': bundle.permissions.allowManualExecution,
          'allowScheduledExecution': bundle.permissions.allowScheduledExecution,
          'allowEventExecution': bundle.permissions.allowEventExecution,
        },
        'memories': [
          for (final mem in bundle.memories)
            {
              'id': mem.id,
              'agentId': mem.agentId,
              'title': mem.title,
              'content': mem.content,
              'category': mem.category,
              'createdAt': mem.createdAt.toIso8601String(),
              'tier': mem.tier.wireName,
              'kind': mem.kind.wireName,
              'source': mem.source,
              'sourceConversationId': mem.sourceConversationId,
              'sourceMessageId': mem.sourceMessageId,
              'updatedAt': mem.updatedAt?.toIso8601String(),
            },
        ],
        'conversations': convList,
        'skills': [
          for (final s in bundle.skills)
            {
              'id': s.id,
              'agentId': s.agentId,
              'name': s.name,
              'description': s.description,
              'enabled': s.enabled,
              'instructions': s.instructions,
              'version': s.version,
              'source': s.source,
              'filesJson': s.filesJson,
            },
        ],
        'tools': [
          for (final t in bundle.tools)
            {
              'id': t.id,
              'agentId': t.agentId,
              'name': t.name,
              'description': t.description,
              'enabled': t.enabled,
              'permissionLevel': t.permissionLevel,
              'inputSchemaJson': t.inputSchemaJson,
              'source': t.source,
              'configJson': t.configJson,
              'lastResult': t.lastResult,
            },
        ],
        'mcpServers': [
          for (final m in bundle.mcpServers)
            {
              'id': m.id,
              'agentId': m.agentId,
              'name': m.name,
              'endpoint': m.endpoint,
              'status': m.status,
              'toolsSummary': m.toolsSummary,
              'description': m.description,
              'transport': m.transport,
              'argsJson': m.argsJson,
              'envJson': m.envJson,
              'authHeader': m.authHeader,
              'enabled': m.enabled,
              'discoveredToolsJson': m.discoveredToolsJson,
              'discoveredResourcesJson': m.discoveredResourcesJson,
              'discoveredPromptsJson': m.discoveredPromptsJson,
              'lastError': m.lastError,
              'lastCheckedAt': m.lastCheckedAt?.toIso8601String(),
            },
        ],
        'knowledgeFiles': [
          for (final k in bundle.knowledgeFiles)
            {
              'id': k.id,
              'agentId': k.agentId,
              'name': k.name,
              'sourceType': k.sourceType,
              'sizeLabel': k.sizeLabel,
              'indexed': k.indexed,
              'filePath': k.filePath,
              'contentExcerpt': k.contentExcerpt,
              'indexError': k.indexError,
            },
        ],
        'executionLogs': [
          for (final log in bundle.executionLogs)
            {
              'id': log.id,
              'agentId': log.agentId,
              'workspaceId': log.workspaceId,
              'executionType': log.executionType.name,
              'status': log.status.name,
              'summary': log.summary,
              'startedAt': log.startedAt.toIso8601String(),
              'completedAt': log.completedAt?.toIso8601String(),
              'durationMs': log.durationMs,
              'modelRef': log.modelRef,
              'toolRef': log.toolRef,
              'peerAgentId': log.peerAgentId,
              'errorDetail': log.errorDetail,
              'eventsJson': log.eventsJson,
            },
        ],
      };
    }

    final providers = await modelRepo.listProviders(workspaceId);
    final models = await modelRepo.listModels(workspaceId);
    final pgConvs = await modelRepo.listPlaygroundConversations(workspaceId);
    final pgList = <Map<String, dynamic>>[];
    for (final c in pgConvs) {
      final msgs = await modelRepo.listPlaygroundMessages(c.id);
      pgList.add({
        'id': c.id,
        'workspaceId': c.workspaceId,
        'modelId': c.modelId,
        'title': c.title,
        'systemPrompt': c.systemPrompt,
        'temperature': c.temperature,
        'topP': c.topP,
        'maxTokens': c.maxTokens,
        'reasoningEffort': c.reasoningEffort,
        'mode': c.mode.name,
        'updatedAt': c.updatedAt.toIso8601String(),
        'messages': [
          for (final m in msgs)
            {
              'id': m.id,
              'conversationId': m.conversationId,
              'role': m.role,
              'content': m.content,
              'modelRef': m.modelRef,
              'attachments': [for (final att in m.attachments) att.toJson()],
              'reasoningText': m.reasoningText,
              'toolEvents': [for (final te in m.toolEvents) te.toJson()],
              'createdAt': m.createdAt.toIso8601String(),
            },
        ],
      });
    }

    // Export EVERY studio_pref row for this workspace (captures agent_triggers_*,
    // agent_trigger_history_*, playground_tool_policy, sidebar_*, positions_*,
    // panel_prefs, view_mode, tree_orientation, workspace_models, etc.),
    // excluding desktop-local download queues.
    final studioPrefs = await agentRepo.listAllStudioPrefs(workspaceId);
    studioPrefs.remove('model_downloads_v1');

    final generatedMedia = await modelRepo.listGeneratedMedia(workspaceId);

    final wsMeta = workspaceRepo != null
        ? await workspaceRepo!.findById(workspaceId)
        : null;
    final wsSpeechConns = speechRepo != null
        ? await speechRepo!.listConnections(workspaceId)
        : const <SpeechProviderConnection>[];
    final speechConns = <SpeechProviderConnection>[...wsSpeechConns];
    if (speechRepo != null &&
        workspaceId != kGlobalSpeechScopeId &&
        (wsMeta == null || !wsMeta.isRemote)) {
      final globalConns = await speechRepo!.listConnections(
        kGlobalSpeechScopeId,
      );
      for (final g in globalConns) {
        if (!speechConns.any((e) => e.id == g.id)) {
          speechConns.add(g);
        }
      }
    }
    final speechSettings = speechRepo != null
        ? await speechRepo!.getSettings(workspaceId)
        : null;
    final usageRecords = usageRepo != null
        ? await usageRepo!.listUsageRecords(workspaceId: workspaceId, limit: 2000)
        : const <AiUsageRecord>[];
    final pricingRates = usageRepo != null
        ? await usageRepo!.listPricingRates()
        : const <ModelPricingRate>[];
    final budgetRules = usageRepo != null
        ? await usageRepo!.listBudgetRules(workspaceId: workspaceId)
        : const <UsageBudgetRule>[];

    return {
      'workspaceId': workspaceId,
      if (wsMeta != null)
        'workspaceMeta': {
          'name': wsMeta.name,
          'description': wsMeta.description,
        },
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'agents': [
        for (final a in agents)
          {
            'id': a.id,
            'workspaceId': a.workspaceId,
            'parentId': a.parentId,
            'name': a.name,
            'description': a.description,
            'iconKey': a.iconKey,
            'type': a.type.name,
            'status': a.status.name,
            'createdAt': a.createdAt.toIso8601String(),
            'updatedAt': a.updatedAt.toIso8601String(),
            'posX': a.posX,
            'posY': a.posY,
            'isSample': a.isSample,
          },
      ],
      'relationships': [
        for (final r in rels)
          {
            'id': r.id,
            'workspaceId': r.workspaceId,
            'sourceAgentId': r.sourceAgentId,
            'targetAgentId': r.targetAgentId,
            'type': r.type.name,
            'label': r.label,
            'isSample': r.isSample,
          },
      ],
      'agentResources': agentResources,
      'providers': [
        for (final p in providers)
          {
            'id': p.id,
            'workspaceId': p.workspaceId,
            'kind': p.kind.wireName,
            'name': p.name,
            'endpointUrl': p.endpointUrl,
            'apiKey': p.apiKey,
            'requestTemplate': p.requestTemplate?.wireName,
            'templateConfigJson': p.templateConfigJson,
            'isConnected': p.isConnected,
            'lastVerifiedAt': p.lastVerifiedAt?.toIso8601String(),
            'lastError': p.lastError,
          },
      ],
      'models': [
        for (final m in models)
          {
            ...m.toJson(),
            'workspaceId': m.workspaceId,
            'providerConnectionId': m.providerConnectionId,
            'inferenceStatus': m.inferenceStatus.wireName,
            'inferenceNotes': m.inferenceNotes,
            'capabilitiesJson': m.capabilitiesJson,
            'createdAt': m.createdAt.toIso8601String(),
          },
      ],
      'playgroundConversations': pgList,
      'generatedMedia': [
        for (final gm in generatedMedia)
          {
            'id': gm.id,
            'workspaceId': gm.workspaceId,
            'modelId': gm.modelId,
            'runtimeEndpoint': gm.runtimeEndpoint,
            'task': gm.task.wireName,
            'prompt': gm.prompt,
            'negativePrompt': gm.negativePrompt,
            'filePath': gm.filePath,
            'mimeType': gm.mimeType,
            'width': gm.width,
            'height': gm.height,
            'durationSeconds': gm.durationSeconds,
            'fps': gm.fps,
            'paramsJson': gm.paramsJson,
            'createdAt': gm.createdAt.toIso8601String(),
          },
      ],
      'studioPrefs': studioPrefs,
      'speechConnections': [
        for (final sc in speechConns)
          {
            'id': sc.id,
            'workspaceId': sc.workspaceId,
            if (sc.workspaceId == kGlobalSpeechScopeId) 'sharedGlobal': true,
            'kind': sc.kind.wireName,
            'name': sc.name,
            'endpointUrl': sc.endpointUrl,
            'apiKey': sc.apiKey,
            'extraConfigJson': sc.extraConfigJson,
            'enabled': sc.enabled,
            'isConnected': sc.isConnected,
            'lastVerifiedAt': sc.lastVerifiedAt?.toIso8601String(),
            'lastError': sc.lastError,
          },
      ],
      if (speechSettings != null)
        'speechSettings': {
          'workspaceId': speechSettings.workspaceId,
          'defaultTtsConnectionId': speechSettings.defaultTtsConnectionId,
          'defaultSttConnectionId': speechSettings.defaultSttConnectionId,
          'ttsVoiceId': speechSettings.ttsVoiceId,
          'ttsLanguage': speechSettings.ttsLanguage,
          'ttsSpeed': speechSettings.ttsSpeed,
          'ttsPitch': speechSettings.ttsPitch,
          'ttsVolume': speechSettings.ttsVolume,
          'sttLanguage': speechSettings.sttLanguage,
          'sttAutoDetect': speechSettings.sttAutoDetect,
          'sttMicrophoneId': speechSettings.sttMicrophoneId,
          'autoSpeakResponses': speechSettings.autoSpeakResponses,
          'continuousVoiceMode': speechSettings.continuousVoiceMode,
        },
      'usageRecords': [for (final r in usageRecords) r.toJson()],
      'pricingRates': [for (final p in pricingRates) p.toJson()],
      'budgetRules': [for (final b in budgetRules) b.toJson()],
    };
  }

  /// Imports a full workspace snapshot into local repositories (idempotent upsert
  /// with deletion reconciliation, suppressed from echoing back to [WorkspaceSyncBus]).
  Future<void> importSnapshot(
    String workspaceId,
    Map<String, dynamic> snapshot,
  ) => _serializedWorkspaceIo(
    workspaceId,
    () => WorkspaceSyncBus.instance.runSuppressed(
      workspaceId,
      () => _importSnapshotInternal(workspaceId, snapshot),
    ),
  );

  Future<void> _importSnapshotInternal(
    String workspaceId,
    Map<String, dynamic> snapshot,
  ) async {
    final now = DateTime.now().toUtc();

    // 0. Workspace metadata (name & description) so renames propagate even to
    // single-workspace remote clients.
    final rawMeta = snapshot['workspaceMeta'];
    if (workspaceRepo != null && rawMeta is Map) {
      final incomingName = rawMeta['name']?.toString().trim() ?? '';
      final incomingDesc = rawMeta['description']?.toString();
      if (incomingName.isNotEmpty) {
        final existingWs = await workspaceRepo!.findById(workspaceId);
        if (existingWs != null &&
            (existingWs.name != incomingName ||
                existingWs.description != incomingDesc)) {
          await WorkspaceSyncBus.instance.runHostSuppressed(
            () => workspaceRepo!.save(
              existingWs.copyWith(
                name: incomingName,
                description: incomingDesc,
              ),
            ),
          );
          WorkspaceSyncBus.instance.notifyRemoteHostWorkspacesApplied();
        }
      }
    }

    // 1. Agents (upsert + remove deleted agents when authoritative)
    final rawAgents = snapshot['agents'];
    if (rawAgents is List) {
      final incomingIds = <String>{};
      for (final raw in rawAgents.whereType<Map>()) {
        final id = raw['id']?.toString() ?? '';
        final name = raw['name']?.toString() ?? '';
        if (id.isEmpty || name.isEmpty) continue;
        incomingIds.add(id);
        await agentRepo.saveAgent(
          AgentEntity(
            id: id,
            workspaceId: workspaceId,
            parentId: raw['parentId']?.toString(),
            name: name,
            description: raw['description']?.toString(),
            iconKey: raw['iconKey']?.toString() ?? 'sparkles',
            type: AgentType.values.firstWhere(
              (e) => e.name == raw['type'],
              orElse: () => AgentType.specialized,
            ),
            status: AgentStatus.values.firstWhere(
              (e) => e.name == raw['status'],
              orElse: () => AgentStatus.idle,
            ),
            createdAt:
                DateTime.tryParse(raw['createdAt']?.toString() ?? '') ?? now,
            updatedAt:
                DateTime.tryParse(raw['updatedAt']?.toString() ?? '') ?? now,
            posX: (raw['posX'] as num?)?.toDouble(),
            posY: (raw['posY'] as num?)?.toDouble(),
            isSample: raw['isSample'] == true,
          ),
        );
      }
      final existingAgents = await agentRepo.listByWorkspace(workspaceId);
      for (final ea in existingAgents) {
        if (!incomingIds.contains(ea.id)) {
          await agentRepo.deleteAgent(ea.id);
        }
      }
    }

    // 2. Relationships (upsert + remove deleted relationships)
    final rawRels = snapshot['relationships'];
    if (rawRels is List) {
      final incomingRelIds = <String>{};
      for (final raw in rawRels.whereType<Map>()) {
        final id = raw['id']?.toString() ?? '';
        final src = raw['sourceAgentId']?.toString() ?? '';
        final tgt = raw['targetAgentId']?.toString() ?? '';
        if (id.isEmpty || src.isEmpty || tgt.isEmpty) continue;
        incomingRelIds.add(id);
        await agentRepo.saveRelationship(
          AgentRelationship(
            id: id,
            workspaceId: workspaceId,
            sourceAgentId: src,
            targetAgentId: tgt,
            type: RelationshipType.values.firstWhere(
              (e) => e.name == raw['type'],
              orElse: () => RelationshipType.delegation,
            ),
            label: raw['label']?.toString(),
            isSample: raw['isSample'] == true,
          ),
        );
      }
      final existingRels = await agentRepo.listRelationships(workspaceId);
      for (final er in existingRels) {
        if (!incomingRelIds.contains(er.id)) {
          await agentRepo.deleteRelationship(er.id);
        }
      }
    }

    // 3. Per-agent resources (Soul, Brain, Permissions, Memory, Chats, Skills, Tools, MCP, Knowledge)
    final rawResources = snapshot['agentResources'];
    if (rawResources is Map) {
      for (final entry in rawResources.entries) {
        final agentId = entry.key.toString();
        final res = entry.value;
        if (res is! Map) continue;

        final soul = res['soul'];
        if (soul is Map) {
          await agentRepo.saveSoul(
            AgentSoul(
              agentId: agentId,
              purpose: soul['purpose']?.toString() ?? '',
              personality: soul['personality']?.toString() ?? '',
              systemInstructions: soul['systemInstructions']?.toString() ?? '',
              behavioralPrinciples:
                  soul['behavioralPrinciples']?.toString() ?? '',
              constraints: soul['constraints']?.toString() ?? '',
              identityNotes: soul['identityNotes']?.toString() ?? '',
            ),
          );
        }

        final brain = res['brain'];
        if (brain is Map) {
          await agentRepo.saveBrain(
            AgentBrain(
              agentId: agentId,
              provider: brain['provider']?.toString() ?? 'OpenAI',
              modelName: brain['modelName']?.toString() ?? 'gpt-4.1',
              fallbackModel: brain['fallbackModel']?.toString() ?? '',
              primaryModelId: brain['primaryModelId']?.toString(),
              fallbackModelId: brain['fallbackModelId']?.toString(),
              reasoningMode: brain['reasoningMode']?.toString() ?? 'Medium',
              autonomyLevel: brain['autonomyLevel']?.toString() ?? 'Adaptive',
              planningBehavior:
                  brain['planningBehavior']?.toString() ?? 'Adaptive',
              taskDecomposition:
                  brain['taskDecomposition']?.toString() ?? 'Automatic',
              contextManagement:
                  brain['contextManagement']?.toString() ?? 'Adaptive',
              decisionStrategy:
                  brain['decisionStrategy']?.toString() ?? 'Adaptive',
              responseStyle: brain['responseStyle']?.toString() ?? 'Match Soul',
              errorHandling:
                  brain['errorHandling']?.toString() ?? 'Retry + Fallback',
              delegationStrategy:
                  brain['delegationStrategy']?.toString() ??
                  'Ask before delegating',
              temperature: (brain['temperature'] as num?)?.toDouble() ?? 0.4,
              topP: (brain['topP'] as num?)?.toDouble() ?? 1.0,
              maxTokens: (brain['maxTokens'] as num?)?.toInt() ?? 4096,
              toolCallingEnabled: brain['toolCallingEnabled'] != false,
              memoryRetrievalMode:
                  brain['memoryRetrievalMode']?.toString() ??
                  'Recent + Relevant',
              memoryRetentionPolicy:
                  brain['memoryRetentionPolicy']?.toString() ?? 'Unlimited',
              scheduleMode: brain['scheduleMode']?.toString() ?? 'Manual',
              scheduleExpression: brain['scheduleExpression']?.toString() ?? '',
              isLocalModel: brain['isLocalModel'] == true,
              apiCredentialRef: brain['apiCredentialRef']?.toString() ?? '',
            ),
          );
        }

        final perm = res['permissions'];
        if (perm is Map) {
          await agentRepo.savePermissions(
            AgentPermissions(
              agentId: agentId,
              readKnowledge: perm['readKnowledge'] != false,
              executeTools: perm['executeTools'] != false,
              canDelegate: perm['canDelegate'] == true,
              canCommunicate: perm['canCommunicate'] != false,
              allowExternalNetwork: perm['allowExternalNetwork'] == true,
              allowInboundInvocation: perm['allowInboundInvocation'] != false,
              restrictToHierarchy: perm['restrictToHierarchy'] == true,
              writeWorkspaceFiles: perm['writeWorkspaceFiles'] == true,
              accessSharedKnowledge: perm['accessSharedKnowledge'] != false,
              accessMemory: perm['accessMemory'] != false,
              allowToolWrite: perm['allowToolWrite'] == true,
              allowToolDelete: perm['allowToolDelete'] == true,
              allowManualExecution: perm['allowManualExecution'] != false,
              allowScheduledExecution: perm['allowScheduledExecution'] == true,
              allowEventExecution: perm['allowEventExecution'] == true,
            ),
          );
        }

        final existingBundle = await agentRepo.loadResources(agentId);

        final mems = res['memories'];
        if (mems is List) {
          final incomingIds = <String>{};
          for (final m in mems.whereType<Map>()) {
            final id = m['id']?.toString() ?? '';
            if (id.isEmpty) continue;
            incomingIds.add(id);
            await agentRepo.saveMemory(
              AgentMemoryItem(
                id: id,
                agentId: agentId,
                title: m['title']?.toString() ?? '',
                content: m['content']?.toString() ?? '',
                category: m['category']?.toString() ?? 'general',
                createdAt:
                    DateTime.tryParse(m['createdAt']?.toString() ?? '') ?? now,
                tier: MemoryTier.fromWire(m['tier']?.toString() ?? 'long_term'),
                kind: MemoryKind.fromWire(m['kind']?.toString() ?? 'semantic'),
                source: m['source']?.toString() ?? 'Explicit',
                sourceConversationId: m['sourceConversationId']?.toString(),
                sourceMessageId: m['sourceMessageId']?.toString(),
                updatedAt: DateTime.tryParse(m['updatedAt']?.toString() ?? ''),
              ),
            );
          }
          for (final ex in existingBundle.memories) {
            if (!incomingIds.contains(ex.id)) {
              await agentRepo.deleteMemory(ex.id);
            }
          }
        }

        final convs = res['conversations'];
        if (convs is List) {
          final incomingConvIds = <String>{};
          for (final c in convs.whereType<Map>()) {
            final cid = c['id']?.toString() ?? '';
            if (cid.isEmpty) continue;
            incomingConvIds.add(cid);
            await agentRepo.saveConversation(
              AgentConversation(
                id: cid,
                agentId: agentId,
                title: c['title']?.toString() ?? 'Conversation',
                updatedAt:
                    DateTime.tryParse(c['updatedAt']?.toString() ?? '') ?? now,
                channel: ConversationChannel.values.firstWhere(
                  (e) => e.name == c['channel'],
                  orElse: () => ConversationChannel.human,
                ),
                peerAgentId: c['peerAgentId']?.toString(),
              ),
            );
            final existingMsgs = await agentRepo.listMessages(cid);
            final existingIds = {for (final em in existingMsgs) em.id};
            final msgs = c['messages'];
            if (msgs is List) {
              for (final m in msgs.whereType<Map>()) {
                final mid = m['id']?.toString() ?? '';
                if (mid.isEmpty || existingIds.contains(mid)) continue;
                await agentRepo.addMessage(
                  AgentMessage(
                    id: mid,
                    conversationId: cid,
                    role: m['role']?.toString() ?? 'user',
                    content: m['content']?.toString() ?? '',
                    createdAt:
                        DateTime.tryParse(m['createdAt']?.toString() ?? '') ??
                        now,
                  ),
                );
              }
            }
          }
          for (final ex in existingBundle.conversations) {
            if (!incomingConvIds.contains(ex.id)) {
              await agentRepo.deleteConversation(ex.id);
            }
          }
        }

        final skills = res['skills'];

        if (skills is List) {
          final incomingIds = <String>{};
          for (final s in skills.whereType<Map>()) {
            final sid = s['id']?.toString() ?? '';
            if (sid.isEmpty) continue;
            incomingIds.add(sid);
            await agentRepo.saveSkill(
              AgentSkill(
                id: sid,
                agentId: agentId,
                name: s['name']?.toString() ?? '',
                description: s['description']?.toString() ?? '',
                enabled: s['enabled'] != false,
                instructions: s['instructions']?.toString() ?? '',
                version: s['version']?.toString() ?? '1.0.0',
                source: s['source']?.toString() ?? 'Local',
                filesJson: s['filesJson']?.toString() ?? '[]',
              ),
            );
          }
          for (final ex in existingBundle.skills) {
            if (!incomingIds.contains(ex.id)) {
              await agentRepo.deleteSkill(ex.id);
            }
          }
        }

        final tools = res['tools'];
        if (tools is List) {
          final incomingIds = <String>{};
          for (final t in tools.whereType<Map>()) {
            final tid = t['id']?.toString() ?? '';
            if (tid.isEmpty) continue;
            incomingIds.add(tid);
            await agentRepo.saveTool(
              AgentTool(
                id: tid,
                agentId: agentId,
                name: t['name']?.toString() ?? '',
                description: t['description']?.toString() ?? '',
                enabled: t['enabled'] != false,
                permissionLevel: t['permissionLevel']?.toString() ?? 'read',
                inputSchemaJson:
                    t['inputSchemaJson']?.toString() ??
                    '{"type":"object","properties":{}}',
                source: t['source']?.toString() ?? 'Builtin',
                configJson: t['configJson']?.toString() ?? '{}',
                lastResult: t['lastResult']?.toString(),
              ),
            );
          }
          for (final ex in existingBundle.tools) {
            if (!incomingIds.contains(ex.id)) {
              await agentRepo.deleteTool(ex.id);
            }
          }
        }

        final mcps = res['mcpServers'];
        if (mcps is List) {
          final incomingIds = <String>{};
          for (final m in mcps.whereType<Map>()) {
            final mid = m['id']?.toString() ?? '';
            if (mid.isEmpty) continue;
            incomingIds.add(mid);
            await agentRepo.saveMcpServer(
              AgentMcpServer(
                id: mid,
                agentId: agentId,
                name: m['name']?.toString() ?? '',
                endpoint: m['endpoint']?.toString() ?? '',
                status: m['status']?.toString() ?? 'disconnected',
                toolsSummary: m['toolsSummary']?.toString() ?? '',
                description: m['description']?.toString() ?? '',
                transport: m['transport']?.toString() ?? 'streamable_http',
                argsJson: m['argsJson']?.toString() ?? '[]',
                envJson: m['envJson']?.toString() ?? '{}',
                authHeader: m['authHeader']?.toString() ?? '',
                enabled: m['enabled'] != false,
                discoveredToolsJson:
                    m['discoveredToolsJson']?.toString() ?? '[]',
                discoveredResourcesJson:
                    m['discoveredResourcesJson']?.toString() ?? '[]',
                discoveredPromptsJson:
                    m['discoveredPromptsJson']?.toString() ?? '[]',
                lastError: m['lastError']?.toString(),
                lastCheckedAt: DateTime.tryParse(
                  m['lastCheckedAt']?.toString() ?? '',
                ),
              ),
            );
          }
          for (final ex in existingBundle.mcpServers) {
            if (!incomingIds.contains(ex.id)) {
              await agentRepo.deleteMcpServer(ex.id);
            }
          }
        }

        final kFiles = res['knowledgeFiles'];
        if (kFiles is List) {
          final incomingIds = <String>{};
          for (final k in kFiles.whereType<Map>()) {
            final kid = k['id']?.toString() ?? '';
            if (kid.isEmpty) continue;
            incomingIds.add(kid);
            await agentRepo.saveKnowledgeFile(
              AgentKnowledgeFile(
                id: kid,
                agentId: agentId,
                name: k['name']?.toString() ?? '',
                sourceType: k['sourceType']?.toString() ?? 'file',
                sizeLabel: k['sizeLabel']?.toString() ?? '',
                indexed: k['indexed'] == true,
                filePath: k['filePath']?.toString() ?? '',
                contentExcerpt: k['contentExcerpt']?.toString() ?? '',
                indexError: k['indexError']?.toString(),
              ),
            );
          }
          for (final ex in existingBundle.knowledgeFiles) {
            if (!incomingIds.contains(ex.id)) {
              await agentRepo.deleteKnowledgeFile(ex.id);
            }
          }
        }

        final execLogs = res['executionLogs'];
        if (execLogs is List) {
          for (final lg in execLogs.whereType<Map>()) {
            final lid = lg['id']?.toString() ?? '';
            if (lid.isEmpty) continue;
            await agentRepo.saveExecutionLog(
              AgentExecutionLog(
                id: lid,
                agentId: agentId,
                workspaceId: workspaceId,
                executionType: ExecutionType.values.firstWhere(
                  (e) => e.name == lg['executionType'],
                  orElse: () => ExecutionType.humanChat,
                ),
                status: ExecutionStatus.values.firstWhere(
                  (e) => e.name == lg['status'],
                  orElse: () => ExecutionStatus.completed,
                ),
                summary: lg['summary']?.toString() ?? '',
                startedAt:
                    DateTime.tryParse(lg['startedAt']?.toString() ?? '') ?? now,
                completedAt: DateTime.tryParse(
                  lg['completedAt']?.toString() ?? '',
                ),
                durationMs: (lg['durationMs'] as num?)?.toInt(),
                modelRef: lg['modelRef']?.toString(),
                toolRef: lg['toolRef']?.toString(),
                peerAgentId: lg['peerAgentId']?.toString(),
                errorDetail: lg['errorDetail']?.toString(),
                eventsJson: lg['eventsJson']?.toString() ?? '[]',
              ),
            );
          }
        }
      }
    }

    // 4. Providers (upsert + reconcile deletions)
    final rawProviders = snapshot['providers'];
    if (rawProviders is List) {
      final incomingIds = <String>{};
      for (final p in rawProviders.whereType<Map>()) {
        final id = p['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        incomingIds.add(id);
        await modelRepo.saveProvider(
          ProviderConnection(
            id: id,
            workspaceId: workspaceId,
            kind: ProviderKind.fromWire(p['kind']?.toString()),
            name: p['name']?.toString() ?? '',
            endpointUrl: p['endpointUrl']?.toString() ?? '',
            apiKey: p['apiKey']?.toString() ?? '',
            requestTemplate: p['requestTemplate'] != null
                ? ProviderRequestTemplateKind.fromWire(
                    p['requestTemplate'].toString(),
                  )
                : null,
            templateConfigJson: p['templateConfigJson']?.toString() ?? '',
            isConnected: p['isConnected'] == true,
            lastVerifiedAt: DateTime.tryParse(
              p['lastVerifiedAt']?.toString() ?? '',
            ),
            lastError: p['lastError']?.toString(),
          ),
        );
      }
      for (final existing in await modelRepo.listProviders(workspaceId)) {
        if (!incomingIds.contains(existing.id)) {
          await modelRepo.deleteProvider(existing.id);
        }
      }
    }

    // 5. Models (upsert + reconcile deletions)
    final rawModels = snapshot['models'];
    if (rawModels is List) {
      final incomingIds = <String>{};
      for (final m in rawModels.whereType<Map>()) {
        final id = m['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        incomingIds.add(id);
        await modelRepo.saveModel(
          WorkspaceModel(
            id: id,
            workspaceId: workspaceId,
            name: m['name']?.toString() ?? '',
            modelIdentifier: m['modelIdentifier']?.toString() ?? '',
            variant: m['variant']?.toString() ?? '',
            category: ModelCategory.fromWire(m['category']?.toString()),
            source: ModelAcquisitionSource.fromWire(m['source']?.toString()),
            format: ModelFormat.fromWire(m['format']?.toString()),
            quantization: m['quantization']?.toString() ?? '',
            providerConnectionId: m['providerConnectionId']?.toString(),
            sourceRepo: m['sourceRepo']?.toString() ?? '',
            revision: m['revision']?.toString() ?? '',
            architecture: m['architecture']?.toString() ?? '',
            parameterCount: m['parameterCount']?.toString() ?? '',
            license: m['license']?.toString() ?? '',
            localPath: m['localPath']?.toString() ?? '',
            manifestJson: m['manifestJson']?.toString() ?? '[]',
            validationStatus: m['validationStatus']?.toString() ?? 'registered',
            validationNotes: m['validationNotes']?.toString() ?? '',
            inferenceStatus: InferenceConfigStatus.fromWire(
              m['inferenceStatus']?.toString(),
            ),
            inferenceNotes: m['inferenceNotes']?.toString() ?? '',
            capabilitiesJson: m['capabilitiesJson']?.toString() ?? '[]',
            metadataVerified: m['metadataVerified'] == true,
            sizeBytes: (m['sizeBytes'] as num?)?.toInt(),
            checksumSha256: m['checksumSha256']?.toString() ?? '',
            createdAt:
                DateTime.tryParse(m['createdAt']?.toString() ?? '') ?? now,
          ),
        );
      }
      for (final existing in await modelRepo.listModels(workspaceId)) {
        if (!incomingIds.contains(existing.id)) {
          await modelRepo.deleteModel(existing.id);
        }
      }
    }

    // 6. Model Playground Conversations & Messages (upsert + reconcile deletions)
    final rawPg = snapshot['playgroundConversations'];
    if (rawPg is List) {
      final incomingIds = <String>{};
      for (final c in rawPg.whereType<Map>()) {
        final cid = c['id']?.toString() ?? '';
        if (cid.isEmpty) continue;
        incomingIds.add(cid);
        await modelRepo.savePlaygroundConversation(
          ModelPlaygroundConversation(
            id: cid,
            workspaceId: workspaceId,
            modelId: c['modelId']?.toString() ?? '',
            title: c['title']?.toString() ?? 'Chat',
            systemPrompt: c['systemPrompt']?.toString() ?? '',
            temperature: (c['temperature'] as num?)?.toDouble() ?? 0.7,
            topP: (c['topP'] as num?)?.toDouble() ?? 0.95,
            maxTokens: (c['maxTokens'] as num?)?.toInt() ?? 2048,
            reasoningEffort: c['reasoningEffort']?.toString() ?? '',
            mode: PlaygroundMode.values.firstWhere(
              (e) => e.name == c['mode'] || e.wireName == c['mode'],
              orElse: () => PlaygroundMode.agentic,
            ),
            updatedAt:
                DateTime.tryParse(c['updatedAt']?.toString() ?? '') ?? now,
          ),
        );
        final existingMsgs = await modelRepo.listPlaygroundMessages(cid);
        final existingIds = {for (final em in existingMsgs) em.id};
        final msgs = c['messages'];
        if (msgs is List) {
          for (final m in msgs.whereType<Map>()) {
            final mid = m['id']?.toString() ?? '';
            if (mid.isEmpty || existingIds.contains(mid)) continue;
            final atts = m['attachments'] is List
                ? [
                    for (final a in (m['attachments'] as List).whereType<Map>())
                      PlaygroundAttachment.fromJson(
                        Map<String, dynamic>.from(a),
                      ),
                  ]
                : const <PlaygroundAttachment>[];
            final teList = m['toolEvents'] is List
                ? [
                    for (final t in (m['toolEvents'] as List).whereType<Map>())
                      PlaygroundToolExecutionRecord.fromJson(
                        Map<String, dynamic>.from(t),
                      ),
                  ]
                : const <PlaygroundToolExecutionRecord>[];
            await modelRepo.addPlaygroundMessage(
              ModelPlaygroundMessage(
                id: mid,
                conversationId: cid,
                role: m['role']?.toString() ?? 'user',
                content: m['content']?.toString() ?? '',
                modelRef: m['modelRef']?.toString() ?? '',
                attachments: atts,
                reasoningText: m['reasoningText']?.toString() ?? '',
                toolEvents: teList,
                createdAt:
                    DateTime.tryParse(m['createdAt']?.toString() ?? '') ?? now,
              ),
            );
          }
        }
      }
      for (final existing
          in await modelRepo.listPlaygroundConversations(workspaceId)) {
        if (!incomingIds.contains(existing.id)) {
          await modelRepo.deletePlaygroundConversation(existing.id);
        }
      }
    }

    // 6b. Generated Media Items (upsert + reconcile deletions)
    final rawMedia = snapshot['generatedMedia'];
    if (rawMedia is List) {
      final incomingIds = <String>{};
      for (final gm in rawMedia.whereType<Map>()) {
        final id = gm['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        incomingIds.add(id);
        await modelRepo.saveGeneratedMedia(
          GeneratedMediaItem(
            id: id,
            workspaceId: workspaceId,
            modelId: gm['modelId']?.toString() ?? '',
            runtimeEndpoint: gm['runtimeEndpoint']?.toString() ?? '',
            task: MediaGenerationTask.fromWire(gm['task']?.toString()),
            prompt: gm['prompt']?.toString() ?? '',
            negativePrompt: gm['negativePrompt']?.toString() ?? '',
            filePath: gm['filePath']?.toString() ?? '',
            mimeType: gm['mimeType']?.toString() ?? 'image/png',
            width: (gm['width'] as num?)?.toInt() ?? 512,
            height: (gm['height'] as num?)?.toInt() ?? 512,
            durationSeconds: (gm['durationSeconds'] as num?)?.toInt() ?? 0,
            fps: (gm['fps'] as num?)?.toInt() ?? 0,
            paramsJson: gm['paramsJson']?.toString() ?? '{}',
            createdAt:
                DateTime.tryParse(gm['createdAt']?.toString() ?? '') ?? now,
          ),
        );
      }
      for (final ex in await modelRepo.listGeneratedMedia(workspaceId)) {
        if (!incomingIds.contains(ex.id)) {
          await modelRepo.deleteGeneratedMedia(ex.id);
        }
      }
    }

    // 7. Studio Prefs (all keys including triggers, trigger history, policies, layout)
    final rawPrefs = snapshot['studioPrefs'];
    if (rawPrefs is Map) {
      for (final e in rawPrefs.entries) {
        await agentRepo.writeStudioPref(
          workspaceId,
          e.key.toString(),
          e.value.toString(),
        );
      }
    }

    // 8. Speech Connections & Workspace Voice Settings
    if (speechRepo != null) {
      final targetWs = workspaceRepo != null
          ? await workspaceRepo!.findById(workspaceId)
          : null;
      final isLocalHostTarget = targetWs == null || !targetWs.isRemote;
      final hostGlobalIds =
          isLocalHostTarget && workspaceId != kGlobalSpeechScopeId
              ? (await speechRepo!.listConnections(kGlobalSpeechScopeId))
                  .map((c) => c.id)
                  .toSet()
              : const <String>{};
      final rawSpeechConns = snapshot['speechConnections'];
      if (rawSpeechConns is List) {
        final incomingIds = <String>{};
        for (final sc in rawSpeechConns.whereType<Map>()) {
          final id = sc['id']?.toString() ?? '';
          if (id.isEmpty) continue;
          // On a local Host workspace, never duplicate engines that already
          // live in the shared Global Speech Hub (`__global__`).
          if (isLocalHostTarget && hostGlobalIds.contains(id)) {
            continue;
          }
          incomingIds.add(id);
          await speechRepo!.saveConnection(
            SpeechProviderConnection(
              id: id,
              workspaceId: workspaceId,
              kind: SpeechProviderKind.fromWire(sc['kind']?.toString()),
              name: sc['name']?.toString() ?? '',
              endpointUrl: sc['endpointUrl']?.toString() ?? '',
              apiKey: sc['apiKey']?.toString() ?? '',
              extraConfigJson: sc['extraConfigJson']?.toString() ?? '{}',
              enabled: sc['enabled'] != false,
              isConnected: sc['isConnected'] == true,
              lastVerifiedAt: DateTime.tryParse(
                sc['lastVerifiedAt']?.toString() ?? '',
              ),
              lastError: sc['lastError']?.toString(),
            ),
          );
        }
        for (final existing in await speechRepo!.listConnections(workspaceId)) {
          if (!incomingIds.contains(existing.id)) {
            await speechRepo!.deleteConnection(existing.id);
          }
        }
      }
      final rawSpeechSettings = snapshot['speechSettings'];
      if (rawSpeechSettings is Map) {
        await speechRepo!.saveSettings(
          WorkspaceSpeechSettings(
            workspaceId: workspaceId,
            defaultTtsConnectionId:
                rawSpeechSettings['defaultTtsConnectionId']?.toString(),
            defaultSttConnectionId:
                rawSpeechSettings['defaultSttConnectionId']?.toString(),
            ttsVoiceId: rawSpeechSettings['ttsVoiceId']?.toString() ?? '',
            ttsLanguage:
                rawSpeechSettings['ttsLanguage']?.toString() ?? 'en-US',
            ttsSpeed:
                (rawSpeechSettings['ttsSpeed'] as num?)?.toDouble() ?? 1.0,
            ttsPitch:
                (rawSpeechSettings['ttsPitch'] as num?)?.toDouble() ?? 1.0,
            ttsVolume:
                (rawSpeechSettings['ttsVolume'] as num?)?.toDouble() ?? 1.0,
            sttLanguage: rawSpeechSettings['sttLanguage']?.toString() ?? 'en',
            sttAutoDetect: rawSpeechSettings['sttAutoDetect'] != false,
            sttMicrophoneId:
                rawSpeechSettings['sttMicrophoneId']?.toString() ?? '',
            autoSpeakResponses:
                rawSpeechSettings['autoSpeakResponses'] == true,
            continuousVoiceMode:
                rawSpeechSettings['continuousVoiceMode'] == true,
          ),
        );
      }
    }

    // 9. AI Usage Records, Pricing Rates & Budget Rules
    if (usageRepo != null) {
      final rawUsage = snapshot['usageRecords'];
      if (rawUsage is List) {
        for (final item in rawUsage.whereType<Map>()) {
          final r = AiUsageRecord.fromJson(Map<String, dynamic>.from(item));
          if (r.id.isNotEmpty) await usageRepo!.saveUsageRecord(r);
        }
      }
      final rawPricing = snapshot['pricingRates'];
      if (rawPricing is List) {
        for (final item in rawPricing.whereType<Map>()) {
          final p = ModelPricingRate.fromJson(Map<String, dynamic>.from(item));
          if (p.id.isNotEmpty) await usageRepo!.savePricingRate(p);
        }
      }
      final rawBudgets = snapshot['budgetRules'];
      if (rawBudgets is List) {
        final incomingIds = <String>{};
        for (final item in rawBudgets.whereType<Map>()) {
          final b = UsageBudgetRule.fromJson(Map<String, dynamic>.from(item));
          if (b.id.isEmpty) continue;
          incomingIds.add(b.id);
          await usageRepo!.saveBudgetRule(b);
        }
        for (final ex in await usageRepo!.listBudgetRules(workspaceId: workspaceId)) {
          if (ex.workspaceId == workspaceId && !incomingIds.contains(ex.id)) {
            await usageRepo!.deleteBudgetRule(ex.id);
          }
        }
      }
    }
    WorkspaceSyncBus.instance.notifyRemoteApplied(workspaceId);
  }

  Future<String> resolveToken(Workspace ws, String origin) async {
    final byWs = (await prefsStore.read('remote_token_ws_${ws.id}'))?.trim() ?? '';
    if (byWs.isNotEmpty) return byWs;
    final byOrigin = (await prefsStore.read('remote_token_$origin'))?.trim() ?? '';
    if (byOrigin.isNotEmpty) return byOrigin;
    final host = Uri.tryParse(origin)?.host.toLowerCase() ?? '';
    if (host == 'localhost' || host == '127.0.0.1' || host == '::1') {
      return (await prefsStore.read('local_host_access_token_v1'))?.trim() ?? '';
    }
    return '';
  }

  static String _snapshotSignature(Map<String, dynamic> map) {
    final sigMap = Map<String, dynamic>.from(map)
      ..remove('exportedAt')
      ..remove('service')
      ..remove('apiVersion');
    return jsonEncode(sigMap);
  }

  /// Pulls the full workspace snapshot from a connected remote `antic-server`
  /// and reports exact connectivity/authentication status (never fails silently).
  ///
  /// When [shouldAbortImport] returns `true` after the HTTP GET completes (e.g.
  /// because a local mutation occurred while the GET was in flight), importing
  /// the older remote snapshot is skipped so newer local edits are never wiped.
  Future<RemoteSyncResult> pullFromRemoteDetailed(
    Workspace ws, {
    String? previousSignature,
    bool Function()? shouldAbortImport,
  }) async {
    final origin = _remoteOriginOf(ws);
    if (origin == null) {
      return const RemoteSyncResult(outcome: RemoteSyncOutcome.notRemote);
    }
    try {
      final token = await resolveToken(ws, origin);
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 12),
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      final res = await dio.get<dynamic>(
        '$origin/api/v1/workspaces/${Uri.encodeComponent(ws.id)}/sync?_ts=${DateTime.now().millisecondsSinceEpoch}',
        options: Options(
          headers: {
            'Accept': 'application/json',
            if (token.isNotEmpty) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (res.statusCode == 401 || res.statusCode == 403) {
        return RemoteSyncResult(
          outcome: RemoteSyncOutcome.unauthorized,
          origin: origin,
          errorMessage:
              'Remote server ($origin) rejected credentials (HTTP ${res.statusCode}). Re-enter your Access Token.',
        );
      }
      if (res.statusCode != 200 || res.data is! Map) {
        return RemoteSyncResult(
          outcome: RemoteSyncOutcome.unreachable,
          origin: origin,
          errorMessage:
              'Remote server ($origin) returned HTTP ${res.statusCode ?? 'error'}.',
        );
      }
      if (shouldAbortImport != null && shouldAbortImport()) {
        return RemoteSyncResult(
          outcome: RemoteSyncOutcome.synced,
          signature: previousSignature,
          origin: origin,
        );
      }
      final map = Map<String, dynamic>.from(res.data as Map);
      final signature = _snapshotSignature(map);
      if (previousSignature == null || signature != previousSignature) {
        await importSnapshot(ws.id, map);
      }
      return RemoteSyncResult(
        outcome: RemoteSyncOutcome.synced,
        signature: signature,
        origin: origin,
      );
    } catch (e) {
      return RemoteSyncResult(
        outcome: RemoteSyncOutcome.unreachable,
        origin: origin,
        errorMessage:
            'Could not reach remote server ($origin). Ensure ANTIC Desktop Local Server / Cloudflare Tunnel is running or update the tunnel URL.',
      );
    }
  }

  /// Pulls the full workspace snapshot from a connected remote `antic-server`.
  /// Returns a stable content signature (excluding `exportedAt`) so callers can
  /// detect whether anything actually changed.
  Future<String?> pullFromRemoteWithSignature(
    Workspace ws, {
    String? previousSignature,
  }) async {
    final result = await pullFromRemoteDetailed(
      ws,
      previousSignature: previousSignature,
    );
    return result.isOk ? result.signature : null;
  }

  /// Pulls the full workspace snapshot from a connected remote `antic-server`.
  Future<bool> pullFromRemote(Workspace ws) async =>
      (await pullFromRemoteDetailed(ws)).isOk;

  /// Pushes the full workspace snapshot to a connected remote `antic-server`
  /// and returns its stable content signature (excluding `exportedAt`) on
  /// success, or `null` if not remote or failed.
  Future<String?> pushToRemoteWithSignature(Workspace ws) async {
    final origin = _remoteOriginOf(ws);
    if (origin == null) return null;
    try {
      final token = await resolveToken(ws, origin);
      final snapshot = await exportSnapshot(ws.id);
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 15),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final res = await dio.put<dynamic>(
        '$origin/api/v1/workspaces/${Uri.encodeComponent(ws.id)}/sync',
        data: snapshot,
        options: Options(
          headers: {
            'Accept': 'application/json',
            if (token.isNotEmpty) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (res.statusCode != 200) return null;
      return _snapshotSignature(snapshot);
    } catch (_) {
      return null;
    }
  }

  /// Pushes the full workspace snapshot to a connected remote `antic-server`.
  Future<bool> pushToRemote(Workspace ws) async =>
      (await pushToRemoteWithSignature(ws)) != null;

  String? _remoteOriginOf(Workspace ws) {
    if (ws.deployment != DeploymentType.custom &&
        ws.deployment != DeploymentType.cloud) {
      return null;
    }
    final loc = ws.location.trim();
    if (loc.isEmpty) return null;
    try {
      return parseServerAddress(loc).origin;
    } catch (_) {
      return null;
    }
  }
}
