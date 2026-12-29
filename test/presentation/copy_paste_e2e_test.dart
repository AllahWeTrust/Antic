import 'package:antic/presentation/studio/widgets/shared_chat_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  String? mockClipboard;

  setUp(() {
    mockClipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<dynamic, dynamic>;
        mockClipboard = args['text']?.toString();
        return null;
      }
      if (call.method == 'Clipboard.getData') {
        return mockClipboard == null ? null : <String, dynamic>{'text': mockClipboard};
      }
      if (call.method == 'Clipboard.hasStrings') {
        return <String, dynamic>{'value': (mockClipboard ?? '').isNotEmpty};
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets(
    'Drag-selecting text inside Markdown Table in AnticChatConversationView -> Ctrl+C -> Ctrl+V into composer works',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final scrollCtrl = ScrollController();
      final composerCtrl = AnticSlashTextEditingController();
      final composerFocus = FocusNode();
      addTearDown(scrollCtrl.dispose);
      addTearDown(composerCtrl.dispose);
      addTearDown(composerFocus.dispose);

      const tableMarkdown = '''
### Step 2: Current Configuration Summary

| Parameter | Current Value | Your Preference | Status |
| --- | --- | --- | --- |
| **Temperature** | 0.4 | 0.5-0.7 (proposed) | Needs testing |
| **TopP** | 0.3 | 0.4 (proposed) | Needs testing |
''';

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          // Mirror updated app.dart: NO blanket outer SelectionArea wrapping
          // AnticChatConversationView (avoids _OverridableContextAction mutual recursion).
          home: Scaffold(
            body: Column(
                children: [
                  Expanded(
                    child: AnticChatConversationView(
                      scrollController: scrollCtrl,
                      emptyText: 'No messages',
                      messages: const [
                        AnticChatMessageItem(
                          id: 'msg-1',
                          role: 'assistant',
                          content: tableMarkdown,
                          modelLabel: 'qwen3.5:4b',
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectionContainer.disabled(
                      child: TextField(
                        key: const ValueKey('test-composer'),
                        controller: composerCtrl,
                        focusNode: composerFocus,
                      ),
                    ),
                  ),
                ],
              ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Locate "Temperature" and "Needs testing" in the rendered table
      final startFinder = find.textContaining('Temperature');
      final endFinder = find.textContaining('0.5-0.7 (proposed)');
      expect(startFinder, findsOneWidget);
      expect(endFinder, findsOneWidget);

      final startRect = tester.getRect(startFinder);
      final endRect = tester.getRect(endFinder);

      // Drag-select across the table row with mouse pointer
      final gesture = await tester.startGesture(
        Offset(startRect.left + 2, startRect.center.dy),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveTo(Offset(endRect.right - 2, endRect.center.dy));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pumpAndSettle();

      // Press Ctrl+C
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(
        mockClipboard,
        isNotNull,
        reason: 'Ctrl+C must copy the selected table text to the clipboard',
      );
      expect(mockClipboard, contains('0.4'));

      // Focus the composer and press Ctrl+V
      await tester.tap(find.byKey(const ValueKey('test-composer')));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(composerCtrl.text, contains('0.4'));
    },
  );

  testWidgets(
    'Drag-selecting text in root SelectionArea (outside chat) -> Ctrl+C -> Ctrl+V into TextField works',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final ctrl = TextEditingController();
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: SelectionArea(
            child: Scaffold(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Settings Host Token Value 987654'),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextField(
                      key: const ValueKey('settings-input'),
                      controller: ctrl,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final textRect = tester.getRect(find.text('Settings Host Token Value 987654'));
      final g = await tester.startGesture(
        Offset(textRect.left + 2, textRect.center.dy),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 50));
      await g.moveTo(Offset(textRect.right - 2, textRect.center.dy));
      await tester.pump(const Duration(milliseconds: 50));
      await g.up();
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(mockClipboard, contains('Settings Host Token Value 987654'));

      await tester.tap(find.byKey(const ValueKey('settings-input')));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(ctrl.text, contains('Settings Host Token Value 987654'));
    },
  );

  testWidgets(
    'Windows Desktop: Composer has existing text + focus -> drag-select table -> Ctrl+C -> Ctrl+V works',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final scrollCtrl = ScrollController();
      final composerCtrl = AnticSlashTextEditingController(text: 'Check: ');
      final composerFocus = FocusNode();
      addTearDown(scrollCtrl.dispose);
      addTearDown(composerCtrl.dispose);
      addTearDown(composerFocus.dispose);

      const tableMarkdown = '''
| Parameter | Current Value |
| --- | --- |
| **Temperature** | 0.4 |
''';

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Column(
                children: [
                  Expanded(
                    child: AnticChatConversationView(
                      scrollController: scrollCtrl,
                      emptyText: 'No messages',
                      messages: const [
                        AnticChatMessageItem(
                          id: 'msg-win',
                          role: 'assistant',
                          content: tableMarkdown,
                          modelLabel: 'qwen3.5:4b',
                        ),
                      ],
                    ),
                  ),
                  SelectionContainer.disabled(
                    child: TextField(
                      key: const ValueKey('win-composer'),
                      controller: composerCtrl,
                      focusNode: composerFocus,
                    ),
                  ),
                ],
              ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Focus composer first (with existing text!)
      await tester.tap(find.byKey(const ValueKey('win-composer')));
      await tester.pumpAndSettle();
      expect(composerFocus.hasFocus, isTrue);

      // 2. Drag-select across the table row
      final startRect = tester.getRect(find.textContaining('Temperature'));
      final endRect = tester.getRect(find.textContaining('0.4'));
      final g = await tester.startGesture(
        Offset(startRect.left + 2, startRect.center.dy),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 50));
      await g.moveTo(Offset(endRect.right - 2, endRect.center.dy));
      await tester.pump(const Duration(milliseconds: 50));
      await g.up();
      await tester.pumpAndSettle();

      // 3. Ctrl+C
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(mockClipboard, contains('0.4'));

      // 4. Tap composer and Ctrl+V
      await tester.tap(find.byKey(const ValueKey('win-composer')));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(composerCtrl.text, contains('0.4'));

      // 5. Pressing Arrow Down / Arrow Up / Shift+Arrow Down MUST NOT throw
      // _OverridableContextAction mutual recursion or _TypeError!
      for (final key in const [
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
      ]) {
        await tester.sendKeyDownEvent(key);
        await tester.sendKeyUpEvent(key);
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
    },
  );
}
