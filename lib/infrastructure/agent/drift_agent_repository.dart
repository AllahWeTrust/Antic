import 'package:drift/drift.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/agent/agent_types.dart';
import '../persistence/app_database.dart';

/// Drift/SQLite implementation of [AgentRepository].
class DriftAgentRepository implements AgentRepository {
  DriftAgentRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<AgentEntity>> listByWorkspace(String workspaceId) async {
    final rows =
        await (_db.select(_db.agents)
              ..where((t) => t.workspaceId.equals(workspaceId))
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    return rows.map(_toAgent).toList(growable: false);
  }

  @override
  Future<AgentEntity?> findById(String agentId) async {
    final row = await (_db.select(
      _db.agents,
    )..where((t) => t.id.equals(agentId))).getSingleOrNull();
    return row == null ? null : _toAgent(row);
  }

  @override
  Future<void> saveAgent(AgentEntity a) => _db
      .into(_db.agents)
      .insertOnConflictUpdate(
        AgentsCompanion.insert(
          id: a.id,
          workspaceId: a.workspaceId,
          parentId: Value(a.parentId),
          name: a.name,
          description: Value(a.description),
          iconKey: a.iconKey,
          agentType: a.type.wireName,
          status: a.status.wireName,
          posX: Value(a.posX),
          posY: Value(a.posY),
          isSample: Value(a.isSample),
          createdAt: a.createdAt.millisecondsSinceEpoch,
          updatedAt: a.updatedAt.millisecondsSinceEpoch,
        ),
      );

  @override
  Future<void> updatePosition(String agentId, double? x, double? y) =>
      (_db.update(_db.agents)..where((t) => t.id.equals(agentId))).write(
        AgentsCompanion(
          posX: Value(x),
          posY: Value(y),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

  @override
  Future<void> deleteAgent(String agentId) async {
    await _db.transaction(() async {
      // Reparent direct children to the deleted node's parent so nothing is orphaned.
      final existing = await findById(agentId);
      if (existing != null) {
        await (_db.update(_db.agents)..where((t) => t.parentId.equals(agentId)))
            .write(AgentsCompanion(parentId: Value(existing.parentId)));
      }
      await (_db.delete(_db.agentRelationships)..where(
            (t) =>
                t.sourceAgentId.equals(agentId) |
                t.targetAgentId.equals(agentId),
          ))
          .go();
      await (_db.delete(
        _db.agentSouls,
      )..where((t) => t.agentId.equals(agentId))).go();
      await (_db.delete(
        _db.agentBrains,
      )..where((t) => t.agentId.equals(agentId))).go();
      await (_db.delete(
        _db.agentPermissionsTable,
      )..where((t) => t.agentId.equals(agentId))).go();
      await (_db.delete(
        _db.agentMemories,
      )..where((t) => t.agentId.equals(agentId))).go();
      final convs = await (_db.select(
        _db.agentConversations,
      )..where((t) => t.agentId.equals(agentId))).get();
      for (final c in convs) {
        await (_db.delete(
          _db.agentMessages,
        )..where((t) => t.conversationId.equals(c.id))).go();
      }
      await (_db.delete(
        _db.agentConversations,
      )..where((t) => t.agentId.equals(agentId))).go();
      await (_db.delete(
        _db.agentSkills,
      )..where((t) => t.agentId.equals(agentId))).go();
      await (_db.delete(
        _db.agentTools,
      )..where((t) => t.agentId.equals(agentId))).go();
      await (_db.delete(
        _db.agentMcpServers,
      )..where((t) => t.agentId.equals(agentId))).go();
      await (_db.delete(
        _db.agentKnowledgeFiles,
      )..where((t) => t.agentId.equals(agentId))).go();
      await (_db.delete(
        _db.agentExecutionLogs,
      )..where((t) => t.agentId.equals(agentId))).go();
      await (_db.delete(_db.agents)..where((t) => t.id.equals(agentId))).go();
    });
  }

  @override
  Future<List<AgentRelationship>> listRelationships(String workspaceId) async {
    final rows = await (_db.select(
      _db.agentRelationships,
    )..where((t) => t.workspaceId.equals(workspaceId))).get();
    return rows
        .map(
          (r) => AgentRelationship(
            id: r.id,
            workspaceId: r.workspaceId,
            sourceAgentId: r.sourceAgentId,
            targetAgentId: r.targetAgentId,
            type: RelationshipType.fromWire(r.relType),
            label: r.label,
            isSample: r.isSample,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> saveRelationship(AgentRelationship r) => _db
      .into(_db.agentRelationships)
      .insertOnConflictUpdate(
        AgentRelationshipsCompanion.insert(
          id: r.id,
          workspaceId: r.workspaceId,
          sourceAgentId: r.sourceAgentId,
          targetAgentId: r.targetAgentId,
          relType: r.type.wireName,
          label: Value(r.label),
          isSample: Value(r.isSample),
        ),
      );

  @override
  Future<void> deleteRelationship(String relationshipId) => (_db.delete(
    _db.agentRelationships,
  )..where((t) => t.id.equals(relationshipId))).go();

  @override
  Future<AgentResourcesBundle> loadResources(String agentId) async {
    final soulRow = await (_db.select(
      _db.agentSouls,
    )..where((t) => t.agentId.equals(agentId))).getSingleOrNull();
    final brainRow = await (_db.select(
      _db.agentBrains,
    )..where((t) => t.agentId.equals(agentId))).getSingleOrNull();
    final permRow = await (_db.select(
      _db.agentPermissionsTable,
    )..where((t) => t.agentId.equals(agentId))).getSingleOrNull();

    final memRows =
        await (_db.select(_db.agentMemories)
              ..where((t) => t.agentId.equals(agentId))
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
            .get();
    final convRows =
        await (_db.select(_db.agentConversations)
              ..where((t) => t.agentId.equals(agentId))
              ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
            .get();
    final skillRows = await (_db.select(
      _db.agentSkills,
    )..where((t) => t.agentId.equals(agentId))).get();
    final toolRows = await (_db.select(
      _db.agentTools,
    )..where((t) => t.agentId.equals(agentId))).get();
    final mcpRows = await (_db.select(
      _db.agentMcpServers,
    )..where((t) => t.agentId.equals(agentId))).get();
    final fileRows = await (_db.select(
      _db.agentKnowledgeFiles,
    )..where((t) => t.agentId.equals(agentId))).get();
    final execRows =
        await (_db.select(_db.agentExecutionLogs)
              ..where((t) => t.agentId.equals(agentId))
              ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
              ..limit(200))
            .get();

    final autonomyRaw = await readStudioPref(
      '__agent_brain__',
      'autonomy_$agentId',
    );
    final autonomyLevel =
        (autonomyRaw != null &&
            const {'Assistive', 'Adaptive', 'Autonomous'}.contains(autonomyRaw))
        ? autonomyRaw
        : 'Adaptive';

    return AgentResourcesBundle(
      soul: soulRow == null
          ? AgentSoul(agentId: agentId)
          : AgentSoul(
              agentId: agentId,
              purpose: soulRow.purpose,
              personality: soulRow.personality,
              systemInstructions: soulRow.systemInstructions,
              behavioralPrinciples: soulRow.behavioralPrinciples,
              constraints: soulRow.constraints,
              identityNotes: soulRow.identityNotes,
            ),
      brain: brainRow == null
          ? AgentBrain(agentId: agentId)
          : AgentBrain(
              agentId: agentId,
              provider: brainRow.provider,
              modelName: brainRow.modelName,
              fallbackModel: brainRow.fallbackModel,
              primaryModelId: brainRow.primaryModelId,
              fallbackModelId: brainRow.fallbackModelId,
              reasoningMode: brainRow.reasoningMode,
              autonomyLevel: autonomyLevel,
              planningBehavior: brainRow.planningBehavior,
              taskDecomposition: brainRow.taskDecomposition,
              contextManagement: brainRow.contextManagement,
              decisionStrategy: brainRow.decisionStrategy,
              responseStyle: brainRow.responseStyle,
              errorHandling: brainRow.errorHandling,
              delegationStrategy: brainRow.delegationStrategy,
              temperature: brainRow.temperature,
              topP: brainRow.topP,
              maxTokens: brainRow.maxTokens,
              toolCallingEnabled: brainRow.toolCallingEnabled,
              memoryRetrievalMode: brainRow.memoryRetrievalMode,
              memoryRetentionPolicy: brainRow.memoryRetentionPolicy,
              scheduleMode: brainRow.scheduleMode,
              scheduleExpression: brainRow.scheduleExpression,
              isLocalModel: brainRow.isLocalModel,
              apiCredentialRef: brainRow.apiCredentialRef,
            ),
      permissions: permRow == null
          ? AgentPermissions(agentId: agentId)
          : AgentPermissions(
              agentId: agentId,
              readKnowledge: permRow.readKnowledge,
              executeTools: permRow.executeTools,
              canDelegate: permRow.canDelegate,
              canCommunicate: permRow.canCommunicate,
              allowExternalNetwork: permRow.allowExternalNetwork,
              allowInboundInvocation: permRow.allowInboundInvocation,
              restrictToHierarchy: permRow.restrictToHierarchy,
              writeWorkspaceFiles: permRow.writeWorkspaceFiles,
              accessSharedKnowledge: permRow.accessSharedKnowledge,
              accessMemory: permRow.accessMemory,
              allowToolWrite: permRow.allowToolWrite,
              allowToolDelete: permRow.allowToolDelete,
              allowManualExecution: permRow.allowManualExecution,
              allowScheduledExecution: permRow.allowScheduledExecution,
              allowEventExecution: permRow.allowEventExecution,
            ),
      memories: memRows
          .map(
            (r) => AgentMemoryItem(
              id: r.id,
              agentId: r.agentId,
              title: r.title,
              content: r.content,
              category: r.category,
              tier: MemoryTier.fromWire(r.tier),
              source: r.source,
              createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
              updatedAt: r.updatedAt == null
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(r.updatedAt!),
            ),
          )
          .toList(growable: false),
      conversations: convRows
          .map(
            (r) => AgentConversation(
              id: r.id,
              agentId: r.agentId,
              title: r.title,
              channel: ConversationChannel.fromWire(r.channel),
              peerAgentId: r.peerAgentId,
              updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
            ),
          )
          .toList(growable: false),
      skills: skillRows
          .map(
            (r) => AgentSkill(
              id: r.id,
              agentId: r.agentId,
              name: r.name,
              description: r.description,
              enabled: r.enabled,
              instructions: r.instructions,
              version: r.version,
              source: r.source,
              filesJson: r.filesJson,
            ),
          )
          .toList(growable: false),
      tools: toolRows
          .map(
            (r) => AgentTool(
              id: r.id,
              agentId: r.agentId,
              name: r.name,
              description: r.description,
              enabled: r.enabled,
              permissionLevel: r.permissionLevel,
              inputSchemaJson: r.inputSchemaJson,
              source: r.source,
              configJson: r.configJson,
              lastResult: r.lastResult,
            ),
          )
          .toList(growable: false),
      mcpServers: mcpRows
          .map(
            (r) => AgentMcpServer(
              id: r.id,
              agentId: r.agentId,
              name: r.name,
              endpoint: r.endpoint,
              status: r.status,
              toolsSummary: r.toolsSummary,
              description: r.description,
              transport: r.transport,
              argsJson: r.argsJson,
              envJson: r.envJson,
              authHeader: r.authHeader,
              enabled: r.enabled,
              discoveredToolsJson: r.discoveredToolsJson,
              discoveredResourcesJson: r.discoveredResourcesJson,
              discoveredPromptsJson: r.discoveredPromptsJson,
              lastError: r.lastError,
              lastCheckedAt: r.lastCheckedAt == null
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(r.lastCheckedAt!),
            ),
          )
          .toList(growable: false),
      knowledgeFiles: fileRows
          .map(
            (r) => AgentKnowledgeFile(
              id: r.id,
              agentId: r.agentId,
              name: r.name,
              sourceType: r.sourceType,
              sizeLabel: r.sizeLabel,
              indexed: r.indexed,
              filePath: r.filePath,
              contentExcerpt: r.contentExcerpt,
              indexError: r.indexError,
            ),
          )
          .toList(growable: false),
      executionLogs: execRows.map(_toExecutionLog).toList(growable: false),
    );
  }

  @override
  Future<void> saveSoul(AgentSoul s) => _db
      .into(_db.agentSouls)
      .insertOnConflictUpdate(
        AgentSoulsCompanion.insert(
          agentId: s.agentId,
          purpose: Value(s.purpose),
          personality: Value(s.personality),
          systemInstructions: Value(s.systemInstructions),
          behavioralPrinciples: Value(s.behavioralPrinciples),
          constraints: Value(s.constraints),
          identityNotes: Value(s.identityNotes),
        ),
      );

  @override
  Future<void> saveBrain(AgentBrain b) async {
    await _db
        .into(_db.agentBrains)
        .insertOnConflictUpdate(
          AgentBrainsCompanion.insert(
            agentId: b.agentId,
            provider: Value(b.provider),
            modelName: Value(b.modelName),
            fallbackModel: Value(b.fallbackModel),
            primaryModelId: Value(b.primaryModelId),
            fallbackModelId: Value(b.fallbackModelId),
            reasoningMode: Value(b.reasoningMode),
            planningBehavior: Value(b.planningBehavior),
            taskDecomposition: Value(b.taskDecomposition),
            contextManagement: Value(b.contextManagement),
            decisionStrategy: Value(b.decisionStrategy),
            responseStyle: Value(b.responseStyle),
            errorHandling: Value(b.errorHandling),
            delegationStrategy: Value(b.delegationStrategy),
            temperature: Value(b.temperature),
            topP: Value(b.topP),
            maxTokens: Value(b.maxTokens),
            toolCallingEnabled: Value(b.toolCallingEnabled),
            memoryRetrievalMode: Value(b.memoryRetrievalMode),
            memoryRetentionPolicy: Value(b.memoryRetentionPolicy),
            scheduleMode: Value(b.scheduleMode),
            scheduleExpression: Value(b.scheduleExpression),
            isLocalModel: Value(b.isLocalModel),
            apiCredentialRef: Value(b.apiCredentialRef),
          ),
        );
    await writeStudioPref(
      '__agent_brain__',
      'autonomy_${b.agentId}',
      b.autonomyLevel,
    );
  }

  @override
  Future<void> savePermissions(AgentPermissions p) => _db
      .into(_db.agentPermissionsTable)
      .insertOnConflictUpdate(
        AgentPermissionsTableCompanion.insert(
          agentId: p.agentId,
          readKnowledge: Value(p.readKnowledge),
          executeTools: Value(p.executeTools),
          canDelegate: Value(p.canDelegate),
          canCommunicate: Value(p.canCommunicate),
          allowExternalNetwork: Value(p.allowExternalNetwork),
          allowInboundInvocation: Value(p.allowInboundInvocation),
          restrictToHierarchy: Value(p.restrictToHierarchy),
          writeWorkspaceFiles: Value(p.writeWorkspaceFiles),
          accessSharedKnowledge: Value(p.accessSharedKnowledge),
          accessMemory: Value(p.accessMemory),
          allowToolWrite: Value(p.allowToolWrite),
          allowToolDelete: Value(p.allowToolDelete),
          allowManualExecution: Value(p.allowManualExecution),
          allowScheduledExecution: Value(p.allowScheduledExecution),
          allowEventExecution: Value(p.allowEventExecution),
        ),
      );

  @override
  Future<void> saveMemory(AgentMemoryItem m) => _db
      .into(_db.agentMemories)
      .insertOnConflictUpdate(
        AgentMemoriesCompanion.insert(
          id: m.id,
          agentId: m.agentId,
          title: m.title,
          content: m.content,
          category: m.category,
          tier: Value(m.tier.wireName),
          source: Value(m.source),
          createdAt: m.createdAt.millisecondsSinceEpoch,
          updatedAt: Value(m.updatedAt?.millisecondsSinceEpoch),
        ),
      );

  @override
  Future<void> deleteMemory(String memoryId) => (_db.delete(
    _db.agentMemories,
  )..where((t) => t.id.equals(memoryId))).go();

  @override
  Future<void> saveConversation(AgentConversation c) => _db
      .into(_db.agentConversations)
      .insertOnConflictUpdate(
        AgentConversationsCompanion.insert(
          id: c.id,
          agentId: c.agentId,
          title: c.title,
          channel: Value(c.channel.wireName),
          peerAgentId: Value(c.peerAgentId),
          updatedAt: c.updatedAt.millisecondsSinceEpoch,
        ),
      );

  @override
  Future<void> deleteConversation(String conversationId) async {
    await (_db.delete(
      _db.agentMessages,
    )..where((t) => t.conversationId.equals(conversationId))).go();
    await (_db.delete(
      _db.agentConversations,
    )..where((t) => t.id.equals(conversationId))).go();
  }

  @override
  Future<List<AgentMessage>> listMessages(String conversationId) async {
    final rows =
        await (_db.select(_db.agentMessages)
              ..where((t) => t.conversationId.equals(conversationId))
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    return rows
        .map(
          (r) => AgentMessage(
            id: r.id,
            conversationId: r.conversationId,
            role: r.role,
            content: r.content,
            createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> addMessage(AgentMessage m) => _db
      .into(_db.agentMessages)
      .insertOnConflictUpdate(
        AgentMessagesCompanion.insert(
          id: m.id,
          conversationId: m.conversationId,
          role: m.role,
          content: m.content,
          createdAt: m.createdAt.millisecondsSinceEpoch,
        ),
      );

  @override
  Future<void> saveSkill(AgentSkill s) => _db
      .into(_db.agentSkills)
      .insertOnConflictUpdate(
        AgentSkillsCompanion.insert(
          id: s.id,
          agentId: s.agentId,
          name: s.name,
          description: s.description,
          enabled: Value(s.enabled),
          instructions: Value(s.instructions),
          version: Value(s.version),
          source: Value(s.source),
          filesJson: Value(s.filesJson),
        ),
      );

  @override
  Future<void> deleteSkill(String skillId) =>
      (_db.delete(_db.agentSkills)..where((t) => t.id.equals(skillId))).go();

  @override
  Future<void> saveTool(AgentTool t) => _db
      .into(_db.agentTools)
      .insertOnConflictUpdate(
        AgentToolsCompanion.insert(
          id: t.id,
          agentId: t.agentId,
          name: t.name,
          description: t.description,
          enabled: Value(t.enabled),
          permissionLevel: Value(t.permissionLevel),
          inputSchemaJson: Value(t.inputSchemaJson),
          source: Value(t.source),
          configJson: Value(t.configJson),
          lastResult: Value(t.lastResult),
        ),
      );

  @override
  Future<void> deleteTool(String toolId) =>
      (_db.delete(_db.agentTools)..where((t) => t.id.equals(toolId))).go();

  @override
  Future<void> saveMcpServer(AgentMcpServer s) => _db
      .into(_db.agentMcpServers)
      .insertOnConflictUpdate(
        AgentMcpServersCompanion.insert(
          id: s.id,
          agentId: s.agentId,
          name: s.name,
          endpoint: s.endpoint,
          status: Value(s.status),
          toolsSummary: Value(s.toolsSummary),
          description: Value(s.description),
          transport: Value(s.transport),
          argsJson: Value(s.argsJson),
          envJson: Value(s.envJson),
          authHeader: Value(s.authHeader),
          enabled: Value(s.enabled),
          discoveredToolsJson: Value(s.discoveredToolsJson),
          discoveredResourcesJson: Value(s.discoveredResourcesJson),
          discoveredPromptsJson: Value(s.discoveredPromptsJson),
          lastError: Value(s.lastError),
          lastCheckedAt: Value(s.lastCheckedAt?.millisecondsSinceEpoch),
        ),
      );

  @override
  Future<void> deleteMcpServer(String serverId) => (_db.delete(
    _db.agentMcpServers,
  )..where((t) => t.id.equals(serverId))).go();

  @override
  Future<void> saveKnowledgeFile(AgentKnowledgeFile f) => _db
      .into(_db.agentKnowledgeFiles)
      .insertOnConflictUpdate(
        AgentKnowledgeFilesCompanion.insert(
          id: f.id,
          agentId: f.agentId,
          name: f.name,
          sourceType: f.sourceType,
          sizeLabel: f.sizeLabel,
          indexed: Value(f.indexed),
          filePath: Value(f.filePath),
          contentExcerpt: Value(f.contentExcerpt),
          indexError: Value(f.indexError),
        ),
      );

  @override
  Future<void> deleteKnowledgeFile(String fileId) => (_db.delete(
    _db.agentKnowledgeFiles,
  )..where((t) => t.id.equals(fileId))).go();

  @override
  Future<void> saveExecutionLog(AgentExecutionLog log) => _db
      .into(_db.agentExecutionLogs)
      .insertOnConflictUpdate(
        AgentExecutionLogsCompanion.insert(
          id: log.id,
          agentId: log.agentId,
          workspaceId: log.workspaceId,
          executionType: log.executionType.wireName,
          status: log.status.wireName,
          summary: log.summary,
          modelRef: Value(log.modelRef),
          toolRef: Value(log.toolRef),
          peerAgentId: Value(log.peerAgentId),
          errorDetail: Value(log.errorDetail),
          eventsJson: Value(log.eventsJson),
          startedAt: log.startedAt.millisecondsSinceEpoch,
          completedAt: Value(log.completedAt?.millisecondsSinceEpoch),
          durationMs: Value(log.durationMs),
        ),
      );

  @override
  Future<List<AgentExecutionLog>> listExecutionLogs(String agentId) async {
    final rows =
        await (_db.select(_db.agentExecutionLogs)
              ..where((t) => t.agentId.equals(agentId))
              ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
              ..limit(200))
            .get();
    return rows.map(_toExecutionLog).toList(growable: false);
  }

  AgentExecutionLog _toExecutionLog(AgentExecutionLogRow r) => AgentExecutionLog(
    id: r.id,
    agentId: r.agentId,
    workspaceId: r.workspaceId,
    executionType: ExecutionType.fromWire(r.executionType),
    status: ExecutionStatus.fromWire(r.status),
    summary: r.summary,
    startedAt: DateTime.fromMillisecondsSinceEpoch(r.startedAt),
    completedAt: r.completedAt == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(r.completedAt!),
    durationMs: r.durationMs,
    modelRef: r.modelRef,
    toolRef: r.toolRef,
    peerAgentId: r.peerAgentId,
    errorDetail: r.errorDetail,
    eventsJson: r.eventsJson,
  );

  @override
  Future<String?> readStudioPref(String workspaceId, String key) async {
    final row =
        await (_db.select(_db.studioPrefs)..where(
              (t) => t.workspaceId.equals(workspaceId) & t.prefKey.equals(key),
            ))
            .getSingleOrNull();
    return row?.prefValue;
  }

  @override
  Future<void> writeStudioPref(String workspaceId, String key, String value) =>
      _db
          .into(_db.studioPrefs)
          .insertOnConflictUpdate(
            StudioPrefsCompanion.insert(
              workspaceId: workspaceId,
              prefKey: key,
              prefValue: value,
            ),
          );

  @override
  Future<Map<String, String>> listAllStudioPrefs(String workspaceId) async {
    final rows =
        await (_db.select(_db.studioPrefs)
              ..where((t) => t.workspaceId.equals(workspaceId)))
            .get();
    return {for (final r in rows) r.prefKey: r.prefValue};
  }

  AgentEntity _toAgent(AgentRow r) => AgentEntity(
    id: r.id,
    workspaceId: r.workspaceId,
    parentId: r.parentId,
    name: r.name,
    description: r.description,
    iconKey: r.iconKey,
    type: AgentType.fromWire(r.agentType),
    status: AgentStatus.fromWire(r.status),
    posX: r.posX,
    posY: r.posY,
    isSample: r.isSample,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
  );
}
