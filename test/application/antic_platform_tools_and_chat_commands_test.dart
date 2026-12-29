import 'dart:async';
import 'dart:convert';

import 'package:antic/application/agent/agent_trigger_engine.dart';
import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/chat/antic_platform_tools.dart';
import 'package:antic/application/chat/runtime_prompt_builder.dart';
import 'package:antic/application/chat/slash_command_expander.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/application/server/local_host_controller.dart';
import 'package:antic/application/speech/workspace_speech_controller.dart';
import 'package:antic/application/usage/ai_usage_service.dart';
import 'package:antic/core/widgets/antic_keyboard_scroll.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_repository.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/media/media_generation.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_repository.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/platform/tts_service.dart';
import 'package:antic/domain/playground/playground_tools.dart';
import 'package:antic/domain/runtime/hardware_profile.dart';
import 'package:antic/domain/runtime/managed_runtime.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/domain/speech/speech_repository.dart';
import 'package:antic/domain/speech/speech_types.dart';
import 'package:antic/domain/usage/usage_entities.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/domain/workspace/workspace_query.dart';
import 'package:antic/domain/workspace/workspace_repository.dart';
import 'package:antic/infrastructure/model/provider_request_templates.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:antic/infrastructure/speech/audio_io_services.dart';
import 'package:antic/infrastructure/speech/speech_gateway.dart';
import 'package:antic/presentation/studio/widgets/antic_activity_and_diff_viewer.dart';
import 'package:antic/presentation/studio/widgets/antic_media_widgets.dart';
import 'package:antic/presentation/studio/widgets/live_voice_bar.dart';
import 'package:antic/presentation/studio/widgets/rich_message_renderer.dart';
import 'package:antic/presentation/studio/widgets/shared_chat_widgets.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _MemAgentRepo implements AgentRepository {
  final Map<String, AgentEntity> agents = {};
  final Map<String, AgentRelationship> rels = {};
  final Map<String, AgentSoul> souls = {};
  final Map<String, AgentBrain> brains = {};
  final Map<String, AgentPermissions> perms = {};
  final Map<String, List<AgentMemoryItem>> memories = {};
  final Map<String, List<AgentSkill>> skills = {};
  final Map<String, List<AgentTool>> tools = {};
  final Map<String, List<AgentMcpServer>> mcps = {};
  final Map<String, List<AgentKnowledgeFile>> knowledge = {};
  final List<AgentExecutionLog> execLogs = [];
  final Map<String, String> prefs = {};

  @override
  Future<List<AgentEntity>> listByWorkspace(String workspaceId) async =>
      agents.values.where((a) => a.workspaceId == workspaceId).toList();
  @override
  Future<AgentEntity?> findById(String agentId) async => agents[agentId];
  @override
  Future<void> saveAgent(AgentEntity agent) async => agents[agent.id] = agent;
  @override
  Future<void> updatePosition(String agentId, double? x, double? y) async {}
  @override
  Future<void> deleteAgent(String agentId) async => agents.remove(agentId);
  @override
  Future<List<AgentRelationship>> listRelationships(String workspaceId) async =>
      rels.values.where((r) => r.workspaceId == workspaceId).toList();
  @override
  Future<void> saveRelationship(AgentRelationship r) async => rels[r.id] = r;
  @override
  Future<void> deleteRelationship(String id) async => rels.remove(id);
  @override
  Future<AgentResourcesBundle> loadResources(String agentId) async =>
      AgentResourcesBundle(
        soul: souls[agentId] ?? AgentSoul(agentId: agentId),
        brain: brains[agentId] ?? AgentBrain(agentId: agentId),
        permissions: perms[agentId] ?? AgentPermissions(agentId: agentId),
        memories: List.unmodifiable(memories[agentId] ?? const []),
        conversations: const [],
        skills: List.unmodifiable(skills[agentId] ?? const []),
        tools: List.unmodifiable(tools[agentId] ?? const []),
        mcpServers: List.unmodifiable(mcps[agentId] ?? const []),
        knowledgeFiles: List.unmodifiable(knowledge[agentId] ?? const []),
        executionLogs: const [],
      );
  @override
  Future<void> saveSoul(AgentSoul s) async => souls[s.agentId] = s;
  @override
  Future<void> saveBrain(AgentBrain b) async => brains[b.agentId] = b;
  @override
  Future<void> savePermissions(AgentPermissions p) async =>
      perms[p.agentId] = p;
  @override
  Future<void> saveMemory(AgentMemoryItem item) async {
    final l = memories.putIfAbsent(item.agentId, () => []);
    l.removeWhere((x) => x.id == item.id);
    l.add(item);
  }
  @override
  Future<void> deleteMemory(String id) async {
    for (final l in memories.values) {
      l.removeWhere((x) => x.id == id);
    }
  }
  @override
  Future<void> saveConversation(AgentConversation c) async {}
  @override
  Future<void> deleteConversation(String id) async {}
  @override
  Future<List<AgentMessage>> listMessages(String id) async => const [];
  @override
  Future<void> addMessage(AgentMessage m) async {}
  @override
  Future<void> saveSkill(AgentSkill s) async {
    final l = skills.putIfAbsent(s.agentId, () => []);
    l.removeWhere((x) => x.id == s.id);
    l.add(s);
  }
  @override
  Future<void> deleteSkill(String id) async {
    for (final l in skills.values) {
      l.removeWhere((x) => x.id == id);
    }
  }
  @override
  Future<void> saveTool(AgentTool t) async {
    final l = tools.putIfAbsent(t.agentId, () => []);
    l.removeWhere((x) => x.id == t.id);
    l.add(t);
  }
  @override
  Future<void> deleteTool(String id) async {
    for (final l in tools.values) {
      l.removeWhere((x) => x.id == id);
    }
  }
  @override
  Future<void> saveMcpServer(AgentMcpServer s) async {
    final l = mcps.putIfAbsent(s.agentId, () => []);
    l.removeWhere((x) => x.id == s.id);
    l.add(s);
  }
  @override
  Future<void> deleteMcpServer(String id) async {
    for (final l in mcps.values) {
      l.removeWhere((x) => x.id == id);
    }
  }
  @override
  Future<void> saveKnowledgeFile(AgentKnowledgeFile f) async {
    final l = knowledge.putIfAbsent(f.agentId, () => []);
    l.removeWhere((x) => x.id == f.id);
    l.add(f);
  }
  @override
  Future<void> deleteKnowledgeFile(String id) async {
    for (final l in knowledge.values) {
      l.removeWhere((x) => x.id == id);
    }
  }
  @override
  Future<void> saveExecutionLog(AgentExecutionLog log) async =>
      execLogs.add(log);
  @override
  Future<List<AgentExecutionLog>> listExecutionLogs(String agentId) async =>
      execLogs.where((l) => l.agentId == agentId).toList();
  @override
  Future<String?> readStudioPref(String wsId, String key) async =>
      prefs['$wsId::$key'];
  @override
  Future<void> writeStudioPref(String wsId, String key, String value) async =>
      prefs['$wsId::$key'] = value;
  @override
  Future<Map<String, String>> listAllStudioPrefs(String wsId) async =>
      Map.fromEntries(
        prefs.entries
            .where((e) => e.key.startsWith('$wsId::'))
            .map((e) => MapEntry(e.key.substring('$wsId::'.length), e.value)),
      );
}

class _MemModelRepo implements ModelRepository {
  final Map<String, ProviderConnection> providers = {};
  final Map<String, WorkspaceModel> models = {};
  @override
  Future<List<ProviderConnection>> listProviders(String wsId) async =>
      providers.values.where((p) => p.workspaceId == wsId).toList();
  @override
  Future<void> saveProvider(ProviderConnection p) async => providers[p.id] = p;
  @override
  Future<void> deleteProvider(String id) async => providers.remove(id);
  @override
  Future<List<WorkspaceModel>> listModels(String wsId) async =>
      models.values.where((m) => m.workspaceId == wsId).toList();
  @override
  Future<void> saveModel(WorkspaceModel m) async => models[m.id] = m;
  @override
  Future<void> deleteModel(String id) async => models.remove(id);
  @override
  Future<WorkspaceModel?> findReusableModelOnHost({
    required List<String> hostWorkspaceIds,
    String checksumSha256 = '',
    String sourceRepo = '',
    String variant = '',
    String modelIdentifier = '',
  }) async => null;
  @override
  Future<int> countReferencesToLocalPath(
    String localPath, {
    String? excludeModelId,
  }) async => 0;
  final Map<String, ModelPlaygroundConversation> _pgConvs = {};
  @override
  Future<List<ModelPlaygroundConversation>> listPlaygroundConversations(
    String wsId,
  ) async => _pgConvs.values.where((c) => c.workspaceId == wsId).toList();
  @override
  Future<void> savePlaygroundConversation(
    ModelPlaygroundConversation conv,
  ) async {
    _pgConvs[conv.id] = conv;
  }
  @override
  Future<void> deletePlaygroundConversation(String id) async {
    _pgConvs.remove(id);
  }
  @override
  Future<List<ModelPlaygroundMessage>> listPlaygroundMessages(
    String id,
  ) async => const [];
  @override
  Future<void> addPlaygroundMessage(ModelPlaygroundMessage m) async {}
  @override
  Future<List<GeneratedMediaItem>> listGeneratedMedia(String wsId) async =>
      const [];
  @override
  Future<void> saveGeneratedMedia(GeneratedMediaItem item) async {}
  @override
  Future<void> deleteGeneratedMedia(String id) async {}
}

class _MemSpeechRepo implements SpeechRepository {
  final Map<String, WorkspaceSpeechSettings> settings = {};
  final Map<String, SpeechProviderConnection> conns = {};
  @override
  Future<List<SpeechProviderConnection>> listConnections(String wsId) async =>
      conns.values.where((c) => c.workspaceId == wsId).toList(growable: false);
  @override
  Future<void> saveConnection(SpeechProviderConnection c) async =>
      conns[c.id] = c;
  @override
  Future<void> deleteConnection(String id) async => conns.remove(id);
  @override
  Future<List<String>> listWorkspaceIdsUsingKind(
    SpeechProviderKind kind, {
    String? excludeWorkspaceId,
  }) async => conns.values
      .where(
        (c) =>
            c.kind == kind &&
            (excludeWorkspaceId == null || c.workspaceId != excludeWorkspaceId),
      )
      .map((c) => c.workspaceId)
      .toSet()
      .toList(growable: false);
  @override
  Future<WorkspaceSpeechSettings> getSettings(String wsId) async =>
      settings[wsId] ?? WorkspaceSpeechSettings(workspaceId: wsId);
  @override
  Future<void> saveSettings(WorkspaceSpeechSettings s) async =>
      settings[s.workspaceId] = s;
}

class _MemWorkspaceRepo implements WorkspaceRepository {
  final Map<String, Workspace> map = {};
  @override
  Future<WorkspacePage> fetchPage({
    WorkspaceQuery query = const WorkspaceQuery(),
    String? cursor,
    int limit = 20,
  }) async => WorkspacePage(items: map.values.toList(), nextCursor: null);
  @override
  Future<Workspace?> findById(String id) async => map[id];
  @override
  Future<Workspace?> findByLocation(
    DeploymentType deployment,
    String location,
  ) async => null;
  @override
  Future<void> save(Workspace w) async => map[w.id] = w;
  @override
  Future<void> markUsed(String id, DateTime at) async {}
  @override
  Future<void> updateStatus(String id, ConnectionStatus status) async {}
  @override
  Future<void> delete(String id) async => map.remove(id);
}

