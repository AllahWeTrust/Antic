import 'dart:convert';
import 'dart:io';

import 'package:antic/application/server/workspace_sync_bus.dart';
import 'package:antic/application/server/workspace_sync_service.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/media/media_generation.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/domain/speech/speech_types.dart';
import 'package:antic/domain/usage/usage_entities.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/agent/drift_agent_repository.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/persistence/drift_app_prefs_store.dart';
import 'package:antic/infrastructure/speech/drift_speech_repository.dart';
import 'package:antic/infrastructure/usage/drift_usage_repository.dart';
import 'package:antic/server/antic_http_server.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tables that belong to installation-local registry/auth prefs rather than
/// individual workspace content. Every OTHER table discovered dynamically from
/// `sqlite_master` MUST be synced and verified row-by-row and column-by-column.
const _kNonWorkspaceTables = <String>{'workspaces', 'registry_meta'};

Future<List<String>> _listWorkspaceTables(AppDatabase db) async {
  final rows = await db
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
      )
      .get();
  return [
    for (final r in rows)
      if (!_kNonWorkspaceTables.contains(r.read<String>('name')))
        r.read<String>('name'),
  ];
}

Future<List<String>> _canonicalTableRows(AppDatabase db, String table) async {
  final rows = await db.customSelect('SELECT * FROM "$table"').get();
  final normalized = <String>[];
  for (final r in rows) {
    final keys = r.data.keys.toList()..sort();
    final map = <String, dynamic>{};
    for (final k in keys) {
      map[k] = r.data[k];
    }
    normalized.add(jsonEncode(map));
  }
  normalized.sort();
  return normalized;
}

/// Audits EVERY workspace table in SQLite dynamically (zero hardcoded allowlist)
/// so adding a new table or column without wiring sync fails immediately.
Future<Map<String, int>> _assertAllWorkspaceTablesIdentical(
  AppDatabase hostDb,
  AppDatabase remoteDb, {
  required String phase,
  bool requireNonEmpty = false,
}) async {
  final hostTables = await _listWorkspaceTables(hostDb);
  final remoteTables = await _listWorkspaceTables(remoteDb);
  expect(
    remoteTables,
    equals(hostTables),
    reason: '[$phase] Schema table list mismatch between Host and Remote DBs',
  );
  expect(
    hostTables.length,
    greaterThanOrEqualTo(24),
    reason: '[$phase] Expected at least 24 workspace tables in AppDatabase',
  );

  final counts = <String, int>{};
  for (final table in hostTables) {
    final hostRows = await _canonicalTableRows(hostDb, table);
    final remoteRows = await _canonicalTableRows(remoteDb, table);
    if (requireNonEmpty) {
      expect(
        hostRows,
        isNotEmpty,
        reason:
            '[$phase] Table "$table" was not seeded — schema-exhaustive test must cover every table',
      );
    }
    expect(
      remoteRows,
      equals(hostRows),
      reason:
          '[$phase] Row/column drift detected in SQLite table "$table"!\n'
          'Host (${hostRows.length}): $hostRows\n'
          'Remote (${remoteRows.length}): $remoteRows',
    );
    counts[table] = hostRows.length;
  }
  return counts;
}

