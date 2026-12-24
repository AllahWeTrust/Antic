import 'dart:convert';

import 'package:antic/application/agent/agent_trigger_engine.dart';
import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/chat/antic_platform_tools.dart';
import 'package:antic/application/chat/change_diff_engine.dart';
import 'package:antic/application/chat/runtime_prompt_builder.dart';
import 'package:antic/application/chat/slash_command_expander.dart';
import 'package:antic/core/widgets/antic_keyboard_scroll.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_repository.dart';
import 'package:antic/domain/media/media_generation.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_repository.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/playground/playground_tools.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/domain/speech/speech_repository.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/domain/workspace/workspace_query.dart';
import 'package:antic/domain/workspace/workspace_repository.dart';
import 'package:antic/presentation/studio/widgets/antic_activity_and_diff_viewer.dart';
import 'package:antic/presentation/studio/widgets/shared_chat_widgets.dart';
import 'package:flutter/services.dart';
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
  Future<void> saveExecutionLog(AgentExecutionLog log) async {}
  @override
  Future<List<AgentExecutionLog>> listExecutionLogs(String agentId) async =>
      const [];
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
  @override
  Future<List<ModelPlaygroundConversation>> listPlaygroundConversations(
    String wsId,
  ) async => const [];
  @override
  Future<void> savePlaygroundConversation(
    ModelPlaygroundConversation conv,
  ) async {}
  @override
  Future<void> deletePlaygroundConversation(String id) async {}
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
  @override
  Future<List<SpeechProviderConnection>> listConnections(String wsId) async =>
      const [];
  @override
  Future<void> saveConnection(SpeechProviderConnection c) async {}
  @override
  Future<void> deleteConnection(String id) async {}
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
}