class _MemPrefs implements AppPrefsStore {
  final Map<String, String> data = {'profile_name': 'Youssef', 'theme_mode': 'dark'};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

void main() {
  test(
    'AnticRuntimePromptBuilder uses dynamic discovery pointer with zero hardcoded essay',
    () {
      final ctx = AnticRuntimePromptBuilder.anticPlatformContext(
        workspaceName: 'Testing',
        workspaceRootPath: r'C:\ws',
      );
      expect(ctx, contains('antic_discover_platform'));
      expect(ctx, contains('antic_manage_agents'));
      expect(ctx, isNot(contains('four core areas')));
      expect(ctx, isNot(contains('Radial/Tree/Graph')));
    },
  );

  test(
    'AnticPlatformToolBridge discovers live platform state (redacting API keys) and executes full CRUD across agents, capabilities, models, and settings',
    () async {
      final agentRepo = _MemAgentRepo();
      final modelRepo = _MemModelRepo();
      final speechRepo = _MemSpeechRepo();
      final wsRepo = _MemWorkspaceRepo();
      final prefs = _MemPrefs();
      final triggerStore = AgentTriggerStore(agentRepo);
      const wsId = 'ws-test-1';

      await wsRepo.save(
        Workspace(
          id: wsId,
          name: 'Testing',
          description: 'Initial desc',
          deployment: DeploymentType.local,
          location: r'C:\Testing',
          status: ConnectionStatus.ready,
          createdAt: DateTime.utc(2026, 1, 1),
          lastUsedAt: DateTime.utc(2026, 1, 1),
        ),
      );
      await modelRepo.saveProvider(
        const ProviderConnection(
          id: 'prov-1',
          workspaceId: wsId,
          kind: ProviderKind.openai,
          name: 'OpenAI',
          endpointUrl: 'https://api.openai.com/v1',
          apiKey: 'sk-SUPER-SECRET-KEY',
          isConnected: true,
        ),
      );
      await modelRepo.saveModel(
        WorkspaceModel(
          id: 'mod-1',
          workspaceId: wsId,
          name: 'qwen3.5:4b',
          modelIdentifier: 'qwen3.5:4b',
          category: ModelCategory.localArtifact,
          source: ModelAcquisitionSource.ollamaLibrary,
          providerConnectionId: 'prov-1',
          format: ModelFormat.ollamaBlob,
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      );

      final mutatedAreas = <String>[];
      final bridge = AnticPlatformToolBridge(
        workspaceId: wsId,
        agentRepo: agentRepo,
        modelRepo: modelRepo,
        speechRepo: speechRepo,
        workspaceRepo: wsRepo,
        prefsStore: prefs,
        triggerStore: triggerStore,
        onMutated: (area, {agentId}) => mutatedAreas.add(area),
      );

      // 1. Discover platform — API key must NEVER leak
      final discRaw = await bridge.execute(
        const AnticToolCall(
          id: 'c1',
          name: 'antic_discover_platform',
          arguments: {},
        ),
      );
      expect(discRaw, isNot(contains('sk-SUPER-SECRET-KEY')));
      final disc = jsonDecode(discRaw) as Map<String, dynamic>;
      expect((disc['activeWorkspace'] as Map)['name'], 'Testing');
      expect((disc['models'] as List).length, 1);
      expect(((disc['providers'] as List).first as Map)['hasApiKey'], isTrue);
      expect((disc['httpApiEndpoints'] as List), isNotEmpty);

      // 2. Create agent with soul, brain, permissions -> inspect -> update
      final createdRaw = await bridge.execute(
        const AnticToolCall(
          id: 'c2',
          name: 'antic_manage_agents',
          arguments: {
            'action': 'create',
            'name': 'Architect',
            'description': 'Designs workflows',
            'soul': {'purpose': 'Build systems'},
            'brain': {'autonomyLevel': 'Autonomous', 'temperature': 0.2},
            'permissions': {'allowToolWrite': true},
          },
        ),
      );
      final createdId =
          ((jsonDecode(createdRaw) as Map)['agent'] as Map)['id'] as String;
      final insp = jsonDecode(
        await bridge.execute(
          AnticToolCall(
            id: 'c3',
            name: 'antic_manage_agents',
            arguments: {'action': 'inspect', 'agent_id': createdId},
          ),
        ),
      ) as Map<String, dynamic>;
      expect((insp['soul'] as Map)['purpose'], 'Build systems');
      expect((insp['brain'] as Map)['autonomyLevel'], 'Autonomous');
      expect((insp['permissions'] as Map)['allowToolWrite'], isTrue);

      // 3. Add skill + trigger via antic_manage_agent_capabilities
      await bridge.execute(
        const AnticToolCall(
          id: 'c4',
          name: 'antic_manage_agent_capabilities',
          arguments: {
            'agent_id': 'Architect',
            'target': 'skill',
            'action': 'save',
            'data': {
              'name': 'Code Audit',
              'description': 'Audits Dart files',
              'instructions': 'Check null safety and async guards.',
            },
          },
        ),
      );
      await bridge.execute(
        const AnticToolCall(
          id: 'c5',
          name: 'antic_manage_agent_capabilities',
          arguments: {
            'agent_id': 'Architect',
            'target': 'trigger',
            'action': 'save',
            'data': {
              'name': 'Daily Audit',
              'category': 'scheduled',
              'eventSource': 'daily_schedule',
              'scheduleExpression': '09:00',
            },
          },
        ),
      );
      final resBundle = await agentRepo.loadResources(createdId);
      expect(resBundle.skills.length, 1);
      expect(resBundle.skills.first.name, 'Code Audit');
      final trigs = await triggerStore.listForAgent(wsId, createdId);
      expect(trigs.length, 1);
      expect(trigs.first.name, 'Daily Audit');

      // 4. Update speech, playground_policy, workspace, and app settings
      await bridge.execute(
        const AnticToolCall(
          id: 'c6',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'speech',
            'action': 'update',
            'data': {'voiceEnabled': false, 'ttsSpeed': 1.25},
          },
        ),
      );
      expect((await speechRepo.getSettings(wsId)).ttsVolume, 0.0);
      expect((await speechRepo.getSettings(wsId)).ttsSpeed, 1.25);

      await bridge.execute(
        const AnticToolCall(
          id: 'c7',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'app',
            'action': 'update',
            'data': {
              'theme_mode': 'light',
              'profile_name': 'Youssef A.',
              'dark_palette_preset': 'Cobalt Steel',
              'light_palette': {'name': 'Custom Rose', 'primary': '#D946EF'},
            },
          },
        ),
      );
      expect(prefs.data['theme_mode'], 'light');
      expect(prefs.data['profile_name'], 'Youssef A.');
      expect(prefs.data['dark_palette_json'], contains('Cobalt Steel'));
      expect(prefs.data['light_palette_json'], contains('Custom Rose'));

      // 5. Studio view mode + per-agent voice override + workspace create/rename/delete
      await bridge.execute(
        const AnticToolCall(
          id: 'c8',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'studio',
            'action': 'update',
            'data': {'view_mode': 'graph', 'sidebar_dock': 'left'},
          },
        ),
      );
      expect(await agentRepo.readStudioPref(wsId, 'view_mode'), 'graph');

      final newWsRes = jsonDecode(
        await bridge.execute(
          const AnticToolCall(
            id: 'c9',
            name: 'antic_manage_settings',
            arguments: {
              'scope': 'workspace',
              'action': 'create',
              'data': {'name': 'Agent Created WS', 'description': 'Live test'},
            },
          ),
        ),
      ) as Map<String, dynamic>;
      final createdWsId = newWsRes['id'] as String;
      expect((await wsRepo.findById(createdWsId))?.name, 'Agent Created WS');

      await bridge.execute(
        AnticToolCall(
          id: 'c10',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'workspace',
            'action': 'delete',
            'target_id': createdWsId,
          },
        ),
      );
      expect(await wsRepo.findById(createdWsId), isNull);

      // 11. Duplicate agent, list/load templates, reset positions, export/import bundle
      final dupRaw = await bridge.execute(
        const AnticToolCall(
          id: 'c11',
          name: 'antic_manage_agents',
          arguments: {'action': 'duplicate', 'agent_id': 'Architect'},
        ),
      );
      final dup = jsonDecode(dupRaw) as Map<String, dynamic>;
      expect(dup['duplicated'], isTrue);
      expect(dup['name'], 'Architect (Copy)');

      final tplsRaw = await bridge.execute(
        const AnticToolCall(
          id: 'c12',
          name: 'antic_manage_agents',
          arguments: {'action': 'list_templates'},
        ),
      );
      final tpls = jsonDecode(tplsRaw) as List<dynamic>;
      expect(tpls.any((t) => (t as Map)['id'] == 'minimal_dual'), isTrue);

      final resetRaw = await bridge.execute(
        const AnticToolCall(
          id: 'c13',
          name: 'antic_manage_agents',
          arguments: {'action': 'reset_positions', 'view_mode': 'tree'},
        ),
      );
      expect((jsonDecode(resetRaw) as Map)['reset'], isTrue);

