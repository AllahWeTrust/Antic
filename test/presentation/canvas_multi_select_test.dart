import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/presentation/studio/widgets/hierarchy_canvas.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AgentEntity _agent(String id, String name, {String? parentId}) => AgentEntity(
  id: id,
  workspaceId: 'ws-1',
  name: name,
  type: parentId == null ? AgentType.rootOrchestrator : AgentType.specialized,
  parentId: parentId,
  iconKey: 'sparkles',
  status: AgentStatus.idle,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  final root = _agent('a-root', 'Root');
  final a1 = _agent('a-1', 'Writer', parentId: 'a-root');
  final a2 = _agent('a-2', 'Analyst', parentId: 'a-root');

  for (final mode in HierarchyViewMode.values) {
    testWidgets(
      'Ctrl+Click multi-select, multi-drag, and bulk actions work in ${mode.label}',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var selectedIds = <String>{'a-1'};
        String? selectedId = 'a-1';
        Map<String, (double, double)>? movedBatch;
        (Set<String>, BulkAgentAction)? triggeredBulk;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: HierarchyCanvas(
                  agents: [root, a1, a2],
                  relationships: const [],
                  viewMode: mode,
                  treeOrientation: TreeOrientation.vertical,
                  selectedAgentId: selectedId,
                  selectedAgentIds: selectedIds,
                  connectingFromId: null,
                  collapsedIds: const {},
                  savedPositions: const {},
                  thinkingAgentIds: const {},
                  activeDelegations: const [],
                  onSelectAgent: (id) => setState(() {
                    selectedId = id;
                    selectedIds = id == null ? {} : {id};
                  }),
                  onToggleSelectAgent: (id) => setState(() {
                    final next = {...selectedIds};
                    if (!next.remove(id)) next.add(id);
                    selectedIds = next;
                    selectedId = next.isEmpty ? null : next.last;
                  }),
                  onOpenAgent: (_) {},
                  onToggleCollapse: (_) {},
                  onNodeMoved: (_, _, _) {},
                  onNodesMoved: (updates) => movedBatch = updates,
                  onCompleteConnection: (_, _) {},
                  onCancelConnection: () {},
                  onContextualAction: (_, _) {},
                  onBulkAction: (ids, action) => triggeredBulk = (ids, action),
                  onToggleTreeOrientation: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Hold Ctrl and click Analyst to add it to selection.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.tap(find.text('Analyst'));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        expect(selectedIds, containsAll(['a-1', 'a-2']));
        expect(find.byKey(const ValueKey('canvas-bulk-action-bar')), findsOneWidget);
        expect(find.text('2 selected'), findsOneWidget);

        // Dragging one selected node moves BOTH selected nodes together.
        await tester.drag(find.text('Analyst'), const Offset(40, 25));
        await tester.pumpAndSettle();

        expect(movedBatch, isNotNull);
        expect(movedBatch!.keys, containsAll(['a-1', 'a-2']));

        // Trigger bulk delete from the floating bulk bar.
        await tester.tap(find.byKey(const ValueKey('bulk-delete')));
        await tester.pumpAndSettle();

        expect(triggeredBulk, isNotNull);
        expect(triggeredBulk!.$1, containsAll(['a-1', 'a-2']));
        expect(triggeredBulk!.$2, BulkAgentAction.delete);
      },
    );
  }
}
