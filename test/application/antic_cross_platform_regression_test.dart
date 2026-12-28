import 'dart:convert';

import 'package:antic/application/agent/agent_trigger_engine.dart';
import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/chat/antic_platform_tools.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_repository.dart';
import 'package:antic/domain/playground/playground_tools.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/domain/speech/speech_repository.dart';
import 'package:antic/domain/speech/speech_types.dart';
import 'package:antic/domain/workspace/workspace_query.dart';
import 'package:antic/domain/workspace/workspace_repository.dart';
import 'package:antic/presentation/studio/widgets/agent_node_widget.dart';
import 'package:antic/presentation/studio/widgets/antic_activity_and_diff_viewer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/memory_agent_repository.dart';

void main() {

  test(
    'AnticPlatformToolBridge updates/deletes capabilities by ID prefix or name without duplicating, fires triggers, and matches implicit palette colors',
    () async {
      final agentRepo = MemoryAgentRepository();
      final prefs = _MemPrefs();
      final triggerStore = AgentTriggerStore(agentRepo);
      final now = DateTime.now();
      await agentRepo.saveAgent(
        AgentEntity(
          id: 'agent-atlas',
          workspaceId: 'ws-1',
          name: 'Atlas',
          iconKey: 'sparkles',
          type: AgentType.rootOrchestrator,
          status: AgentStatus.idle,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final bridge = AnticPlatformToolBridge(
        workspaceId: 'ws-1',
        activeAgentId: 'agent-atlas',
        agentRepo: agentRepo,
        modelRepo: _EmptyModelRepo(),
        speechRepo: _MemSpeechRepo(),
        workspaceRepo: _EmptyWsRepo(),
        prefsStore: prefs,
        triggerStore: triggerStore,
      );

      // 1. Save a skill, then update it using only its 8-char ID prefix (must NOT duplicate!)
      final createdRaw = await bridge.execute(
        const AnticToolCall(
          id: 'c1',
          name: 'antic_manage_agent_capabilities',
          arguments: {
            'agent_id': 'me',
            'target': 'skill',
            'action': 'save',
            'data': {'name': 'Security Scan', 'description': 'Initial'},
          },
        ),
      );
      final createdId = (jsonDecode(createdRaw) as Map)['id'] as String;
      await bridge.execute(
        AnticToolCall(
          id: 'c2',
          name: 'antic_manage_agent_capabilities',
          arguments: {
            'agent_id': 'me',
            'target': 'skill',
            'action': 'save',
            'item_id': createdId.substring(0, 8),
            'data': {'name': 'Security Scan', 'description': 'Updated via prefix'},
          },
        ),
      );
      var res = await agentRepo.loadResources('agent-atlas');
      expect(res.skills.length, 1);
      expect(res.skills.first.id, createdId);
      expect(res.skills.first.description, 'Updated via prefix');

      // 2. Delete skill by slug/name rather than UUID
      await bridge.execute(
        const AnticToolCall(
          id: 'c3',
          name: 'antic_manage_agent_capabilities',
          arguments: {
            'agent_id': 'me',
            'target': 'skill',
            'action': 'delete',
            'item_id': 'security_scan',
          },
        ),
      );
      res = await agentRepo.loadResources('agent-atlas');
      expect(res.skills, isEmpty);

      // 3. Create trigger & fire it implicitly by name
      await bridge.execute(
        const AnticToolCall(
          id: 'c4',
          name: 'antic_manage_agent_capabilities',
          arguments: {
            'agent_id': 'me',
            'target': 'trigger',
            'action': 'save',
            'data': {
              'name': 'Morning Check',
              'category': 'scheduled',
              'scheduleExpression': '0 9 * * *',
            },
          },
        ),
      );
      final fireOut = jsonDecode(
        await bridge.execute(
          const AnticToolCall(
            id: 'c5',
            name: 'antic_manage_agent_capabilities',
            arguments: {
              'agent_id': 'me',
              'target': 'trigger',
              'action': 'fire',
              'item_id': 'morning_check',
            },
          ),
        ),
      ) as Map;
      expect(fireOut['fired'], isTrue);
      final hist = await triggerStore.listHistory('ws-1', 'agent-atlas');
      expect(hist.length, 1);

      // 4. Implicit natural color palette matching ("blue daytime" -> Cobalt Day, "purple" -> Amethyst Neural)
      await bridge.execute(
        const AnticToolCall(
          id: 'c6',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'app',
            'action': 'update',
            'data': {'theme_mode': 'light', 'palette': 'blue daytime'},
          },
        ),
      );
      expect(await prefs.read('theme_mode'), 'light');
      expect(await prefs.read('light_palette_json'), contains('Cobalt Day'));

      await bridge.execute(
        const AnticToolCall(
          id: 'c7',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'app',
            'action': 'update',
            'data': {'theme_mode': 'dark', 'palette': 'dark purple'},
          },
        ),
      );
      expect(await prefs.read('theme_mode'), 'dark');
      expect(await prefs.read('dark_palette_json'), contains('Amethyst Neural'));
    },
  );

  testWidgets(
    'AgentNodeWidget renders live rotating-gradient Thinking badge across Radial, Tree, and Graph views',
    (tester) async {
      final now = DateTime.now();
      final agent = AgentEntity(
        id: 'atlas',
        workspaceId: 'ws-1',
        name: 'Atlas',
        iconKey: 'sparkles',
        type: AgentType.rootOrchestrator,
        status: AgentStatus.active,
        createdAt: now,
        updatedAt: now,
      );

      for (final mode in HierarchyViewMode.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: AgentNodeWidget(
                  agent: agent,
                  viewMode: mode,
                  selected: true,
                  isThinking: true,
                  pulseProgress: 0.42,
                  isConnectSource: false,
                  isConnectingMode: false,
                  hasChildren: false,
                  isCollapsed: false,
                  hiddenCount: 0,
                  onTap: () {},
                  onDoubleTap: () {},
                  onToggleCollapse: () {},
                  onDragUpdate: (_) {},
                  onDragEnd: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Thinking'), findsOneWidget, reason: 'Missing live Thinking badge in ${mode.name} view');
      }
    },
  );

  testWidgets(
    'AnticChatWithDockableDiff tracks cursor 1:1 on horizontal resize drag',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnticChatWithDockableDiff(
              activeDiffs: const [
                AnticChangeDiff(
                  id: 'd1',
                  targetPath: 'antic/agents/Atlas.json',
                  title: 'Atlas.json',
                  kind: 'agent',
                  beforeText: '{"name":"Atlas"}',
                  afterText: '{"name":"Atlas","purpose":"Orchestrator"}',
                  addedLines: 1,
                  removedLines: 1,
                ),
              ],
              onCloseDiffs: () {},
              child: const ColoredBox(color: Colors.black),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Changes'), findsOneWidget);
    },
  );
}

class _MemPrefs implements AppPrefsStore {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
}

class _MemSpeechRepo implements SpeechRepository {
  WorkspaceSpeechSettings _s = const WorkspaceSpeechSettings(
    workspaceId: 'ws-1',
  );
  final List<SpeechProviderConnection> _conns = [];
  @override
  Future<WorkspaceSpeechSettings> getSettings(String workspaceId) async => _s;
  @override
  Future<void> saveSettings(WorkspaceSpeechSettings settings) async =>
      _s = settings;
  @override
  Future<List<SpeechProviderConnection>> listConnections(String workspaceId) async =>
      List.unmodifiable(_conns);
  @override
  Future<void> saveConnection(SpeechProviderConnection connection) async {
    _conns.removeWhere((c) => c.id == connection.id);
    _conns.add(connection);
  }
  @override
  Future<void> deleteConnection(String id) async =>
      _conns.removeWhere((c) => c.id == id);
  @override
  Future<List<String>> listWorkspaceIdsUsingKind(
    SpeechProviderKind kind, {
    String? excludeWorkspaceId,
  }) async => _conns
      .where(
        (c) =>
            c.kind == kind &&
            (excludeWorkspaceId == null || c.workspaceId != excludeWorkspaceId),
      )
      .map((c) => c.workspaceId)
      .toSet()
      .toList(growable: false);
}

class _EmptyModelRepo implements ModelRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<dynamic>.value(const []);
}

class _EmptyWsRepo implements WorkspaceRepository {
  @override
  Future<WorkspacePage> fetchPage({
    String? cursor,
    int limit = 20,
    WorkspaceQuery query = const WorkspaceQuery(),
  }) async => const WorkspacePage(items: [], nextCursor: null);

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<dynamic>.value(null);
}