      final expRaw = await bridge.execute(
        const AnticToolCall(
          id: 'c14',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'workspace',
            'action': 'export_bundle',
            'data': {'include_bundle': true},
          },
        ),
      );
      final exp = jsonDecode(expRaw) as Map<String, dynamic>;
      expect(exp['exported'], isTrue);
      expect(exp['bundleJson'], isA<String>());

      final impRaw = await bridge.execute(
        AnticToolCall(
          id: 'c15',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'workspace',
            'action': 'import_bundle',
            'data': {
              'name': 'Cloned From Bundle',
              'bundle_json': exp['bundleJson'],
            },
          },
        ),
      );
      final imp = jsonDecode(impRaw) as Map<String, dynamic>;
      expect(imp['imported'], isTrue);
      expect((await wsRepo.findById(imp['id'] as String))?.name, 'Cloned From Bundle');

      final trigHistRaw = await bridge.execute(
        const AnticToolCall(
          id: 'c16',
          name: 'antic_manage_agent_capabilities',
          arguments: {
            'agent_id': 'Architect',
            'target': 'trigger',
            'action': 'history',
          },
        ),
      );
      expect(jsonDecode(trigHistRaw), isA<List<dynamic>>());

      expect(mutatedAreas, containsAll(['agents', 'agent_resources', 'speech', 'app_prefs', 'workspace']));
    },
  );

  test(
    'AnticSlashCommandExpander expands /skill-slug and /command tokens for the model while ignoring file paths',
    () {
      final skills = [
        const AgentSkill(
          id: 'sk-1',
          agentId: 'ag-1',
          name: 'UI UX Pro Max',
          description: 'Design intelligence',
          instructions: 'Audit contrast, hierarchy, and responsive breakpoints.',
          enabled: true,
        ),
      ];
      final expanded = AnticSlashCommandExpander.expandForModel(
        'Check /etc/hosts and apply /ui-ux-pro-max then /learn',
        skills: skills,
      );
      expect(expanded, contains('Active Skill "/ui-ux-pro-max"'));
      expect(expanded, contains('Audit contrast'));
      expect(expanded, contains('Active Action "/learn"'));
      expect(expanded, isNot(contains('Active Action "/etc"')));

      final withMention = AnticSlashCommandExpander.expandForModel(
        'Delegate research to @scout and email test@example.com',
        mentions: const [
          AnticChatMentionRef(
            slug: 'scout',
            kind: 'Agent',
            label: 'Scout',
            summary: 'Web research specialist',
          ),
        ],
      );
      expect(withMention, contains('Mentioned Agent "@scout" (Scout)'));
      expect(withMention, isNot(contains('"@example.com"')));

      final untouched = AnticSlashCommandExpander.expandForModel(
        'Read /usr/local/bin/antic cleanly',
        skills: skills,
      );
      expect(untouched, 'Read /usr/local/bin/antic cleanly');
    },
  );

  testWidgets(
    'AnticChatComposer opens Antigravity-style / skills & commands (no @ mentions), filters live, and inserts clean /slug tokens via Enter without premature send',
    (tester) async {
      final ctrl = AnticSlashTextEditingController(skillSlugs: {'deep-audit'});
      final focus = FocusNode();
      addTearDown(ctrl.dispose);
      addTearDown(focus.dispose);

      var sendCalls = 0;
      var ensuredAgentic = false;
      final commands = [
        ...buildAnticChatCommands(
          skills: const [
            (id: 'sk-1', name: 'Deep Audit', description: 'Audit code deeply'),
          ],
          onEnsureAgenticMode: () => ensuredAgentic = true,
        ),
        ...buildAnticMentionItems(const [
          AnticChatMentionRef(
            slug: 'scout',
            kind: 'Agent',
            label: 'Scout',
            summary: 'Research specialist',
          ),
        ]),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: AnticChatComposer(
                inputKey: const ValueKey('test-composer-input'),
                controller: ctrl,
                focusNode: focus,
                hintText: 'Ask anything…',
                onSend: () => sendCalls++,
                onAttach: () {},
                onAttachFolder: () {},
                onOpenWebContext: () {},
                onOpenMcpSetup: () {},
                commandItems: commands,
              ),
            ),
          ),
        ),
      );

      // Clicking `+` opens Antigravity-style Add Context popover (Files, Folder, Mentions, Actions, Web, MCP)
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('antic-add-context-menu')), findsOneWidget);
      expect(find.text('Add Context'), findsOneWidget);
      expect(find.text('Files'), findsOneWidget);
      expect(find.text('Folder'), findsOneWidget);
      expect(find.text('Mentions'), findsOneWidget);
      expect(find.text('Actions'), findsOneWidget);
      expect(find.text('Web'), findsOneWidget);
      expect(find.text('MCP'), findsOneWidget);

      // Clicking Actions inserts `/` and opens the slash popup with Skills + workflow Actions
      await tester.tap(find.byKey(const ValueKey('antic-add-context-actions')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('antic-slash-command-popup')), findsOneWidget);
      expect(find.text('deep-audit'), findsOneWidget);
      expect(find.text('learn'), findsOneWidget);
      expect(find.text('plan'), findsOneWidget);

      // Selecting skill inserts clean `/deep-audit ` (NOT `[Use Skill: ...]`)
      await tester.tap(find.byKey(const ValueKey('chat-cmd-skill-sk-1')));
      await tester.pumpAndSettle();
      expect(ctrl.text, '/deep-audit ');
      expect(sendCalls, 0);

      // Filter to `/lea` and press Enter -> inserts `/learn ` WITHOUT sending
      await tester.enterText(
        find.byKey(const ValueKey('test-composer-input')),
        '/lea',
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(sendCalls, 0);
      expect(ensuredAgentic, isTrue);
      expect(ctrl.text, '/learn ');
      expect(find.byKey(const ValueKey('antic-slash-command-popup')), findsNothing);

      // Typing `@sc` opens the real Workspace Mentions popup and inserts `@scout ` on Enter
      await tester.enterText(
        find.byKey(const ValueKey('test-composer-input')),
        'Ask @sc',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('antic-slash-command-popup')), findsOneWidget);
      expect(find.text('@scout'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(ctrl.text, 'Ask @scout ');
      expect(sendCalls, 0);
    },
  );

  test(
    'AnticChangeDiffEngine computes accurate LCS line stats, collapsible gaps, inline token spans, and plan extraction',
    () {
      final before = [
        for (var i = 1; i <= 15; i++) 'line $i unchanged',
        "arguments: {'agent_id': 'Researcher'}",
        for (var i = 17; i <= 30; i++) 'line $i unchanged',
      ].join('\n');
      final after = [
        for (var i = 1; i <= 15; i++) 'line $i unchanged',
        "arguments: {'agent_id': 'Architect'}",
        'added: true',
        for (var i = 17; i <= 30; i++) 'line $i unchanged',
      ].join('\n');

      final diff = AnticChangeDiffEngine.buildDiff(
        id: 'd-1',
        targetPath: 'antic/agents/Atlas.json',
        title: 'Atlas.json',
        kind: 'agent',
        beforeText: before,
        afterText: after,
      );
      expect(diff.addedLines, 2);
      expect(diff.removedLines, 1);

      final sections = AnticChangeDiffEngine.computeSections(before, after);
      expect(sections.whereType<AnticDiffCollapsedSection>().length, 2);
      expect(sections.whereType<AnticDiffHunkSection>().length, 1);

      final inline = AnticChangeDiffEngine.computeInlineChangeSpan(
        "arguments: {'agent_id': 'Researcher'}",
        "arguments: {'agent_id': 'Architect'}",
      );
      expect(
        "arguments: {'agent_id': 'Researcher'}".substring(
          inline.oldStart,
          inline.oldEnd,
        ),
        'Researcher',
      );
      expect(
        "arguments: {'agent_id': 'Architect'}".substring(
          inline.newStart,
          inline.newEnd,
        ),
        'Architect',
      );
    },
  );

  testWidgets(
    'AnticTurnActivityBlock renders Antigravity plan checklist + modified diff summary and opens dockable Antigravity Split Diff Viewer',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final diff = AnticChangeDiffEngine.buildDiff(
        id: 'diff-app',
        targetPath: 'antic/settings/app.json',
        title: 'app.json',
        kind: 'setting',
        beforeText: '{\n  "theme_mode": "dark",\n  "profile_name": "Youssef"\n}',
        afterText: '{\n  "theme_mode": "light",\n  "profile_name": "Youssef Live"\n}',
      );
      final records = [
        PlaygroundToolExecutionRecord(
          id: 'p1',
          toolName: 'update_plan',
          arguments: const {
            'steps': [
              {'title': 'Discover platform state', 'status': 'done'},
              {'title': 'Update app theme and profile', 'status': 'in_progress'},
            ],
          },
          status: ToolExecutionStatus.completed,
          timestamp: DateTime(2026),
        ),
        PlaygroundToolExecutionRecord(
          id: 'e1',
          toolName: 'antic_manage_settings',
          arguments: const {'scope': 'app', 'action': 'update'},
          status: ToolExecutionStatus.completed,
          durationMs: 120,
          timestamp: DateTime(2026),
          diff: diff,
        ),
      ];

      List<AnticChangeDiff>? openDiffs;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => AnticChatWithDockableDiff(
                activeDiffs: openDiffs,
                onCloseDiffs: () => setState(() => openDiffs = null),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AnticTurnActivityBlock(
                    records: records,
                    onOpenDiff: (d, {focusedDiffId}) =>
                        setState(() => openDiffs = d),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('antic-plan-checklist')), findsOneWidget);
      expect(find.text('Discover platform state'), findsOneWidget);
      expect(find.text('Update app theme and profile'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('antic-modified-changes-card')),
        findsOneWidget,
      );
      expect(find.text('1 change modified'), findsOneWidget);
      expect(find.text('+2'), findsWidgets);
      expect(find.text('-2'), findsWidgets);

      // Click "View changes" -> opens right-docked Antigravity Split Diff Viewer
      await tester.tap(find.byKey(const ValueKey('antic-open-diff-viewer')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.byKey(const ValueKey('antic-dockable-diff-viewer')),
        findsOneWidget,
      );
      expect(find.text('Changes'), findsOneWidget);
      expect(find.text('Split'), findsOneWidget);

      // Toggle Unified view and close
      await tester.tap(find.byKey(const ValueKey('antic-diff-mode-toggle')));
      await tester.pump();
      expect(find.text('Unified'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('antic-diff-close')));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('antic-dockable-diff-viewer')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'AnticKeyboardScrollScope virtualizes 200-item ListView.builder and reaches true bottom via End without loading all items into RAM',
    (tester) async {
      final ctrl = ScrollController();
      addTearDown(ctrl.dispose);
      final builtIndices = <int>{};

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnticGlobalKeyboardScroll(
              child: AnticKeyboardScrollScope(
                controller: ctrl,
                builder: (context, c) => ListView.builder(
                  controller: c,
                  scrollCacheExtent: const ScrollCacheExtent.pixels(200),
                  itemCount: 200,
                  itemBuilder: (context, idx) {
                    builtIndices.add(idx);
                    return SizedBox(
                      height: 60.0 + (idx % 5) * 20.0,
                      child: Text('Lazy Row $idx'),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially virtualized — MUST NOT have built all 200 items into RAM!
      expect(builtIndices.length, lessThan(40));
      expect(find.text('Lazy Row 199'), findsNothing);

      // Jump to true edge (same engine invoked by End / Ctrl+PgDn)
      final jumpFuture = AnticKeyboardScrollScope.jumpToTrueEdge(
        ctrl,
        bottom: true,
      );
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await jumpFuture;
      await tester.pumpAndSettle();

      expect(find.text('Lazy Row 199'), findsOneWidget);
      expect(
        (ctrl.position.pixels - ctrl.position.maxScrollExtent).abs(),
        lessThanOrEqualTo(2.0),
      );
    },
  );

  testWidgets(
    'AnticTurnActivityBlock renders chronological thinking phases interleaved with tools, and AnticChatWithDockableDiff preserves scroll offset across open/close/narrow widths',
    (tester) async {
      final records = [
        PlaygroundToolExecutionRecord(
          id: 'think-1',
          toolName: '_thinking_phase',
          arguments: const {'step': 1, 'elapsedSeconds': 7},
          status: ToolExecutionStatus.completed,
          output: 'Phase one reasoning before creating Scout.',
          timestamp: DateTime(2026),
        ),
        PlaygroundToolExecutionRecord(
          id: 'tool-1',
          toolName: 'antic_manage_agents',
          arguments: const {'action': 'create', 'name': 'Scout'},
          status: ToolExecutionStatus.completed,
          output: '{"created":true}',
          diff: const AnticChangeDiff(
            id: 'd1',
            targetPath: 'antic/agents/Scout.json',
            title: 'Scout.json',
            kind: 'agent',
            beforeText: '{}',
            afterText: '{"name":"Scout"}',
            addedLines: 1,
            removedLines: 1,
          ),
          timestamp: DateTime(2026),
        ),
        PlaygroundToolExecutionRecord(
          id: 'think-2',
          toolName: '_thinking_phase',
          arguments: const {'step': 2, 'elapsedSeconds': 5},
          status: ToolExecutionStatus.completed,
          output: 'Phase two reasoning before updating Brain.',
          timestamp: DateTime(2026),
        ),
      ];

      final scrollCtrl = ScrollController();
      addTearDown(scrollCtrl.dispose);
      List<AnticChangeDiff>? openDiffs;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setModal) => Scaffold(
              appBar: AppBar(
                actions: [
                  TextButton(
                    key: const ValueKey('open-diff-btn'),
                    onPressed: () => setModal(
                      () => openDiffs = [records[1].diff!],
                    ),
                    child: const Text('Open'),
                  ),
                ],
              ),
              body: SizedBox(
                width: 260, // Narrower than 300px: must NEVER throw clamp error!
                height: 400,
                child: AnticChatWithDockableDiff(
                  activeDiffs: openDiffs,
                  onCloseDiffs: () => setModal(() => openDiffs = null),
                  child: ListView(
                    controller: scrollCtrl,
                    children: [
                      AnticTurnActivityBlock(
                        records: records,
                        showPlanCard: false,
                        showChangesCard: false,
                      ),
                      for (var i = 0; i < 20; i++)
                        SizedBox(height: 50, child: Text('Row $i')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Completed work phase collapses cleanly into its 1-line Antigravity
      // summary; tapping expands the separate inner scrollable timeline holding
      // embedded `Thought for Xs` accordions interleaved with file/config rows.
      expect(
        find.byKey(const ValueKey('antic-work-phase-toggle')),
        findsOneWidget,
      );
      expect(find.text('Thought for 7s'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('antic-work-phase-toggle')));
      await tester.pumpAndSettle();

      expect(find.text('Thought for 7s'), findsOneWidget);
      expect(find.text('Thought for 5s'), findsOneWidget);

      // Scroll midway, open Changes, close Changes -> scroll offset preserved!
      scrollCtrl.jumpTo(320);
      await tester.pump();
      expect(scrollCtrl.offset, closeTo(320, 1.0));

      final offsetBeforeOpen = scrollCtrl.offset;
      await tester.tap(find.byKey(const ValueKey('open-diff-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('antic-dockable-diff-viewer')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('antic-diff-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('antic-dockable-diff-viewer')), findsNothing);
      expect(scrollCtrl.offset, closeTo(offsetBeforeOpen, 2.0));
    },
  );

  test(
    'AnticSlashCommandExpander covers ALL 10 built-in workflow actions, skills, and all 4 @mention categories cleanly',
    () {
      const expectedActions = [
        'learn',
        'plan',
        'goal',
        'schedule',
        'compact',
        'btw',
        'grill-me',
        'boost',
        'web',
        'history',
      ];
      for (final act in expectedActions) {
        final expanded = AnticSlashCommandExpander.expandForModel(
          '/$act handle this carefully',
        );
        expect(
          expanded,
          contains('[Active Action "/$act"]:'),
          reason: 'Action /$act must expand with its built-in directive',
        );
      }

      const mentions = [
        AnticChatMentionRef(
          slug: 'scout',
          kind: 'Agent',
          label: 'Scout',
          summary: 'Research specialist',
        ),
        AnticChatMentionRef(
          slug: 'qwen3-5-4b',
          kind: 'Model',
          label: 'qwen3.5:4b',
          summary: 'Local Ollama',
        ),
        AnticChatMentionRef(
          slug: 'security-policy',
          kind: 'Knowledge',
          label: 'Security Policy',
          summary: 'Rule 42',
        ),
        AnticChatMentionRef(
          slug: 'local-mcp',
          kind: 'MCP',
          label: 'Local MCP',
          summary: 'http://127.0.0.1:3001/mcp',
        ),
      ];
      final mExp = AnticSlashCommandExpander.expandForModel(
        'Ask @scout with @qwen3-5-4b using @security-policy and @local-mcp (ignore foo@bar.com)',
        mentions: mentions,
      );
      expect(mExp, contains('[Mentioned Agent "@scout" (Scout)]'));
      expect(mExp, contains('[Mentioned Model "@qwen3-5-4b" (qwen3.5:4b)]'));
      expect(mExp, contains('[Mentioned Knowledge "@security-policy" (Security Policy)]'));
      expect(mExp, contains('[Mentioned MCP "@local-mcp" (Local MCP)]'));
      expect(mExp, isNot(contains('"@bar.com"')));
    },
  );

  testWidgets(
    'AnticScrollLockTrap blocks parent scroll at inner bottom edge until mouse moves >= 6px',
    (tester) async {
      final parentCtrl = ScrollController();
      final innerCtrl = ScrollController();
      addTearDown(parentCtrl.dispose);
      addTearDown(innerCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              controller: parentCtrl,
              children: [
                SizedBox(
                  height: 120,
                  child: AnticScrollLockTrap(
                    controller: innerCtrl,
                    child: SingleChildScrollView(
                      key: const ValueKey('inner-scroll-box'),
                      controller: innerCtrl,
                      child: Column(
                        children: [
                          for (var i = 0; i < 15; i++)
                            SizedBox(height: 30, child: Text('Inner $i')),
                        ],
                      ),
                    ),
                  ),
                ),
                for (var i = 0; i < 30; i++)
                  SizedBox(height: 40, child: Text('Outer $i')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final center = tester.getCenter(find.byKey(const ValueKey('inner-scroll-box')));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: center);
      await tester.pump();

      // Scroll inner all the way to its bottom edge
      await tester.sendEventToBinding(
        PointerScrollEvent(position: center, scrollDelta: const Offset(0, 600)),
      );
      await tester.pump();
      expect(innerCtrl.offset, closeTo(innerCtrl.position.maxScrollExtent, 1.0));
      expect(parentCtrl.offset, 0.0);

      // Additional scroll at bottom WITHOUT moving mouse -> MUST stay locked (parent = 0.0)!
      await tester.sendEventToBinding(
        PointerScrollEvent(position: center, scrollDelta: const Offset(0, 200)),
      );
      await tester.pump();
      expect(parentCtrl.offset, 0.0);

      // Slightly move mouse (>= 14px) -> releases lock so next scroll bubbles to parent!
      final nudged = center + const Offset(18, 0);
      await mouse.moveTo(nudged);
      await tester.pump();
      await tester.sendEventToBinding(
        PointerScrollEvent(position: nudged, scrollDelta: const Offset(0, 120)),
      );
      await tester.pump();
      expect(parentCtrl.offset, greaterThan(0.0));
    },
  );

  test(
    'AnticPaletteColors.sanitized prevents solid electric-blue or low-contrast palettes from bricking Dark/Light UI',
    () {
      const brokenDark = AnticPaletteColors(
        name: 'Broken Neon',
        isDark: true,
        primary: Color(0xFF001CFF),
        accent: Color(0xFF001CFF),
        background: Color(0xFF001CFF),
        text: Color(0xFF001CFF),
      );
      final safeDark = brokenDark.sanitized();
      expect(HSLColor.fromColor(safeDark.background).lightness, lessThanOrEqualTo(0.16));
      expect(safeDark.text.computeLuminance(), greaterThanOrEqualTo(0.55));
      expect(safeDark.primary, isNot(equals(safeDark.background)));

      const brokenLight = AnticPaletteColors(
        name: 'Broken Light',
        isDark: false,
        primary: Color(0xFF000000),
        accent: Color(0xFFFFFFFF),
        background: Color(0xFF001CFF),
        text: Color(0xFFFFFFFF),
      );
      final safeLight = brokenLight.sanitized();
      expect(HSLColor.fromColor(safeLight.background).lightness, greaterThanOrEqualTo(0.86));
      expect(safeLight.text.computeLuminance(), lessThanOrEqualTo(0.18));
    },
  );

  test(
    'ChatGPT-style Autonomous Voice Session waits through pauses without interrupting user, commits on silence, and stops assistant TTS immediately on barge-in',
    () async {
      final fakeGateway = _VoiceSessionFakeGateway();
      final fakePlayer = _VoiceSessionFakePlayer();
      final fakeSpeechRepo = _MemSpeechRepo();
      await fakeSpeechRepo.saveConnection(
        const SpeechProviderConnection(
          id: 'voxcpm2-ws-voice-test',
          workspaceId: 'ws-voice-test',
          kind: SpeechProviderKind.voxcpm2,
          name: 'VoxCPM2',
          endpointUrl: 'http://127.0.0.1:18432',
          enabled: true,
          isConnected: true,
        ),
      );
      final container = ProviderContainer(
        overrides: [
          speechRepositoryProvider.overrideWithValue(fakeSpeechRepo),
          workspaceSpeechGatewayProvider.overrideWithValue(fakeGateway),
          speechAudioPlayerProvider.overrideWithValue(fakePlayer),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(
        workspaceSpeechControllerProvider('ws-voice-test').notifier,
      );
      for (var i = 0; i < 20; i++) {
        if (!container.read(workspaceSpeechControllerProvider('ws-voice-test')).isLoading) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final committed = <String>[];
      await ctrl.startVoiceSession(
        targetKey: 'playground',
        silenceCommitDelay: const Duration(milliseconds: 120),
        startLiveMic: false,
        onUtterance: (u) async => committed.add(u),
      );
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-test')).voiceSessionPhase,
        VoiceSessionPhase.listening,
      );

      // Continuous speech chunks arrive every 60ms -> MUST NOT interrupt mid-sentence!
      ctrl.debugSimulateVoiceSpeech('Hey there', isFinal: false);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      ctrl.debugSimulateVoiceSpeech('Hey there, how are you', isFinal: false);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      ctrl.debugSimulateVoiceSpeech('Hey there, how are you doing today?', isFinal: true);
      expect(committed, isEmpty);

      // Wait for silence window (>120ms) -> commits cleanly & moves to thinking!
      await Future<void>.delayed(const Duration(milliseconds: 220));
      expect(committed, ['Hey there, how are you doing today?']);
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-test')).voiceSessionPhase,
        VoiceSessionPhase.thinking,
      );

      // Assistant replies -> enters speaking phase & speaks sanitized text (no <think>)
      await ctrl.notifyVoiceAssistantTurnComplete(
        targetKey: 'playground',
        messageId: 'm1',
        text: '<think>hidden thought</think>I am doing great, thanks!',
      );
      expect(fakeGateway.spokenTexts.last, 'I am doing great, thanks!');
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-test')).voiceSessionPhase,
        VoiceSessionPhase.speaking,
      );

      // Barge-in: user starts talking while assistant is speaking -> stops TTS immediately
      // and captures the user's interrupting words!
      ctrl.debugClearTtsEchoGuard();
      ctrl.debugSimulateVoiceSpeech('Wait actually stop and check my files', isFinal: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fakePlayer.stopCalls, greaterThanOrEqualTo(1));
      final st = container.read(workspaceSpeechControllerProvider('ws-voice-test'));
      expect(st.voiceSessionPhase, VoiceSessionPhase.listening);
      expect(st.liveTranscript, 'Wait actually stop and check my files');

      // Silence after barge-in commits the interrupting turn autonomously!
      await Future<void>.delayed(const Duration(milliseconds: 220));
      expect(committed.last, 'Wait actually stop and check my files');

      // Mid-thinking interruption: speaking while the assistant is thinking
      // immediately fires onInterrupt, switches back to listening, preserves
      // interrupting words, and ignores stale completion from the cancelled turn!
      var interruptCalls = 0;
      await ctrl.startVoiceSession(
        targetKey: 'agent:atlas',
        silenceCommitDelay: const Duration(milliseconds: 140),
        startLiveMic: false,
        onInterrupt: () => interruptCalls++,
        onUtterance: (u) async => committed.add(u),
      );
      ctrl.debugSimulateVoiceSpeech('First long request', isFinal: true);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-test')).voiceSessionPhase,
        VoiceSessionPhase.thinking,
      );

      ctrl.debugClearThinkingGuard();
      ctrl.debugSimulateVoiceSpeech('Never mind do this instead', isFinal: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(interruptCalls, 1);
      final midSt = container.read(workspaceSpeechControllerProvider('ws-voice-test'));
      expect(midSt.voiceSessionPhase, VoiceSessionPhase.listening);
      expect(midSt.liveTranscript, 'Never mind do this instead');

      // Stale completion from the cancelled turn must NOT hijack listening!
      await ctrl.notifyVoiceAssistantTurnComplete(
        targetKey: 'agent:atlas',
        messageId: 'cancelled-turn-msg',
        text: 'Stale reply from cancelled turn',
      );
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-test')).voiceSessionPhase,
        VoiceSessionPhase.listening,
      );

      // Silence after mid-thinking interruption commits the new utterance cleanly!
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(committed.last, 'Never mind do this instead');

      // Mute & End cleanly
      await ctrl.toggleVoiceSessionMute();
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-test')).voiceSessionMuted,
        isTrue,
      );
      await ctrl.stopVoiceSession();
      expect(
        container.read(workspaceSpeechControllerProvider('ws-voice-test')).voiceSessionPhase,
        VoiceSessionPhase.off,
      );
    },
  );

  test(
    'decodeSttUtf8Base64 preserves French/Arabic Unicode with zero replacement diamonds and MultilingualSttArbiter auto-detects languages',
    () async {
      const french = 'résidence française dans un marché très bien';
      const arabic = 'إدارة الوكلاء والنماذج';
      expect(
        decodeSttUtf8Base64(base64Encode(utf8.encode(french))),
        french,
      );
      expect(
        decodeSttUtf8Base64(base64Encode(utf8.encode(arabic))),
        arabic,
      );
      expect(
        decodeSttUtf8Base64(base64Encode(utf8.encode(french))).contains('\uFFFD'),
        isFalse,
      );

      final winners = <SttCandidate>[];
      final arbiter = MultilingualSttArbiter(
        activeRecognizerCount: 4,
        preferredLangs: const {'en-US', 'fr-FR'},
        competitionWindow: const Duration(milliseconds: 60),
        onPartial: (_) {},
        onFinal: winners.add,
      );

      // Utterance 1: English spoken -> en-US beats fr-FR/es-ES/zh-CN hallucinations
      arbiter.addFinal(const SttCandidate(
        lang: 'fr-FR',
        text: 'encore un an dans une ambiance',
        confidence: 0.036,
        wordConfidence: 0.040,
      ));
      arbiter.addFinal(const SttCandidate(
        lang: 'en-US',
        text: 'Hello Atlas please check the workspace settings',
        confidence: 0.286,
        wordConfidence: 0.320,
      ));
      arbiter.addFinal(const SttCandidate(
        lang: 'es-ES',
        text: 'sabanés frisch acto',
        confidence: 0.132,
        wordConfidence: 0.141,
      ));
      arbiter.addFinal(const SttCandidate(
        lang: 'zh-CN',
        text: '测试噪音',
        confidence: 0.031,
        wordConfidence: 0.047,
      ));

      expect(winners.length, 1);
      expect(winners.first.lang, 'en-US');
      expect(winners.first.text, 'Hello Atlas please check the workspace settings');

      // Utterance 2: User switches mid-conversation to French -> fr-FR wins cleanly
      arbiter.addFinal(const SttCandidate(
        lang: 'en-US',
        text: 'The Wilshire a tacit attitude',
        confidence: 0.045,
        wordConfidence: 0.066,
      ));
      arbiter.addFinal(const SttCandidate(
        lang: 'es-ES',
        text: 'Tubos una clase',
        confidence: 0.200,
        wordConfidence: 0.180,
      ));
      arbiter.addFinal(const SttCandidate(
        lang: 'fr-FR',
        text: french,
        confidence: 0.245,
        wordConfidence: 0.210,
      ));
      arbiter.addFinal(const SttCandidate(
        lang: 'zh-CN',
        text: '噪音',
        confidence: 0.013,
        wordConfidence: 0.011,
      ));

      expect(winners.length, 2);
      expect(winners.last.lang, 'fr-FR');
      expect(winners.last.text, french);

      // Background noise below threshold is rejected (never emits garbage)
      arbiter.addFinal(const SttCandidate(
        lang: 'fr-FR',
        text: 'hmm',
        confidence: 0.02,
        wordConfidence: 0.02,
      ));
      arbiter.flush();
      expect(winners.length, 2);
      arbiter.dispose();
    },
  );

  testWidgets(
    'AnticLiveVoiceDock renders ChatGPT Voice Orb + Type pill + Mute + End controls cleanly',
    (tester) async {
      final typeCtrl = TextEditingController();
      addTearDown(typeCtrl.dispose);
      var muted = false;
      var ended = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (ctx, setModal) => AnticLiveVoiceDock(
                  phase: muted ? VoiceSessionPhase.muted : VoiceSessionPhase.listening,
                  muted: muted,
                  liveTranscript: 'Hello ANTIC',
                  audioLevels: const [0.1, 0.3, 0.5],
                  controller: typeCtrl,
                  onToggleMute: () => setModal(() => muted = !muted),
                  onEndSession: () => ended = true,
                  onSendTyped: () {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('antic-voice-orb')), findsOneWidget);
      expect(find.text('Hello ANTIC'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('voice-session-mute')));
      await tester.pump();
      expect(muted, isTrue);
      await tester.tap(find.byKey(const ValueKey('voice-session-end')));
      await tester.pump();
      expect(ended, isTrue);
    },
  );

  test(
    'OpenAI Responses, Gemini Image, and OpenRouter LLM templates natively enable, stream, and parse inline generated images',
    () {
      const tinyPngB64 =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

      // 1. OpenAI Responses API (ChatGPT gpt-4o / gpt-5): attaches built-in image_generation tool
      const openaiTpl = OpenAiResponsesTemplate();
      const openaiConn = ProviderConnection(
        id: 'p-openai',
        workspaceId: 'ws-1',
        kind: ProviderKind.openai,
        name: 'OpenAI',
        endpointUrl: 'https://api.openai.com/v1',
        apiKey: 'sk-test',
      );
      final req = AnticInteractionRequest(
        modelIdentifier: 'gpt-4o',
        messages: [AnticInteractionMessage.human('Draw a glowing emerald orb')],
        stream: true,
      );
      final prepared = openaiTpl.buildRequest(req, openaiConn);
      final tools = (prepared.body['tools'] as List<dynamic>? ?? const []);
      expect(
        tools.any((t) => t is Map && t['type'] == 'image_generation'),
        isTrue,
      );

      // Stream lifecycle: in_progress -> partial_image -> output_item.done
      final evStart = openaiTpl.parseStreamLine(
        'data: {"type":"response.image_generation_call.in_progress"}',
      );
      expect(evStart.single.type, AnticStreamEventType.mediaGenerating);

      final evPartial = openaiTpl.parseStreamLine(
        'data: {"type":"response.image_generation_call.partial_image","partial_image_b64":"$tinyPngB64"}',
      );
      expect(evPartial.single.type, AnticStreamEventType.mediaGenerating);
      expect(evPartial.single.mediaImage?.base64Data, tinyPngB64);

      final evDone = openaiTpl.parseStreamLine(
        'data: {"type":"response.output_item.done","item":{"type":"image_generation_call","result":"$tinyPngB64","revised_prompt":"A glowing emerald orb"}}',
      );
      expect(evDone.single.type, AnticStreamEventType.mediaGenerated);
      expect(evDone.single.mediaImage?.base64Data, tinyPngB64);
      expect(evDone.single.mediaImage?.revisedPrompt, 'A glowing emerald orb');

      // 2. Gemini native image model: sets responseModalities: [TEXT, IMAGE] & parses inlineData
      const geminiTpl = GeminiGenerateContentTemplate();
      const geminiConn = ProviderConnection(
        id: 'p-gem',
        workspaceId: 'ws-1',
        kind: ProviderKind.googleGemini,
        name: 'Gemini',
        endpointUrl: 'https://generativelanguage.googleapis.com/v1beta',
        apiKey: 'gem-key',
      );
      final gemPrep = geminiTpl.buildRequest(
        AnticInteractionRequest(
          modelIdentifier: 'gemini-2.5-flash-image',
          messages: [AnticInteractionMessage.human('Generate a sunrise')],
        ),
        geminiConn,
      );
      expect(
        (gemPrep.body['generationConfig'] as Map)['responseModalities'],
        ['TEXT', 'IMAGE'],
      );
      final gemRes = geminiTpl.parseResponse({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Here is your sunrise:'},
                {
                  'inlineData': {
                    'mimeType': 'image/png',
                    'data': tinyPngB64,
                  },
                },
              ],
            },
          },
        ],
      });
      expect(gemRes.text, 'Here is your sunrise:');
      expect(gemRes.generatedImages.length, 1);
      expect(gemRes.generatedImages.single.base64Data, tinyPngB64);

      // 3. OpenRouter / OpenAI-compatible multimodal response (`message.images[]`)
      const compatTpl = OpenAiCompatibleTemplate();
      final compatRes = compatTpl.parseResponse({
        'choices': [
          {
            'message': {
              'content': 'Generated image ready.',
              'images': [
                {
                  'type': 'image_url',
                  'image_url': {'url': 'data:image/png;base64,$tinyPngB64'},
                },
              ],
            },
          },
        ],
      });
      expect(compatRes.generatedImages.length, 1);
      expect(compatRes.generatedImages.single.base64Data, tinyPngB64);

      // 4. Markdown persistence helper & TTS speech sanitizer strip antic-media blocks cleanly
      final persisted = AnticGeneratedImage.appendBlocks(
        'Here is your image:',
        gemRes.generatedImages,
      );
      expect(persisted, contains('```antic-media'));
      expect(
        WorkspaceSpeechController.sanitizeForSpeech(persisted),
        'Here is your image:',
      );
    },
  );

  testWidgets(
    'AnticMediaGenerationCard shimmer box and RichMessageRenderer antic-media inline image card render cleanly',
    (tester) async {
      const tinyPngB64 =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
      final md = AnticGeneratedImage.appendBlocks(
        'Done! Here is your artwork:',
        const [
          AnticGeneratedImage(
            base64Data: tinyPngB64,
            mimeType: 'image/png',
            revisedPrompt: 'Glowing emerald orb on obsidian canvas',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AnticMediaGenerationCard(
                    statusText: 'Generating image…',
                    partialBase64: tinyPngB64,
                  ),
                  const SizedBox(height: 12),
                  RichMessageRenderer(content: md),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.byKey(const ValueKey('media-generation-loading-canvas')),
        findsOneWidget,
      );
      expect(find.text('Generating image…'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('antic-inline-generated-image')),
        findsOneWidget,
      );
      expect(
        find.text('Glowing emerald orb on obsidian canvas'),
        findsOneWidget,
      );
    },
  );

  test(
    'Full-surface ANTIC tool matrix: workspace CRUD + bundle export/import, app settings JSON export/import, host server/tunnel/permanent-URL/tray/token, ALL 11 runtime commands, speech discover/play/mic, ALL 5 cloud + local model acquisitions, and child agent auto-parenting',
    () async {
      final agentRepo = _MemAgentRepo();
      final modelRepo = _MemModelRepo();
      final speechRepo = _MemSpeechRepo();
      final wsRepo = _MemWorkspaceRepo();
      final prefs = _MemPrefs();
      final triggerStore = AgentTriggerStore(agentRepo);
      const wsId = 'ws-full-matrix';

      await wsRepo.save(
        Workspace(
          id: wsId,
          name: 'Matrix WS',
          description: 'Initial',
          deployment: DeploymentType.local,
          location: r'C:\MatrixWS',
          status: ConnectionStatus.ready,
          createdAt: DateTime.utc(2026, 1, 1),
          lastUsedAt: DateTime.utc(2026, 1, 1),
        ),
      );
      await agentRepo.saveAgent(
        AgentEntity(
          id: 'agent-root',
          workspaceId: wsId,
          name: 'Atlas',
          iconKey: 'sparkles',
          type: AgentType.rootOrchestrator,
          status: AgentStatus.idle,
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      );

      final fakeTts = _VoiceSessionFakeTts();
      final fakeRuntime = _FakeManagedRuntimeManager(prefs);
      final fakeHost = _FakeLocalHostController();
      final container = ProviderContainer(
        overrides: [
          speechRepositoryProvider.overrideWithValue(speechRepo),
          ttsServiceProvider.overrideWithValue(fakeTts),
          agentRepositoryProvider.overrideWithValue(agentRepo),
          workspaceSpeechGatewayProvider.overrideWithValue(
            _FakeVoiceDiscoveryGateway(fakeTts),
          ),
          localHostControllerProvider.overrideWith(() => fakeHost),
        ],
      );
      addTearDown(container.dispose);

      container.read(localHostControllerProvider);
      final speechCtrl =
          container.read(workspaceSpeechControllerProvider(wsId).notifier);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final bridge = AnticPlatformToolBridge(
        workspaceId: wsId,
        activeAgentId: 'agent-root',
        agentRepo: agentRepo,
        modelRepo: modelRepo,
        speechRepo: speechRepo,
        workspaceRepo: wsRepo,
        prefsStore: prefs,
        triggerStore: triggerStore,
        speechController: speechCtrl,
        runtimeManager: fakeRuntime,
        localHostController: fakeHost,
      );

      // 1. Workspaces: create, export_bundle, delete
      final createdWs = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'ws-create',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'workspace',
          'action': 'create',
          'data': {'name': 'Edge Agent WS', 'description': 'Created by Atlas'},
        },
      ))) as Map<String, dynamic>;
      final createdWsId = createdWs['id'].toString();
      expect(createdWs['created'], isTrue);

      final exportedBundle = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'ws-exp',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'workspace',
          'action': 'export_bundle',
          'data': {'include_bundle': true},
        },
      ))) as Map<String, dynamic>;
      expect(exportedBundle['exported'], isTrue);
      expect(exportedBundle['bundleJson'], isA<String>());

      final importedBundle = jsonDecode(await bridge.execute(AnticToolCall(
        id: 'ws-imp',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'workspace',
          'action': 'import_bundle',
          'data': {
            'name': 'Restored Bundle WS',
            'bundle_json': exportedBundle['bundleJson'],
          },
        },
      ))) as Map<String, dynamic>;
      expect(importedBundle['imported'], isTrue);
      final importedWsId = importedBundle['id'].toString();
      expect(await wsRepo.findById(importedWsId), isNotNull);

      await bridge.execute(AnticToolCall(
        id: 'ws-del',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'workspace',
          'action': 'delete',
          'target_id': createdWsId,
        },
      ));
      expect(await wsRepo.findById(createdWsId), isNull);

      // 2. Global App Settings: Light mode string normalization + export_settings -> import_settings round-trip
      await bridge.execute(const AnticToolCall(
        id: 'app-light',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'app',
          'action': 'update',
          'data': {
            'profile_name': 'Youssef Matrix',
            'theme_mode': 'Light mode',
            'light_palette_preset': 'Cobalt Day',
          },
        },
      ));
      expect(prefs.data['theme_mode'], 'light');
      expect(prefs.data['profile_name'], 'Youssef Matrix');

      final exportedApp = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'app-exp',
        name: 'antic_manage_settings',
        arguments: {'scope': 'app', 'action': 'export_settings'},
      ))) as Map<String, dynamic>;
      await bridge.execute(const AnticToolCall(
        id: 'app-mut',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'app',
          'action': 'update',
          'data': {'profile_name': 'Temp', 'theme_mode': 'dark'},
        },
      ));
      expect(prefs.data['theme_mode'], 'dark');
      await bridge.execute(AnticToolCall(
        id: 'app-imp',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'app',
          'action': 'import_settings',
          'data': {'settingsJson': jsonEncode(exportedApp['settings'])},
        },
      ));
      expect(prefs.data['theme_mode'], 'light');
      expect(prefs.data['profile_name'], 'Youssef Matrix');

      // 3. Host Server / Expose to Internet / Permanent URL / System Tray / Rotate Token
      for (final call in const [
        AnticToolCall(
          id: 'h1',
          name: 'antic_manage_settings',
          arguments: {'scope': 'host_server', 'action': 'start_server', 'data': {'port': 8499}},
        ),
        AnticToolCall(
          id: 'h2',
          name: 'antic_manage_settings',
          arguments: {'scope': 'host_server', 'action': 'start_tunnel'},
        ),
        AnticToolCall(
          id: 'h3',
          name: 'antic_manage_settings',
          arguments: {'scope': 'host_server', 'action': 'set_minimize_to_tray', 'data': {'enabled': true}},
        ),
        AnticToolCall(
          id: 'h4',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'host_server',
            'action': 'save_permanent_tunnel',
            'data': {'tunnelToken': 'cf-tok-123', 'publicUrl': 'https://antic.example.dev'},
          },
        ),
        AnticToolCall(
          id: 'h5',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'host_server',
            'action': 'setup_named_tunnel',
            'data': {'hostname': 'studio.example.dev'},
          },
        ),
        AnticToolCall(
          id: 'h6',
          name: 'antic_manage_settings',
          arguments: {'scope': 'host_server', 'action': 'rotate_token'},
        ),
        AnticToolCall(
          id: 'h7',
          name: 'antic_manage_settings',
          arguments: {'scope': 'host_server', 'action': 'clear_permanent_tunnel'},
        ),
        AnticToolCall(
          id: 'h8',
          name: 'antic_manage_settings',
          arguments: {'scope': 'host_server', 'action': 'stop_tunnel'},
        ),
        AnticToolCall(
          id: 'h9',
          name: 'antic_manage_settings',
          arguments: {'scope': 'host_server', 'action': 'stop_server'},
        ),
      ]) {
        await bridge.execute(call);
      }
      expect(
        fakeHost.invoked,
        containsAll([
          'startLocalServer:8499',
          'startCloudflareTunnel',
          'setMinimizeToTray:true',
          'savePermanentTunnelConfig:https://antic.example.dev',
          'setupNamedTunnelForHostname:studio.example.dev',
          'rotateAccessToken',
          'clearPermanentTunnelConfig',
          'stopCloudflareTunnel',
          'stopLocalServer',
        ]),
      );

      // 4. Managed Runtime: ALL 11 commands via direct aliases + runtime_status
      for (final call in const [
        AnticToolCall(
          id: 'r1',
          name: 'antic_manage_models_and_runtime',
          arguments: {'action': 'runtime_status'},
        ),
        AnticToolCall(
          id: 'r2',
          name: 'antic_manage_models_and_runtime',
          arguments: {'action': 'check_updates'},
        ),
        AnticToolCall(
          id: 'r3',
          name: 'antic_manage_models_and_runtime',
          arguments: {'action': 'install_runtime'},
        ),
        AnticToolCall(
          id: 'r4',
          name: 'antic_manage_models_and_runtime',
          arguments: {'action': 'start_runtime'},
        ),
        AnticToolCall(
          id: 'r5',
          name: 'antic_manage_models_and_runtime',
          arguments: {'action': 'upgrade_packages'},
        ),
        AnticToolCall(
          id: 'r6',
          name: 'antic_manage_models_and_runtime',
          arguments: {
            'action': 'set_version_prefs',
            'data': {'autoUpdate': false, 'diffusersVersion': '0.32.0'},
          },
        ),
        AnticToolCall(
          id: 'r7',
          name: 'antic_manage_models_and_runtime',
          arguments: {
            'action': 'set_hardware_scale',
            'data': {'cpuThreads': 6, 'gpuEnabled': true},
          },
        ),
        AnticToolCall(
          id: 'r8',
          name: 'antic_manage_models_and_runtime',
          arguments: {
            'action': 'connect_remote',
            'data': {'url': 'http://10.0.0.5:8765', 'apiKey': 'gpu-secret'},
          },
        ),
        AnticToolCall(
          id: 'r9',
          name: 'antic_manage_models_and_runtime',
          arguments: {'action': 'disconnect_remote'},
        ),
        AnticToolCall(
          id: 'r10',
          name: 'antic_manage_models_and_runtime',
          arguments: {'action': 'repair'},
        ),
        AnticToolCall(
          id: 'r11',
          name: 'antic_manage_models_and_runtime',
          arguments: {'action': 'stop_runtime'},
        ),
        AnticToolCall(
          id: 'r12',
          name: 'antic_manage_models_and_runtime',
          arguments: {'action': 'uninstall'},
        ),
      ]) {
        await bridge.execute(call);
      }
      expect(
        fakeRuntime.invoked,
        containsAll([
          'checkForUpdates',
          'installOrReuse',
          'start',
          'upgradePackages',
          'setVersionPreferences',
          'setHardwareScale',
          'connectRemoteGpuWorker:http://10.0.0.5:8765',
          'disconnectRemoteGpuWorker',
          'repair',
          'stop',
          'uninstall',
        ]),
      );

      // 5. Voice & Speech: add provider, test/discover voices, update mic/TTS/STT, play test back, delete
      final savedSp = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'sp1',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'speech',
          'action': 'save_connection',
          'data': {
            'name': 'OS Native Test',
            'kind': 'os_native',
            'endpointUrl': 'native://system-speech',
          },
        },
      ))) as Map<String, dynamic>;
      final spConnId = savedSp['id'].toString();
      final disc = jsonDecode(await bridge.execute(AnticToolCall(
        id: 'sp2',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'speech',
          'action': 'test_connection',
          'target_id': spConnId,
        },
      ))) as Map<String, dynamic>;
      expect(disc['ok'], isTrue);
      expect(disc['voicesCount'], 2);
      expect((disc['sampleVoices'] as List), isNotEmpty);

      await bridge.execute(AnticToolCall(
        id: 'sp3',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'speech',
          'action': 'update',
          'data': {
            'defaultTtsConnectionId': spConnId,
            'ttsVoiceId': 'Microsoft Zira Desktop',
            'ttsSpeed': 1.25,
            'sttMicrophoneId': '0',
            'sttAutoDetect': true,
            'autoSpeakResponses': true,
          },
        },
      ));
      final spNow = await speechRepo.getSettings(wsId);
      expect(spNow.ttsVoiceId, 'Microsoft Zira Desktop');
      expect(spNow.sttMicrophoneId, '0');
      expect(spNow.sttAutoDetect, isTrue);

      await bridge.execute(const AnticToolCall(
        id: 'sp4',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'speech',
          'action': 'speak',
          'data': {'text': 'Testing ANTIC voice playback'},
        },
      ));
      expect(fakeTts.spokenTexts, contains('Testing ANTIC voice playback'));

      await bridge.execute(AnticToolCall(
        id: 'sp5',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'speech',
          'action': 'delete_connection',
          'target_id': spConnId,
        },
      ));

      // 6. Model Acquisition across ALL 5 cloud provider kinds + local import!
      for (final p in const [
        ('OpenAI Cloud', 'openai', 'https://api.openai.com/v1', 'gpt-4o'),
        ('Anthropic Cloud', 'anthropic', 'https://api.anthropic.com/v1', 'claude-sonnet-4-5'),
        ('Google Gemini', 'googleGemini', 'https://generativelanguage.googleapis.com/v1beta', 'gemini-2.5-flash'),
        ('OpenAI Compat', 'openaiCompatible', 'http://127.0.0.1:1234/v1', 'deepseek-r1'),
        ('Custom API', 'customEndpoint', 'http://127.0.0.1:9000/v1', 'my-custom-llm'),
      ]) {
        final savedProv = jsonDecode(await bridge.execute(AnticToolCall(
          id: 'prov-${p.$2}',
          name: 'antic_manage_models_and_runtime',
          arguments: {
            'action': 'save_provider',
            'data': {
              'name': p.$1,
              'kind': p.$2,
              'endpointUrl': p.$3,
              'apiKey': 'test-key-${p.$2}',
            },
          },
        ))) as Map<String, dynamic>;
        final provId = savedProv['providerId'].toString();
        await bridge.execute(AnticToolCall(
          id: 'acq-${p.$2}',
          name: 'antic_manage_models_and_runtime',
          arguments: {
            'action': 'acquire_model',
            'data': {
              'name': p.$4,
              'modelIdentifier': p.$4,
              'source': 'provider_api',
              'category': 'remote_api',
              'providerConnectionId': provId,
            },
          },
        ));
      }
      await bridge.execute(const AnticToolCall(
        id: 'acq-local',
        name: 'antic_manage_models_and_runtime',
        arguments: {
          'action': 'acquire_model',
          'data': {
            'name': 'Local GGUF Model',
            'modelIdentifier': 'local-gguf-q4',
            'source': 'local_import',
            'localPath': r'C:\Models\local.gguf',
            'category': 'local_artifact',
          },
        },
      ));
      final allProvs = await modelRepo.listProviders(wsId);
      final allMods = await modelRepo.listModels(wsId);
      expect(allProvs.length, 5);
      expect(allMods.length, 6);

      // 7. Child Agent Auto-Parenting + Connect + Copy + Delete
      final childRes = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'ag-child',
        name: 'antic_manage_agents',
        arguments: {
          'action': 'create',
          'name': 'Scout',
          'description': 'Web researcher',
        },
      ))) as Map<String, dynamic>;
      expect(childRes['agent']['parentId'], 'agent-root');
      expect(childRes['hierarchyLinkCreated'], isTrue);
      final scoutId = childRes['agent']['id'].toString();

      final dupRes = jsonDecode(await bridge.execute(AnticToolCall(
        id: 'ag-dup',
        name: 'antic_manage_agents',
        arguments: {'action': 'duplicate', 'agent_id': scoutId},
      ))) as Map<String, dynamic>;
      final dupId = dupRes['agentId'].toString();

      await bridge.execute(AnticToolCall(
        id: 'ag-conn',
        name: 'antic_manage_agents',
        arguments: {
          'action': 'connect',
          'source_agent_id': scoutId,
          'target_agent_id': dupId,
          'relationship_type': 'delegation',
        },
      ));
      expect((await agentRepo.listRelationships(wsId)).length, 1);

      await bridge.execute(AnticToolCall(
        id: 'ag-del',
        name: 'antic_manage_agents',
        arguments: {'action': 'delete', 'agent_id': dupId},
      ));
      expect(await agentRepo.findById(dupId), isNull);

      // 8. Plan checklist execution ordering prevents zebra/vitiligo interleaving
      final orderedPlan = AnticChangeDiffEngine.extractLatestPlan([
        PlaygroundToolExecutionRecord(
          id: 'pl-1',
          toolName: 'update_plan',
          arguments: const {
            'steps': [
              {'title': 'Switch Studio view to Graph', 'status': 'in_progress'},
              {'title': 'Update Soul profile', 'status': 'done'},
              {'title': 'Revoke Temp PAT token', 'status': 'done'},
              {'title': 'Final verification', 'status': 'pending'},
            ],
          },
          status: ToolExecutionStatus.completed,
          timestamp: DateTime(2026),
        ),
      ]);
      expect(
        orderedPlan.map((s) => s.status).toList(),
        ['done', 'done', 'in_progress', 'pending'],
      );

      // 9. Explicit Brain / model switching resolves Model Hub entries cleanly (camelCase & snake_case)
      //    and enforces EXPLICIT-ONLY Brain rule in system prompt & tool schema (never implicit).
      await modelRepo.saveProvider(
        const ProviderConnection(
          id: 'prov-brain-test',
          workspaceId: wsId,
          kind: ProviderKind.ollama,
          name: 'Local Ollama',
          endpointUrl: 'http://127.0.0.1:11434',
          isConnected: true,
        ),
      );
      await modelRepo.saveModel(
        WorkspaceModel(
          id: 'mod-qwen-05b',
          workspaceId: wsId,
          name: 'Qwen2.5-0.5B-Instruct',
          modelIdentifier: 'qwen2.5:0.5b',
          category: ModelCategory.localArtifact,
          source: ModelAcquisitionSource.ollamaLibrary,
          format: ModelFormat.gguf,
          providerConnectionId: 'prov-brain-test',
          inferenceStatus: InferenceConfigStatus.ready,
          createdAt: DateTime(2026),
        ),
      );
      await bridge.execute(const AnticToolCall(
        id: 'brain-explicit-switch',
        name: 'antic_manage_agents',
        arguments: {
          'action': 'update',
          'agent_id': 'agent-root',
          'brain': {
            'model_name': 'Qwen2.5-0.5B-Instruct',
            'reasoning_mode': 'High',
            'top_p': 0.82,
            'max_tokens': 3072,
          },
        },
      ));
      final updatedBrain = (await agentRepo.loadResources('agent-root')).brain;
      expect(updatedBrain.primaryModelId, 'mod-qwen-05b');
      expect(updatedBrain.modelName, 'Qwen2.5-0.5B-Instruct');
      expect(updatedBrain.provider, 'Local Ollama');
      expect(updatedBrain.isLocalModel, isTrue);
      expect(updatedBrain.reasoningMode, 'High');
      expect(updatedBrain.topP, closeTo(0.82, 0.001));
      expect(updatedBrain.maxTokens, 3072);

      // Playground conversation explicit model switch by model name
      await modelRepo.savePlaygroundConversation(
        ModelPlaygroundConversation(
          id: 'pg-conv-brain',
          workspaceId: wsId,
          modelId: 'old-model-id',
          title: 'Brain Switch Chat',
          updatedAt: DateTime(2026),
        ),
      );
      await bridge.execute(const AnticToolCall(
        id: 'pg-model-switch',
        name: 'antic_manage_models_and_runtime',
        arguments: {
          'action': 'update_conversation',
          'conversation_id': 'pg-conv-brain',
          'data': {'model_name': 'Qwen2.5-0.5B-Instruct'},
        },
      ));
      final switchedConv = (await modelRepo.listPlaygroundConversations(wsId))
          .firstWhere((c) => c.id == 'pg-conv-brain');
      expect(switchedConv.modelId, 'mod-qwen-05b');

      // Verify explicit-only Brain rule is present in runtime prompt & tool schema
      final sysCtx = AnticRuntimePromptBuilder.anticPlatformContext(
        workspaceName: 'Test WS',
      );
      expect(sysCtx, contains('EXPLICIT ONLY'));
      expect(sysCtx, contains('NEVER change your own Brain or primary model implicitly'));
      final manageAgentsTool = AnticPlatformToolBridge.toolDefinitions()
          .firstWhere((t) => t.name == 'antic_manage_agents');
      final brainDesc =
          ((manageAgentsTool.parametersSchema['properties'] as Map)['brain']
              as Map)['description'] as String;
      expect(brainDesc, contains('EXPLICIT user request ONLY'));
    },
  );

  test(
    'Wave 2 full UI-vs-tool parity: usage budgets/pricing/summaries, HardwareScale & RuntimeVersion mergeJson, save_provider Map templateConfigJson + atomic modelId, update_model/inspect_model, duplicate deep copy, trigger fire log, speech cleanup, app export_settings round-trip, workspace bulk_delete, playground_policy snake_case',
    () async {
      const wsId = 'ws-parity-wave2';
      final agentRepo = _MemAgentRepo();
      final modelRepo = _MemModelRepo();
      final speechRepo = _MemSpeechRepo();
      final wsRepo = _MemWorkspaceRepo();
      final prefs = _MemPrefs();
      final triggerStore = AgentTriggerStore(agentRepo);
      final usageRepo = _MemUsageRepo();
      final usageService = AiUsageService(
        usageRepo: usageRepo,
        modelRepo: modelRepo,
      );
      final runtimeMgr = _FakeManagedRuntimeManager(prefs);
      final now = DateTime.utc(2026, 12, 25, 12);

      await wsRepo.save(
        Workspace(
          id: wsId,
          name: 'Parity WS',
          description: 'Wave 2 parity check',
          deployment: DeploymentType.local,
          location: r'C:\Workspaces\Parity',
          status: ConnectionStatus.ready,
          createdAt: now,
          lastUsedAt: now,
        ),
      );
      await wsRepo.save(
        Workspace(
          id: 'ws-temp-bulk-1',
          name: 'Bulk Temp 1',
          deployment: DeploymentType.local,
          location: r'C:\Workspaces\Temp1',
          status: ConnectionStatus.ready,
          createdAt: now,
          lastUsedAt: now,
        ),
      );
      await wsRepo.save(
        Workspace(
          id: 'ws-temp-bulk-2',
          name: 'Bulk Temp 2',
          deployment: DeploymentType.local,
          location: r'C:\Workspaces\Temp2',
          status: ConnectionStatus.ready,
          createdAt: now,
          lastUsedAt: now,
        ),
      );
      await agentRepo.saveAgent(
        AgentEntity(
          id: 'agent-root',
          workspaceId: wsId,
          name: 'Atlas',
          iconKey: 'sparkles',
          type: AgentType.rootOrchestrator,
          status: AgentStatus.idle,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final bridge = AnticPlatformToolBridge(
        workspaceId: wsId,
        activeAgentId: 'agent-root',
        agentRepo: agentRepo,
        modelRepo: modelRepo,
        speechRepo: speechRepo,
        workspaceRepo: wsRepo,
        prefsStore: prefs,
        triggerStore: triggerStore,
        runtimeManager: runtimeMgr,
        usageRepo: usageRepo,
        usageService: usageService,
      );

      // 1. HardwareScaleConfig & RuntimeVersionPreferences partial mergeJson + aliases
      const hwBase = HardwareScaleConfig(
        extraMemoryGb: 4,
        vramOverrideGb: 8,
        ramBudgetPercent: 70,
      );
      final hwMerged = hwBase.mergeJson({'maxVramGb': 12, 'ram_budget_percent': 85});
      expect(hwMerged.extraMemoryGb, 4);
      expect(hwMerged.vramOverrideGb, 12);
      expect(hwMerged.ramBudgetPercent, 85);

      const rtBase = RuntimeVersionPreferences(
        autoUpdate: true,
        diffusersVersion: '0.32.0',
        transformersVersion: '4.49.0',
        torchVersion: '2.6.0',
      );
      final rtMerged = rtBase.mergeJson({'auto_update': false});
      expect(rtMerged.autoUpdate, isFalse);
      expect(rtMerged.diffusersVersion, '0.32.0');
      expect(rtMerged.transformersVersion, '4.49.0');
      expect(rtMerged.torchVersion, '2.6.0');

      // 2. save_provider with Map templateConfigJson + atomic modelId registration + inspect_model + update_model
      final provRes = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'p-1',
        name: 'antic_manage_models_and_runtime',
        arguments: {
          'action': 'save_provider',
          'data': {
            'name': 'OpenAI Paid',
            'kind': 'openai',
            'endpoint_url': 'https://api.openai.com/v1',
            'api_key': 'sk-test-parity',
            'template_config_json': {'timeoutSec': 45, 'headers': {'X-Test': '1'}},
            'model_id': 'gpt-4.1',
          },
        },
      ))) as Map<String, dynamic>;
      expect(provRes['saved'], isTrue);
      final regModelId = provRes['registeredModelId']?.toString() ?? '';
      expect(regModelId, isNotEmpty);
      final savedProv = (await modelRepo.listProviders(wsId)).first;
      expect(jsonDecode(savedProv.templateConfigJson)['timeoutSec'], 45);

      final updMod = jsonDecode(await bridge.execute(AnticToolCall(
        id: 'm-upd',
        name: 'antic_manage_models_and_runtime',
        arguments: {
          'action': 'update_model',
          'model_id': regModelId,
          'data': const {
            'name': 'GPT-4.1 Prod',
            'architecture': 'Transformer',
            'parameterCount': 'Frontier',
            'license': 'Proprietary',
            'inferenceNotes': 'Verified live API',
          },
        },
      ))) as Map<String, dynamic>;
      expect(updMod['updated'], isTrue);

      final inspMod = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'm-insp',
        name: 'antic_manage_models_and_runtime',
        arguments: {'action': 'inspect_model', 'model_id': 'GPT-4.1 Prod'},
      ))) as Map<String, dynamic>;
      expect(inspMod['architecture'], 'Transformer');
      expect(inspMod['spec']['displayName'], 'GPT-4.1 Prod');

      // 3. Usage scope CRUD: budgets, pricing, summaries, list_records & permission classification
      expect(
        AnticPlatformToolBridge.isWriteCall(const AnticToolCall(
          id: 'u-r',
          name: 'antic_manage_settings',
          arguments: {'scope': 'usage', 'action': 'global_summary'},
        )),
        isFalse,
      );
      expect(
        AnticPlatformToolBridge.isDeleteCall(const AnticToolCall(
          id: 'u-d',
          name: 'antic_manage_settings',
          arguments: {'scope': 'usage', 'action': 'delete_budget', 'target_id': 'b1'},
        )),
        isTrue,
      );
      await usageRepo.saveUsageRecord(
        AiUsageRecord(
          id: 'rec-1',
          workspaceId: wsId,
          agentId: 'agent-root',
          agentName: 'Atlas',
          taskId: 'task-42',
          taskTitle: 'Q4 Audit',
          modelId: regModelId,
          modelName: 'GPT-4.1 Prod',
          modelIdentifier: 'gpt-4.1',
          providerId: savedProv.id,
          providerName: 'OpenAI Paid',
          providerKind: 'openai',
          isLocal: false,
          inputTokens: 1000,
          outputTokens: 500,
          apiCostUsd: 0.006,
          totalCostUsd: 0.006,
          costSource: UsageCostSource.actualApi,
          usageSource: UsageMetricSource.providerReported,
          durationMs: 850,
          createdAt: now,
        ),
      );
      final savedBud = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'u-b-save',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'usage',
          'action': 'save_budget',
          'data': {
            'scope': 'global',
            'period': 'monthly',
            'limitUsd': 50.0,
            'policy': 'pause_and_notify',
          },
        },
      ))) as Map<String, dynamic>;
      expect(savedBud['saved'], isTrue);
      final budId = savedBud['id'].toString();
      expect((await usageRepo.listBudgetRules(workspaceId: wsId)).length, 1);

      final savedPrice = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'u-p-save',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'usage',
          'action': 'save_pricing',
          'data': {
            'providerKind': 'openai',
            'modelPattern': 'gpt-4.1-custom',
            'inputPer1MTokensUsd': 1.5,
            'outputPer1MTokensUsd': 6.0,
          },
        },
      ))) as Map<String, dynamic>;
      expect(savedPrice['saved'], isTrue);
      final priceId = savedPrice['id'].toString();

      final globSum = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'u-g',
        name: 'antic_manage_settings',
        arguments: {'scope': 'usage', 'action': 'global_summary'},
      ))) as Map<String, dynamic>;
      expect(globSum['cloudRequestCount'], 1);
      final modSum = jsonDecode(await bridge.execute(AnticToolCall(
        id: 'u-m',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'usage',
          'action': 'model_summary',
          'target_id': regModelId,
        },
      ))) as Map<String, dynamic>;
      expect(modSum['totalRequests'], 1);
      final taskSum = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'u-t',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'usage',
          'action': 'task_summary',
          'target_id': 'task-42',
        },
      ))) as Map<String, dynamic>;
      expect(taskSum['requestCount'], 1);
      expect(taskSum['totalCostUsd'], closeTo(0.006, 0.0001));

      await bridge.execute(AnticToolCall(
        id: 'u-b-del',
        name: 'antic_manage_settings',
        arguments: {'scope': 'usage', 'action': 'delete_budget', 'target_id': budId},
      ));
      await bridge.execute(AnticToolCall(
        id: 'u-p-del',
        name: 'antic_manage_settings',
        arguments: {'scope': 'usage', 'action': 'delete_pricing', 'target_id': priceId},
      ));
      expect(await usageRepo.listBudgetRules(workspaceId: wsId), isEmpty);
      expect(await usageRepo.listPricingRates(), isEmpty);

      // 4. Deep duplicate copies MCP, memories, knowledge, and voice override + trigger fire logs execution
      await bridge.execute(const AnticToolCall(
        id: 'cap-mcp',
        name: 'antic_manage_agent_capabilities',
        arguments: {
          'agent_id': 'agent-root',
          'target': 'mcp',
          'action': 'save',
          'data': {'name': 'Docs MCP', 'endpoint': 'http://127.0.0.1:4100/mcp'},
        },
      ));
      await bridge.execute(const AnticToolCall(
        id: 'cap-mem',
        name: 'antic_manage_agent_capabilities',
        arguments: {
          'agent_id': 'agent-root',
          'target': 'memory',
          'action': 'save',
          'data': {'title': 'Rule 1', 'content': 'Always test'},
        },
      ));
      await bridge.execute(const AnticToolCall(
        id: 'cap-know',
        name: 'antic_manage_agent_capabilities',
        arguments: {
          'agent_id': 'agent-root',
          'target': 'knowledge',
          'action': 'save',
          'data': {'name': 'Spec', 'content': 'Strict spec'},
        },
      ));
      await bridge.execute(const AnticToolCall(
        id: 'cap-trig',
        name: 'antic_manage_agent_capabilities',
        arguments: {
          'agent_id': 'agent-root',
          'target': 'trigger',
          'action': 'save',
          'data': {'name': 'Hourly Pulse', 'category': 'scheduled', 'cronExpression': '0 * * * *'},
        },
      ));
      final fireRes = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'cap-trig-fire',
        name: 'antic_manage_agent_capabilities',
        arguments: {
          'agent_id': 'agent-root',
          'target': 'trigger',
          'action': 'fire',
          'data': {'name': 'Hourly Pulse'},
        },
      ))) as Map<String, dynamic>;
      expect(fireRes['activationCount'], 1);
      expect(agentRepo.execLogs.length, 1);
      expect(agentRepo.execLogs.first.executionType, ExecutionType.scheduled);

      final dupDeep = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'ag-dup-deep',
        name: 'antic_manage_agents',
        arguments: {'action': 'duplicate', 'agent_id': 'agent-root'},
      ))) as Map<String, dynamic>;
      final dupResBundle = await agentRepo.loadResources(dupDeep['agentId'].toString());
      expect(dupResBundle.mcpServers.length, 1);
      expect(dupResBundle.memories.length, 1);
      expect(dupResBundle.knowledgeFiles.length, 1);

      // 5. Speech dangling default cleanup + voiceEnabled=false stops autoSpeak + playground_policy snake_case
      final spSave = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'sp-c',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'speech',
          'action': 'save_connection',
          'data': {'name': 'My TTS', 'kind': 'openai_speech', 'endpointUrl': 'https://api.openai.com/v1'},
        },
      ))) as Map<String, dynamic>;
      final spConnId = spSave['id'].toString();
      await bridge.execute(AnticToolCall(
        id: 'sp-u1',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'speech',
          'action': 'update',
          'data': {'defaultTtsConnectionId': spConnId, 'autoSpeakResponses': true, 'ttsSpeed': 1.25},
        },
      ));
      await bridge.execute(AnticToolCall(
        id: 'sp-del',
        name: 'antic_manage_settings',
        arguments: {'scope': 'speech', 'action': 'delete_connection', 'target_id': spConnId},
      ));
      expect((await speechRepo.getSettings(wsId)).defaultTtsConnectionId, isNull);
      await bridge.execute(const AnticToolCall(
        id: 'sp-mute',
        name: 'antic_manage_settings',
        arguments: {'scope': 'speech', 'action': 'update', 'data': {'voiceEnabled': false}},
      ));
      final spAfterMute = await speechRepo.getSettings(wsId);
      expect(spAfterMute.ttsVolume, 0.0);
      expect(spAfterMute.autoSpeakResponses, isFalse);

      await bridge.execute(const AnticToolCall(
        id: 'pg-pol-snake',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'playground_policy',
          'action': 'update',
          'data': {
            'allow_terminal': true,
            'allow_web_search': true,
            'allow_outside_workspace_access': true,
          },
        },
      ));
      final polRaw = await agentRepo.readStudioPref(wsId, 'playground_tool_policy');
      expect(polRaw, contains('"allowTerminal":true'));
      expect(polRaw, contains('"allowOutsideWorkspaceAccess":true'));

      // 6. App export_settings round-trip (appSettings.profileName + format) + import_settings + Workspace bulk_delete
      final expApp = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'app-exp',
        name: 'antic_manage_settings',
        arguments: {'scope': 'app', 'action': 'export_settings'},
      ))) as Map<String, dynamic>;
      expect(expApp['settings']['appSettings']['profileName'], 'Youssef');
      expect(expApp['settings']['appSettings']['displayName'], 'Youssef');
      expect(expApp['settings']['format'], 'antic-app-settings-v1');
      final impApp = jsonDecode(await bridge.execute(AnticToolCall(
        id: 'app-imp',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'app',
          'action': 'import_settings',
          'data': {'settingsJson': expApp['settingsJson']},
        },
      ))) as Map<String, dynamic>;
      expect(impApp['imported'], isTrue);

      final bulkRes = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'ws-bulk',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'workspace',
          'action': 'bulk_delete',
          'data': {'workspaceIds': ['ws-temp-bulk-1', 'ws-temp-bulk-2']},
        },
      ))) as Map<String, dynamic>;
      expect(bulkRes['deletedCount'], 2);
      expect(await wsRepo.findById('ws-temp-bulk-1'), isNull);
      expect(await wsRepo.findById('ws-temp-bulk-2'), isNull);

      // 7. Live-caught production regressions:
      //    a) antic_manage_agents(update, view_mode) applies view_mode cleanly
      await bridge.execute(const AnticToolCall(
        id: 'ag-view-fwd',
        name: 'antic_manage_agents',
        arguments: {'action': 'update', 'agent_id': 'agent-root', 'view_mode': 'tree'},
      ));
      expect(await agentRepo.readStudioPref(wsId, 'view_mode'), 'tree');

      //    b) antic_manage_settings(scope: 'runtime', action: 'update') routes cleanly
      await bridge.execute(const AnticToolCall(
        id: 'rt-scope',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'runtime',
          'action': 'update',
          'data': {'autoUpdate': false, 'extraMemoryGb': 4, 'ramBudgetPercent': 90},
        },
      ));
      expect(runtimeMgr.invoked, contains('setVersionPreferences'));
      expect(runtimeMgr.invoked, contains('setHardwareScale'));

      //    c) acquire_model from hugging_face forces local_artifact even if LLM says remote_api
      final hfForceLocal = jsonDecode(await bridge.execute(const AnticToolCall(
        id: 'hf-local',
        name: 'antic_manage_models_and_runtime',
        arguments: {
          'action': 'acquire_model',
          'data': {
            'name': 'HF Force Local',
            'source': 'hugging_face',
            'sourceRepo': 'Qwen/Qwen2.5-0.5B-Instruct',
            'category': 'remote_api',
          },
        },
      ))) as Map<String, dynamic>;
      final savedHfMod = (await modelRepo.listModels(wsId))
          .firstWhere((m) => m.id == hfForceLocal['modelId']);
      expect(savedHfMod.category, ModelCategory.localArtifact);

      //    d) HTTP MCP endpoint with stdio auto-normalizes to streamable_http
      await bridge.execute(const AnticToolCall(
        id: 'mcp-http-norm',
        name: 'antic_manage_agent_capabilities',
        arguments: {
          'agent_id': 'agent-root',
          'target': 'mcp',
          'action': 'save',
          'data': {
            'name': 'HTTP Norm MCP',
            'endpoint': 'http://127.0.0.1:4199/mcp',
            'transport': 'stdio',
          },
        },
      ));
      final savedMcpNorm = (await agentRepo.loadResources('agent-root'))
          .mcpServers
          .firstWhere((m) => m.name == 'HTTP Norm MCP');
      expect(savedMcpNorm.transport, 'streamable_http');

      //    e) Switching to Light Cobalt Day with duplicated dark_palette does NOT corrupt dark_palette
      await bridge.execute(const AnticToolCall(
        id: 'app-cobalt-guard',
        name: 'antic_manage_settings',
        arguments: {
          'scope': 'app',
          'action': 'update',
          'data': {
            'theme_mode': 'light',
            'dark_palette': {'name': 'Cobalt Day', 'primary': '#0047AB', 'background': '#FFFFFF'},
            'light_palette': {'name': 'Cobalt Day', 'primary': '#0047AB', 'background': '#FFFFFF'},
          },
        },
      ));
      expect(prefs.data['theme_mode'], 'light');
      expect(prefs.data['dark_palette_json'] ?? '', isNot(contains('Cobalt Day')));
      expect(prefs.data['light_palette_json'], contains('Cobalt Day'));
    },
  );
}

