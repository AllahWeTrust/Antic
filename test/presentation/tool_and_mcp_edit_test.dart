import 'package:antic/domain/agent/agent.dart';
import 'package:antic/presentation/studio/widgets/agent_capability_sections.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('AgentToolsSection edits an existing tool in place', (tester) async {
    AgentTool? saved;
    const initial = AgentTool(
      id: 'tool-1',
      agentId: 'agent-1',
      name: 'hey test',
      description: 'Old desc',
      enabled: true,
      permissionLevel: 'Standard',
      inputSchemaJson: '{"type":"object","properties":{}}',
      source: 'Custom',
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AgentToolsSection(
                agentId: 'agent-1',
                workspaceId: 'ws-1',
                resources: const AgentResourcesBundle(
                  soul: AgentSoul(agentId: 'agent-1'),
                  brain: AgentBrain(agentId: 'agent-1'),
                  permissions: AgentPermissions(agentId: 'agent-1'),
                  memories: [],
                  conversations: [],
                  skills: [],
                  tools: [initial],
                  mcpServers: [],
                  knowledgeFiles: [],
                ),
                onSave: (t) async => saved = t,
                onDelete: (_) async {},
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('tool-edit-tool-1')));
    await tester.pumpAndSettle();

    expect(find.text('Editing tool: hey test'), findsOneWidget);
    expect(find.text('Save Tool Changes'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('tool-name-input')),
      'hey_test_v2',
    );
    await tester.enterText(
      find.byKey(const ValueKey('tool-desc-input')),
      'Updated tool description',
    );
    await tester.tap(find.byKey(const ValueKey('tool-submit-btn')));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.id, 'tool-1');
    expect(saved!.name, 'hey_test_v2');
    expect(saved!.description, 'Updated tool description');
    expect(saved!.source, 'Custom');
  });

  testWidgets('AgentMcpSection edits an existing MCP server in place', (tester) async {
    AgentMcpServer? saved;
    const initial = AgentMcpServer(
      id: 'mcp-1',
      agentId: 'agent-1',
      name: 'hey test',
      endpoint: 'npx',
      description: 'Old MCP',
      transport: 'stdio',
      argsJson: '["-y","@modelcontextprotocol/server-filesystem","."]',
      authHeader: '',
      status: 'Error',
      toolsSummary: '',
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AgentMcpSection(
                agentId: 'agent-1',
                servers: const [initial],
                onSave: (s) async => saved = s,
                onDelete: (_) async {},
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('mcp-edit-mcp-1')));
    await tester.pumpAndSettle();

    expect(find.text('Editing MCP server: hey test'), findsOneWidget);
    expect(find.text('Save MCP Changes'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('mcp-name-input')),
      'local-fs',
    );
    await tester.enterText(
      find.byKey(const ValueKey('mcp-endpoint-input')),
      'uvx',
    );
    await tester.enterText(
      find.byKey(const ValueKey('mcp-desc-input')),
      'Updated MCP desc',
    );
    await tester.tap(find.byKey(const ValueKey('mcp-submit-btn')));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.id, 'mcp-1');
    expect(saved!.name, 'local-fs');
    expect(saved!.endpoint, 'uvx');
    expect(saved!.description, 'Updated MCP desc');
    expect(saved!.transport, 'stdio');
  });
}