void main() {
  test(
    'Schema-exhaustive E2E bidirectional workspace sync across ALL SQLite tables + live AnticServer (HTTP + WebSocket)',
    () async {
      final hostDb = AppDatabase(NativeDatabase.memory());
      final remoteDb = AppDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await hostDb.close();
        await remoteDb.close();
      });

      final hostAgents = SyncingAgentRepository(DriftAgentRepository(hostDb));
      final hostModels = SyncingModelRepository(DriftModelRepository(hostDb));
      final hostSpeech = SyncingSpeechRepository(DriftSpeechRepository(hostDb));
      final hostUsage = SyncingUsageRepository(DriftUsageRepository(hostDb));
      final hostPrefs = DriftAppPrefsStore(hostDb);
      final hostSync = WorkspaceSyncService(
        agentRepo: hostAgents,
        modelRepo: hostModels,
        prefsStore: hostPrefs,
        speechRepo: hostSpeech,
        usageRepo: hostUsage,
      );

      final remoteAgents = SyncingAgentRepository(DriftAgentRepository(remoteDb));
      final remoteModels = SyncingModelRepository(DriftModelRepository(remoteDb));
      final remoteSpeech = SyncingSpeechRepository(DriftSpeechRepository(remoteDb));
      final remoteUsage = SyncingUsageRepository(DriftUsageRepository(remoteDb));
      final remotePrefs = DriftAppPrefsStore(remoteDb);
      final remoteSync = WorkspaceSyncService(
        agentRepo: remoteAgents,
        modelRepo: remoteModels,
        prefsStore: remotePrefs,
        speechRepo: remoteSpeech,
        usageRepo: remoteUsage,
      );

      final tempDir = await Directory.systemTemp.createTemp('antic_full_sync_e2e_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      const wsId = 'ws-e2e-001';
      const token = 'antic_e2e_secret_token';
      final now = DateTime.utc(2026, 12, 22, 12, 0, 0);

      // 1. Seed EVERY SINGLE workspace table on Host PC DB (21/21 tables)
      await hostAgents.saveAgent(
        AgentEntity(
          id: 'ag-root',
          workspaceId: wsId,
          name: 'Abdullah',
          description: 'Root Orchestrator',
          iconKey: 'sparkles',
          type: AgentType.rootOrchestrator,
          status: AgentStatus.idle,
          posX: 120.5,
          posY: 240.25,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await hostAgents.saveAgent(
        AgentEntity(
          id: 'ag-child',
          workspaceId: wsId,
          parentId: 'ag-root',
          name: 'Researcher',
          iconKey: 'search',
          type: AgentType.specialized,
          status: AgentStatus.idle,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await hostAgents.saveSoul(const AgentSoul(agentId: 'ag-child'));
      await hostAgents.saveBrain(const AgentBrain(agentId: 'ag-child'));
      await hostAgents.savePermissions(const AgentPermissions(agentId: 'ag-child'));
      await hostAgents.saveRelationship(
        const AgentRelationship(
          id: 'rel-1',
          workspaceId: wsId,
          sourceAgentId: 'ag-root',
          targetAgentId: 'ag-child',
          type: RelationshipType.delegation,
          label: 'delegates',
        ),
      );
      await hostAgents.saveSoul(
        const AgentSoul(
          agentId: 'ag-root',
          purpose: 'Coordinate everything',
          personality: 'Warm and sharp',
          systemInstructions: 'Always verify.',
          behavioralPrinciples: 'Concise and factual',
          constraints: 'Never fabricate',
          identityNotes: 'Root owner agent',
        ),
      );
      await hostAgents.saveBrain(
        const AgentBrain(
          agentId: 'ag-root',
          provider: 'Ollama',
          modelName: 'qwen3.5:4b',
          primaryModelId: 'mod-qwen',
          autonomyLevel: 'Autonomous',
          delegationStrategy: 'Automatic',
          reasoningMode: 'Medium',
          temperature: 0.35,
          maxTokens: 4096,
        ),
      );
      await hostAgents.savePermissions(
        const AgentPermissions(
          agentId: 'ag-root',
          canDelegate: true,
          writeWorkspaceFiles: true,
          allowManualExecution: true,
          allowScheduledExecution: true,
        ),
      );
      await hostAgents.saveMemory(
        AgentMemoryItem(
          id: 'mem-1',
          agentId: 'ag-root',
          title: 'User Name',
          content: 'Adam',
          category: 'identity',
          createdAt: now,
        ),
      );
      await hostAgents.saveConversation(
        AgentConversation(
          id: 'conv-1',
          agentId: 'ag-root',
          title: 'Morning Sync',
          updatedAt: now,
        ),
      );
      await hostAgents.addMessage(
        AgentMessage(
          id: 'msg-1',
          conversationId: 'conv-1',
          role: 'user',
          content: 'Status report?',
          createdAt: now,
        ),
      );
      await hostAgents.saveSkill(
        const AgentSkill(
          id: 'sk-1',
          agentId: 'ag-root',
          name: 'Planning',
          description: 'Structured plans',
          enabled: true,
        ),
      );
      await hostAgents.saveTool(
        const AgentTool(
          id: 'tl-1',
          agentId: 'ag-root',
          name: 'read_file',
          description: 'Reads files',
          enabled: true,
          permissionLevel: 'read',
        ),
      );
      await hostAgents.saveMcpServer(
        const AgentMcpServer(
          id: 'mcp-1',
          agentId: 'ag-root',
          name: 'Local MCP',
          endpoint: 'http://127.0.0.1:9000',
          status: 'connected',
          toolsSummary: '3 tools',
        ),
      );
      await hostAgents.saveKnowledgeFile(
        const AgentKnowledgeFile(
          id: 'kf-1',
          agentId: 'ag-root',
          name: 'spec.md',
          sourceType: 'markdown',
          sizeLabel: '4 KB',
          indexed: true,
          contentExcerpt: 'Architecture spec excerpt',
        ),
      );
      await hostAgents.writeStudioPref(wsId, 'sidebar_dock', 'right');
      await hostAgents.writeStudioPref(wsId, 'sidebar_edge_offset', '0.4200');
      await hostAgents.writeStudioPref(wsId, 'sidebar_expanded', 'true');
      await hostAgents.writeStudioPref(wsId, 'view_mode', 'graph');
      await hostAgents.writeStudioPref(
        wsId,
        'agent_panel_prefs',
        jsonEncode({'tab': 'chat', 'dock': 'right', 'dw': 480}),
      );
      await hostAgents.writeStudioPref(
        wsId,
        'node_positions_radial',
        jsonEncode({'ag-root': [120.5, 240.25]}),
      );
      await hostAgents.writeStudioPref(
        wsId,
        'agent_triggers_ag-root',
        jsonEncode([
          {'id': 'trig-1', 'name': 'Webhook Ping', 'enabled': true},
        ]),
      );
      await hostAgents.writeStudioPref(
        wsId,
        'agent_trigger_history_ag-root',
        jsonEncode([
          {'id': 'hist-1', 'triggerId': 'trig-1', 'status': 'fired'},
        ]),
      );
      await hostAgents.writeStudioPref(wsId, 'agent_active_conv_ag-root', 'conv-1');
      await hostAgents.saveExecutionLog(
        AgentExecutionLog(
          id: 'log-1',
          agentId: 'ag-root',
          workspaceId: wsId,
          executionType: ExecutionType.humanChat,
          status: ExecutionStatus.completed,
          summary: 'Initial run',
          startedAt: now,
          completedAt: now.add(const Duration(seconds: 2)),
          durationMs: 2000,
          modelRef: 'qwen3.5:4b',
        ),
      );

      await hostModels.saveProvider(
        const ProviderConnection(
          id: 'prov-ollama',
          workspaceId: wsId,
          kind: ProviderKind.ollama,
          name: 'Local Ollama',
          endpointUrl: 'http://127.0.0.1:11434',
          isConnected: true,
        ),
      );
      await hostModels.saveModel(
        WorkspaceModel(
          id: 'mod-qwen',
          workspaceId: wsId,
          name: 'qwen3.5:4b',
          modelIdentifier: 'qwen3.5:4b',
          category: ModelCategory.endpointExposed,
          source: ModelAcquisitionSource.ollamaLibrary,
          format: ModelFormat.gguf,
          providerConnectionId: 'prov-ollama',
          inferenceStatus: InferenceConfigStatus.ready,
          createdAt: now,
        ),
      );
      await hostModels.saveModel(
        WorkspaceModel(
          id: 'mod-temp',
          workspaceId: wsId,
          name: 'temp-model',
          modelIdentifier: 'temp-model',
          category: ModelCategory.localArtifact,
          source: ModelAcquisitionSource.huggingFace,
          format: ModelFormat.safetensors,
          createdAt: now,
        ),
      );
      await hostModels.savePlaygroundConversation(
        ModelPlaygroundConversation(
          id: 'pg-1',
          workspaceId: wsId,
          modelId: 'mod-qwen',
          title: 'Test Prompt',
          updatedAt: now,
        ),
      );
      await hostModels.addPlaygroundMessage(
        ModelPlaygroundMessage(
          id: 'pgm-1',
          conversationId: 'pg-1',
          role: 'user',
          content: 'Hello model',
          createdAt: now,
        ),
      );
      await hostModels.saveGeneratedMedia(
        GeneratedMediaItem(
          id: 'media-1',
          workspaceId: wsId,
          modelId: 'mod-qwen',
          runtimeEndpoint: 'http://127.0.0.1:18420',
          task: MediaGenerationTask.textToImage,
          prompt: 'Emerald geometric skyline',
          negativePrompt: 'blurry',
          filePath: 'C:/tmp/antic_media_1.png',
          mimeType: 'image/png',
          width: 1024,
          height: 1024,
          createdAt: now,
        ),
      );

      await hostSpeech.saveConnection(
        const SpeechProviderConnection(
          id: 'sp-1',
          workspaceId: wsId,
          kind: SpeechProviderKind.osNative,
          name: 'System TTS',
          endpointUrl: 'local://system',
          isConnected: true,
        ),
      );
      await hostUsage.saveUsageRecord(
        AiUsageRecord(
          id: 'usg-1',
          workspaceId: wsId,
          agentId: 'ag-root',
          agentName: 'Abdullah',
          taskId: 'conv-1',
          taskTitle: 'Sync Audit',
          taskCategory: 'agent_chat',
          messageId: 'msg-1',
          modelId: 'mod-qwen',
          modelName: 'qwen3.5:4b',
          modelIdentifier: 'qwen3.5:4b',
          providerId: 'prov-ollama',
          providerName: 'Local Ollama',
          providerKind: 'ollama',
          isLocal: true,
          iterationNumber: 1,
          inputTokens: 420,
          outputTokens: 180,
          totalCostUsd: 0.000012,
          apiCostUsd: 0.000012,
          costSource: UsageCostSource.estimatedLocal,
          usageSource: UsageMetricSource.providerReported,
          durationMs: 320,
          createdAt: now,
        ),
      );
      await hostUsage.savePricingRate(
        ModelPricingRate(
          id: 'rate-sync-1',
          providerKind: 'openai',
          modelPattern: 'gpt-4.1',
          inputPer1MTokensUsd: 2.0,
          outputPer1MTokensUsd: 8.0,
          effectiveFrom: now,
          updatedAt: now,
        ),
      );
      await hostUsage.saveBudgetRule(
        UsageBudgetRule(
          id: 'bdg-sync-1',
          workspaceId: wsId,
          scope: BudgetScope.global,
          period: BudgetPeriod.monthly,
          limitUsd: 50.0,
          policy: BudgetPolicy.pauseAndNotify,
          updatedAt: now,
        ),
      );
      await hostSpeech.saveSettings(
        const WorkspaceSpeechSettings(
          workspaceId: wsId,
          defaultTtsConnectionId: 'sp-1',
          ttsSpeed: 1.15,
          autoSpeakResponses: true,
        ),
      );

      // 2. Start live AnticServer bound to Host DB
      final server = AnticServer(
        host: '127.0.0.1',
        port: 0,
        dataDir: tempDir,
        webDir: tempDir,
        accessToken: token,
        onExportWorkspaceSync: (id) => hostSync.exportSnapshot(id),
        onImportWorkspaceSync: (id, snap) => hostSync.importSnapshot(id, snap),
      );
      await server.start();
      addTearDown(server.stop);

      final origin = 'http://127.0.0.1:${server.boundPort}';
      final remoteWs = Workspace(
        id: wsId,
        name: 'E2E Workspace',
        deployment: DeploymentType.custom,
        location: origin,
        status: ConnectionStatus.online,
        createdAt: now,
        lastUsedAt: now,
      );

      // 3. Wrong token -> explicit unauthorized outcome (never silent!)
      await remotePrefs.write('remote_token_ws_$wsId', 'wrong-token');
      final unauthRes = await remoteSync.pullFromRemoteDetailed(remoteWs);
      expect(unauthRes.outcome, RemoteSyncOutcome.unauthorized);
      expect(unauthRes.errorMessage, contains('401'));

      // 4. Correct token -> Host -> Remote pull transfers 100% of ALL 21 tables
      await remotePrefs.write('remote_token_ws_$wsId', token);
      final pullRes = await remoteSync.pullFromRemoteDetailed(remoteWs);
      expect(
        pullRes.isOk,
        isTrue,
        reason: 'pullFromRemoteDetailed failed: ${pullRes.outcome} / ${pullRes.errorMessage}',
      );

      final phase1Counts = await _assertAllWorkspaceTablesIdentical(
        hostDb,
        remoteDb,
        phase: 'Host -> Remote initial pull',
        requireNonEmpty: true,
      );
      // ignore: avoid_print
      print('Phase 1 (Host -> Remote) verified ${phase1Counts.length} tables: $phase1Counts');

      // 5. Remote edits + deletions across tables -> Push to Host + WebSocket broadcast
      final wsClient = await WebSocket.connect(
        'ws://127.0.0.1:${server.boundPort}/api/v1/workspaces/$wsId/ws',
      );
      addTearDown(wsClient.close);
      final wsEvents = <Map<String, dynamic>>[];
      final wsSub = wsClient.listen((raw) {
        wsEvents.add(jsonDecode(raw.toString()) as Map<String, dynamic>);
      });
      addTearDown(wsSub.cancel);
      wsClient.add(jsonEncode({'type': 'auth', 'token': token}));
      wsClient.add(jsonEncode({'type': 'ping'}));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(wsEvents.any((e) => e['type'] == 'pong'), isTrue);

      final busEvents = <String>[];
      final busSub = WorkspaceSyncBus.instance.stream.listen(busEvents.add);
      addTearDown(busSub.cancel);

      await remoteAgents.addMessage(
        AgentMessage(
          id: 'msg-2',
          conversationId: 'conv-1',
          role: 'assistant',
          content: 'All systems green from Remote!',
          createdAt: now.add(const Duration(seconds: 1)),
        ),
      );
      await remoteAgents.writeStudioPref(wsId, 'sidebar_dock', 'left');
      await remoteAgents.writeStudioPref(wsId, 'agent_active_conv_ag-root', '');
      await remoteAgents.writeStudioPref(
        wsId,
        'agent_triggers_ag-root',
        jsonEncode([
          {'id': 'trig-1', 'name': 'Webhook Ping', 'enabled': true},
          {'id': 'trig-2', 'name': 'Remote Trigger', 'enabled': true},
        ]),
      );
      await remoteAgents.saveTool(
        const AgentTool(
          id: 'tl-1',
          agentId: 'ag-root',
          name: 'read_file_v2',
          description: 'Edited tool from remote',
          enabled: true,
          permissionLevel: 'read',
        ),
      );
      await remoteAgents.saveMcpServer(
        const AgentMcpServer(
          id: 'mcp-1',
          agentId: 'ag-root',
          name: 'Local MCP Edited',
          endpoint: 'http://127.0.0.1:9100',
          status: 'connected',
          toolsSummary: '5 tools',
        ),
      );
      await remoteAgents.deleteMemory('mem-1');
      await remoteModels.deleteModel('mod-temp');
      await remoteModels.addPlaygroundMessage(
        ModelPlaygroundMessage(
          id: 'pgm-2',
          conversationId: 'pg-1',
          role: 'assistant',
          content: 'Reply from remote playground',
          createdAt: now.add(const Duration(seconds: 2)),
        ),
      );
      await remoteSpeech.saveSettings(
        const WorkspaceSpeechSettings(
          workspaceId: wsId,
          defaultTtsConnectionId: 'sp-1',
          ttsSpeed: 1.35,
          autoSpeakResponses: false,
        ),
      );

      expect(busEvents, contains(wsId));

      final pushOk = await remoteSync.pushToRemote(remoteWs);
      expect(pushOk, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(
        wsEvents.any(
          (e) => e['type'] == 'workspace_changed' && e['workspaceId'] == wsId,
        ),
        isTrue,
      );

      // Diff EVERY SINGLE TABLE row-by-row and column-by-column after Remote -> Host push!
      final phase2Counts = await _assertAllWorkspaceTablesIdentical(
        hostDb,
        remoteDb,
        phase: 'Remote -> Host edits & deletions',
      );
      // ignore: avoid_print
      print('Phase 2 (Remote -> Host) verified ${phase2Counts.length} tables: $phase2Counts');

      // Spot-check key mutations landed on Host
      expect((await hostAgents.loadResources('ag-root')).tools.single.name, 'read_file_v2');
      expect((await hostAgents.loadResources('ag-root')).mcpServers.single.name, 'Local MCP Edited');
      expect((await hostAgents.loadResources('ag-root')).memories, isEmpty);
      expect((await hostModels.listModels(wsId)).map((m) => m.id), ['mod-qwen']);
      expect(await hostAgents.readStudioPref(wsId, 'agent_active_conv_ag-root'), '');

      // 6. Concurrent exportSnapshot during importSnapshot NEVER sees half-imported state
      final freshDb = AppDatabase(NativeDatabase.memory());
      addTearDown(freshDb.close);
      final freshSync = WorkspaceSyncService(
        agentRepo: SyncingAgentRepository(DriftAgentRepository(freshDb)),
        modelRepo: SyncingModelRepository(DriftModelRepository(freshDb)),
        speechRepo: SyncingSpeechRepository(DriftSpeechRepository(freshDb)),
        usageRepo: SyncingUsageRepository(DriftUsageRepository(freshDb)),
        prefsStore: DriftAppPrefsStore(freshDb),
      );
      final fullHostSnap = await hostSync.exportSnapshot(wsId);
      final importFuture = freshSync.importSnapshot(wsId, fullHostSnap);
      final concurrentExportFuture = freshSync.exportSnapshot(wsId);
      await importFuture;
      final exportedAfterConcurrent = await concurrentExportFuture;
      expect((exportedAfterConcurrent['agents'] as List).length, 2);
      expect((exportedAfterConcurrent['providers'] as List).length, 1);
      expect((exportedAfterConcurrent['models'] as List).length, 1);
      expect(
        ((exportedAfterConcurrent['agentResources'] as Map)['ag-root']
            as Map)['brain']['modelName'],
        'qwen3.5:4b',
      );

      // 7. Dead/unreachable server reports clear error (never silently empty)
      await server.stop();
      final deadRes = await remoteSync.pullFromRemoteDetailed(remoteWs);
      expect(deadRes.outcome, RemoteSyncOutcome.unreachable);
      expect(deadRes.errorMessage, contains('Could not reach remote server'));
    },
  );
}