class _MemUsageRepo implements UsageRepository {
  final List<AiUsageRecord> _records = [];
  final Map<String, ModelPricingRate> _pricing = {};
  final Map<String, UsageBudgetRule> _budgets = {};

  @override
  Future<void> saveUsageRecord(AiUsageRecord record) async {
    _records.removeWhere((r) => r.id == record.id);
    _records.add(record);
  }

  @override
  Future<void> linkRecordsToMessage({
    required List<String> recordIds,
    required String messageId,
    String? taskTitle,
  }) async {}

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
  }) async {
    var out = _records.where((r) {
      if (workspaceId != null && r.workspaceId != workspaceId) return false;
      if (taskId != null && r.taskId != taskId) return false;
      if (messageId != null && r.messageId != messageId) return false;
      if (modelId != null && r.modelId != modelId) return false;
      if (agentId != null && r.agentId != agentId) return false;
      if (isLocal != null && r.isLocal != isLocal) return false;
      if (from != null && r.createdAt.isBefore(from)) return false;
      if (to != null && r.createdAt.isAfter(to)) return false;
      return true;
    }).toList();
    if (offset > 0) out = out.skip(offset).toList();
    if (limit != null) out = out.take(limit).toList();
    return out;
  }

  @override
  Future<void> deleteUsageRecordsForWorkspace(String workspaceId) async =>
      _records.removeWhere((r) => r.workspaceId == workspaceId);

  @override
  Future<List<ModelPricingRate>> listPricingRates() async =>
      _pricing.values.toList();

  @override
  Future<void> savePricingRate(ModelPricingRate rate) async =>
      _pricing[rate.id] = rate;

  @override
  Future<void> deletePricingRate(String id) async => _pricing.remove(id);

  @override
  Future<List<UsageBudgetRule>> listBudgetRules({String? workspaceId}) async =>
      _budgets.values
          .where((b) => workspaceId == null || b.workspaceId == workspaceId || b.workspaceId == '*')
          .toList();

  @override
  Future<void> saveBudgetRule(UsageBudgetRule rule) async =>
      _budgets[rule.id] = rule;

  @override
  Future<void> deleteBudgetRule(String id) async => _budgets.remove(id);
}

