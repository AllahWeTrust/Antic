import 'dart:convert';
import 'dart:io';

import 'package:antic/application/server/workspace_sync_bus.dart';
import 'package:antic/application/server/workspace_sync_service.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/domain/speech/speech_types.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/agent/drift_agent_repository.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/persistence/drift_app_prefs_store.dart';
import 'package:antic/infrastructure/speech/drift_speech_repository.dart';
import 'package:antic/server/antic_http_server.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Full E2E bidirectional workspace sync across two real Drift DBs + live AnticServer (HTTP + WebSocket)', () async {
    final hostDb = AppDatabase(NativeDatabase.memory());
    final remoteDb = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await hostDb.close();
      await remoteDb.close();
    });

    final hostAgents = SyncingAgentRepository(DriftAgentRepository(hostDb));
    final hostModels = SyncingModelRepository(DriftModelRepository(hostDb));
    final hostSpeech = SyncingSpeechRepository(DriftSpeechRepository(hostDb));
    final hostPrefs = DriftAppPrefsStore(hostDb);
    final hostSync = WorkspaceSyncService(
      agentRepo: hostAgents,
      modelRepo: hostModels,
      prefsStore: hostPrefs,
      speechRepo: hostSpeech,
    );

    final remoteAgents = SyncingAgentRepository(DriftAgentRepository(remoteDb));
    final remoteModels = SyncingModelRepository(DriftModelRepository(remoteDb));
    final remoteSpeech = SyncingSpeechRepository(DriftSpeechRepository(remoteDb));
    final remotePrefs = DriftAppPrefsStore(remoteDb);
    final remoteSync = WorkspaceSyncService(
      agentRepo: remoteAgents,
      modelRepo: remoteModels,
      prefsStore: remotePrefs,
      speechRepo: remoteSpeech,
    );

    final tempDir = await Directory.systemTemp.createTemp('antic_full_sync_e2e_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    const wsId = 'ws-e2e-001';
    const token = 'antic_e2e_secret_token';
    final now = DateTime.now().toUtc();

    // 1. Seed EVERYTHING on Host PC DB
    await hostAgents.saveAgent(
      AgentEntity(
        id: 'ag-root',
        workspaceId: wsId,
        name: 'Abdullah',
        description: 'Root Orchestrator',
        iconKey: 'sparkles',
        type: AgentType.rootOrchestrator,
        status: AgentStatus.idle,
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
      ),
    );
    await hostAgents.saveBrain(
      const AgentBrain(
        agentId: 'ag-root',
        provider: 'Ollama',
        modelName: 'qwen3.5:4b',
        autonomyLevel: 'Autonomous',
        delegationStrategy: 'Automatic',
      ),
    );
    await hostAgents.savePermissions(
      const AgentPermissions(
        agentId: 'ag-root',
        canDelegate: true,
        writeWorkspaceFiles: true,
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
      ),
    );
    await hostAgents.writeStudioPref(wsId, 'sidebar_dock', 'right');
    await hostAgents.writeStudioPref(wsId, 'sidebar_edge_offset', '0.4200');
    await hostAgents.writeStudioPref(wsId, 'view_mode', 'graph');
    await hostAgents.writeStudioPref(
      wsId,
      'agent_triggers_ag-root',
      jsonEncode([
        {'id': 'trig-1', 'name': 'Webhook Ping', 'enabled': true},
      ]),
    );
    await hostAgents.saveExecutionLog(
      AgentExecutionLog(
        id: 'log-1',
        agentId: 'ag-root',
        workspaceId: wsId,
        executionType: ExecutionType.humanChat,
        status: ExecutionStatus.completed,
        summary: 'Initial run',
        startedAt: now,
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

    // 4. Correct token -> Host -> Remote pull transfers 100% of data
    await remotePrefs.write('remote_token_ws_$wsId', token);
    final pullRes = await remoteSync.pullFromRemoteDetailed(remoteWs);
    expect(pullRes.isOk, isTrue);

    expect((await remoteAgents.listByWorkspace(wsId)).length, 2);
    expect((await remoteAgents.listRelationships(wsId)).length, 1);
    final rBundle = await remoteAgents.loadResources('ag-root');
    expect(rBundle.soul.purpose, 'Coordinate everything');
    expect(rBundle.brain.modelName, 'qwen3.5:4b');
    expect(rBundle.brain.autonomyLevel, 'Autonomous');
    expect(rBundle.permissions.canDelegate, isTrue);
    expect(rBundle.memories.single.content, 'Adam');
    expect(rBundle.conversations.single.title, 'Morning Sync');
    expect((await remoteAgents.listMessages('conv-1')).single.content, 'Status report?');
    expect(rBundle.skills.single.name, 'Planning');
    expect(rBundle.tools.single.name, 'read_file');
    expect(rBundle.mcpServers.single.name, 'Local MCP');
    expect(rBundle.knowledgeFiles.single.name, 'spec.md');
    expect(rBundle.executionLogs.single.summary, 'Initial run');
    expect(
      await remoteAgents.readStudioPref(wsId, 'agent_triggers_ag-root'),
      contains('Webhook Ping'),
    );
    expect(await remoteAgents.readStudioPref(wsId, 'sidebar_dock'), 'right');
    expect(await remoteAgents.readStudioPref(wsId, 'sidebar_edge_offset'), '0.4200');
    expect(await remoteAgents.readStudioPref(wsId, 'view_mode'), 'graph');
    expect((await remoteModels.listProviders(wsId)).single.name, 'Local Ollama');
    expect((await remoteModels.listModels(wsId)).length, 2);
    expect((await remoteModels.listPlaygroundConversations(wsId)).single.title, 'Test Prompt');
    expect((await remoteModels.listPlaygroundMessages('pg-1')).single.content, 'Hello model');
    expect((await remoteSpeech.listConnections(wsId)).single.name, 'System TTS');
    expect((await remoteSpeech.getSettings(wsId)).ttsSpeed, 1.15);

    // 5. Remote edits (agents, chat, model registry deletion, playground chat, sidebar, speech)
    //    -> WorkspaceSyncBus fires + Push to Host + WebSocket broadcast received!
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
        role: 'agent',
        content: 'All systems green from Remote!',
        createdAt: now.add(const Duration(seconds: 1)),
      ),
    );
    await remoteAgents.writeStudioPref(wsId, 'sidebar_dock', 'left');
    await remoteAgents.writeStudioPref(
      wsId,
      'agent_triggers_ag-root',
      jsonEncode([
        {'id': 'trig-1', 'name': 'Webhook Ping', 'enabled': true},
        {'id': 'trig-2', 'name': 'Remote Trigger', 'enabled': true},
      ]),
    );
    await remoteAgents.deleteTool('tl-1');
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

    // Verify WebSocket notified connected clients
    expect(
      wsEvents.any((e) => e['type'] == 'workspace_changed' && e['workspaceId'] == wsId),
      isTrue,
    );

    // Verify Host DB now has EVERY SINGLE remote edit AND the model deletion!
    expect((await hostAgents.listMessages('conv-1')).length, 2);
    expect((await hostAgents.listMessages('conv-1')).last.content, 'All systems green from Remote!');
    expect(await hostAgents.readStudioPref(wsId, 'sidebar_dock'), 'left');
    expect(
      await hostAgents.readStudioPref(wsId, 'agent_triggers_ag-root'),
      contains('Remote Trigger'),
    );
    expect((await hostAgents.loadResources('ag-root')).tools, isEmpty);
    expect((await hostAgents.loadResources('ag-root')).memories, isEmpty);
    expect((await hostModels.listModels(wsId)).map((m) => m.id), ['mod-qwen']);
    expect((await hostModels.listPlaygroundMessages('pg-1')).length, 2);
    expect((await hostSpeech.getSettings(wsId)).ttsSpeed, 1.35);
    expect((await hostSpeech.getSettings(wsId)).autoSpeakResponses, isFalse);

    // 6. Verify dead/unreachable server reports clear error (never silently empty)
    await server.stop();
    final deadRes = await remoteSync.pullFromRemoteDetailed(remoteWs);
    expect(deadRes.outcome, RemoteSyncOutcome.unreachable);
    expect(deadRes.errorMessage, contains('Could not reach remote server'));
  });
}
