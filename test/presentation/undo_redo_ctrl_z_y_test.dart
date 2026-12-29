import 'package:antic/core/widgets/antic_undo_redo.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() {
    AnticParamUndoManager.instance.clear();
  });

  testWidgets(
    'Chat input: typing, deleting selected text -> Ctrl+Z restores -> Ctrl+Y redoes',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      final ctrl = TextEditingController(
        text: 'LinkedIn Learning dominates with 15K+ followers,\nIndeed Europe leads in job volume,',
      );
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: AnticUndoRedoScope(
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  key: const ValueKey('chat-input'),
                  controller: ctrl,
                  maxLines: 4,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Focus the chat input so AnticTextUndoTracker attaches initial snapshot
      await tester.tap(find.byKey(const ValueKey('chat-input')));
      await tester.pumpAndSettle();

      // Simulate deleting the selected text (e.g. Backspace after selecting)
      ctrl.value = const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
      await tester.pumpAndSettle();
      expect(ctrl.text, isEmpty);

      // Ctrl+Z restores the deleted text
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(ctrl.text, contains('LinkedIn Learning dominates'));

      // Ctrl+Y redoes the deletion
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyY);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyY);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(ctrl.text, isEmpty);

      // Ctrl+Z restores again, then Ctrl+Shift+Z redoes
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(ctrl.text, contains('Indeed Europe leads'));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(ctrl.text, isEmpty);
    },
  );

  testWidgets(
    'Agentic & Settings parameters: Ctrl+Z undoes parameter change and Ctrl+Y redoes it',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      var temperature = 0.4;
      var planning = 'Adaptive';

      await tester.pumpWidget(
        MaterialApp(
          home: AnticUndoRedoScope(
            child: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: Column(
                  children: [
                    Text('temp=$temperature planning=$planning'),
                    ElevatedButton(
                      key: const ValueKey('change-temp'),
                      onPressed: () {
                        final prev = temperature;
                        setState(() => temperature = 0.7);
                        AnticParamUndoManager.instance.record(
                          AnticUndoableAction(
                            label: 'Temperature',
                            undo: () => setState(() => temperature = prev),
                            redo: () => setState(() => temperature = 0.7),
                          ),
                        );
                      },
                      child: const Text('Bump Temp'),
                    ),
                    ElevatedButton(
                      key: const ValueKey('change-plan'),
                      onPressed: () {
                        final prev = planning;
                        setState(() => planning = 'Step-by-step');
                        AnticParamUndoManager.instance.record(
                          AnticUndoableAction(
                            label: 'Planning',
                            undo: () => setState(() => planning = prev),
                            redo: () => setState(() => planning = 'Step-by-step'),
                          ),
                        );
                      },
                      child: const Text('Change Plan'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('change-temp')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('change-plan')));
      await tester.pumpAndSettle();
      expect(find.text('temp=0.7 planning=Step-by-step'), findsOneWidget);

      // Ctrl+Z -> reverts planning
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('temp=0.7 planning=Adaptive'), findsOneWidget);

      // Ctrl+Z -> reverts temperature
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('temp=0.4 planning=Adaptive'), findsOneWidget);

      // Ctrl+Y -> redoes temperature
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyY);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyY);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('temp=0.7 planning=Adaptive'), findsOneWidget);
    },
  );
}