class _FakeVoiceDiscoveryGateway extends WorkspaceSpeechGateway {
  _FakeVoiceDiscoveryGateway(TtsService tts) : super(Dio(), tts);

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection, {
    Map<String, String> proxyHeaders = const {},
  }) async => const SpeechCapabilitiesDiscovery(
    voices: [
      DiscoveredSpeechVoice(
        id: 'Microsoft Zira Desktop',
        name: 'Microsoft Zira Desktop',
        language: 'en-US',
      ),
      DiscoveredSpeechVoice(
        id: 'Microsoft Hortense Desktop',
        name: 'Microsoft Hortense Desktop',
        language: 'fr-FR',
      ),
    ],
    languages: ['en-US', 'fr-FR'],
    supportsMultilingual: true,
    discoveryNote: '2 voices discovered.',
  );
}

class _FakeLocalHostController extends LocalHostControllerBase {
  final List<String> invoked = [];

  @override
  LocalHostState build() => const LocalHostState(
    isSupported: true,
    port: 8499,
    localUrl: 'http://127.0.0.1:8499',
    accessToken: 'initial-tok',
  );

  @override
  Future<void> startLocalServer({int? port}) async {
    invoked.add('startLocalServer:${port ?? state.port}');
    state = state.copyWith(serverRunning: true, port: port ?? state.port);
  }

  @override
  Future<void> stopLocalServer() async {
    invoked.add('stopLocalServer');
    state = state.copyWith(serverRunning: false);
  }

  @override
  Future<void> startCloudflareTunnel() async {
    invoked.add('startCloudflareTunnel');
    state = state.copyWith(
      tunnelRunning: true,
      publicUrl: 'https://live-random.trycloudflare.com',
    );
  }

  @override
  Future<void> stopCloudflareTunnel() async {
    invoked.add('stopCloudflareTunnel');
    state = state.copyWith(tunnelRunning: false, publicUrl: '');
  }

  @override
  Future<void> rotateAccessToken() async {
    invoked.add('rotateAccessToken');
    state = state.copyWith(accessToken: 'rotated-tok');
  }

  @override
  Future<void> setMinimizeToTray(bool enabled) async {
    invoked.add('setMinimizeToTray:$enabled');
    state = state.copyWith(minimizeToTrayOnClose: enabled);
  }

  @override
  Future<void> savePermanentTunnelConfig({
    required String tunnelToken,
    required String publicUrl,
  }) async {
    invoked.add('savePermanentTunnelConfig:$publicUrl');
    state = state.copyWith(publicUrl: publicUrl, customHostname: publicUrl);
  }

  @override
  Future<void> clearPermanentTunnelConfig() async {
    invoked.add('clearPermanentTunnelConfig');
    state = state.copyWith(customHostname: '', publicUrl: '');
  }

  @override
  Future<void> loginCloudflareAccount() async {}

  @override
  Future<void> setupNamedTunnelForHostname(String hostname) async {
    invoked.add('setupNamedTunnelForHostname:$hostname');
    state = state.copyWith(
      customHostname: hostname,
      publicUrl: 'https://$hostname',
    );
  }

  @override
  void notifyWorkspaceChanged(String workspaceId) {}

  @override
  void broadcastStreamDelta(String workspaceId, Map<String, dynamic> payload) {}

  @override
  Future<void> shutdownAll() async {}
}

class _FakeManagedRuntimeManager extends ManagedRuntimeManager {
  _FakeManagedRuntimeManager(AppPrefsStore prefs)
      : super(dio: Dio(), prefsStore: prefs);
  final List<String> invoked = [];

  @override
  Future<ManagedRuntimeState> initialize() async {
    invoked.add('initialize');
    return state;
  }

  @override
  Future<Map<String, String>> checkForUpdates({
    bool applyIfAutoUpdate = true,
    CancelToken? cancelToken,
    void Function(ManagedRuntimeProgress)? onProgress,
  }) async {
    invoked.add('checkForUpdates');
    return const {'diffusers': '0.32.0'};
  }

  @override
  Future<bool> installOrReuse({
    CancelToken? cancelToken,
    bool forceReinstall = false,
    void Function(ManagedRuntimeProgress)? onProgress,
  }) async {
    invoked.add('installOrReuse');
    return true;
  }

  @override
  Future<ManagedRuntimeHealth> start() async {
    invoked.add('start');
    return const ManagedRuntimeHealth(healthy: true, message: 'Running');
  }

  @override
  Future<void> stop() async => invoked.add('stop');

  @override
  Future<void> update({
    CancelToken? cancelToken,
    void Function(ManagedRuntimeProgress)? onProgress,
  }) async => invoked.add('update');

  @override
  Future<void> upgradePackages({
    CancelToken? cancelToken,
    void Function(ManagedRuntimeProgress)? onProgress,
    RuntimeVersionPreferences? preferences,
  }) async => invoked.add('upgradePackages');

  @override
  Future<void> repair({
    CancelToken? cancelToken,
    void Function(ManagedRuntimeProgress)? onProgress,
  }) async => invoked.add('repair');

  @override
  Future<void> uninstall() async => invoked.add('uninstall');

  @override
  Future<void> setVersionPreferences(RuntimeVersionPreferences prefs) async =>
      invoked.add('setVersionPreferences');

  @override
  Future<void> setHardwareScale(HardwareScaleConfig config) async =>
      invoked.add('setHardwareScale');

  @override
  Future<ManagedRuntimeHealth> connectRemoteGpuWorker({
    required String url,
    String apiKey = '',
  }) async {
    invoked.add('connectRemoteGpuWorker:$url');
    return const ManagedRuntimeHealth(healthy: true, message: 'Connected');
  }

  @override
  Future<void> disconnectRemoteGpuWorker() async =>
      invoked.add('disconnectRemoteGpuWorker');
}

class _VoiceSessionFakeGateway extends WorkspaceSpeechGateway {
  _VoiceSessionFakeGateway() : super(Dio(), _VoiceSessionFakeTts());
  final List<String> spokenTexts = [];

  @override
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    Map<String, String> proxyHeaders = const {},
    CancelToken? cancelToken,
  }) async {
    spokenTexts.add(request.text);
    return AnticTtsResult(
      audioBytes: Uint8List.fromList([1, 2, 3, 4]),
      audioFormat: 'wav',
      playbackMetadata: {
        'voice': request.voiceId.isEmpty ? 'voxcpm2-default' : request.voiceId,
        'model': 'VoxCPM2',
      },
    );
  }
}

class _VoiceSessionFakePlayer extends SpeechAudioPlayer {
  int stopCalls = 0;

  @override
  bool get isSupported => true;

  @override
  Future<void> playBytes({
    required Uint8List bytes,
    required String format,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  }) async {
    // Hold playing state until stop() is called during barge-in.
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }
}

class _VoiceSessionFakeTts implements TtsService {
  final _ctrl = StreamController<TtsPlaybackState>.broadcast();
  TtsPlaybackState _state = const TtsPlaybackState();
  final List<String> spokenTexts = [];
  int stopCalls = 0;

  @override
  bool get isSupported => true;

  @override
  TtsPlaybackState get state => _state;

  @override
  Stream<TtsPlaybackState> get stateStream => _ctrl.stream;

  @override
  Future<List<TtsVoice>> listVoices() async => const [];

  @override
  Future<void> speak({
    required String messageId,
    required String text,
    String? voiceId,
    double rate = 1.0,
  }) async {
    spokenTexts.add(text);
    _state = TtsPlaybackState(
      status: TtsPlaybackStatus.playing,
      activeMessageId: messageId,
      selectedVoiceId: voiceId,
      rate: rate,
    );
    _ctrl.add(_state);
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {
    stopCalls++;
    _state = const TtsPlaybackState(status: TtsPlaybackStatus.idle);
    _ctrl.add(_state);
  }

  @override
  void dispose() {
    unawaited(_ctrl.close());
  }
}
