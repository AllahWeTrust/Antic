import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/core/widgets/antic_keyboard_scroll.dart';
import 'package:antic/domain/runtime/managed_runtime.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:antic/presentation/settings/app_settings_screen.dart';
import 'package:antic/presentation/studio/widgets/shared_chat_widgets.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _MemPrefs implements AppPrefsStore {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
}

void main() {
  testWidgets('1: Scrolls plain SingleChildScrollView on PageDown/PageUp', (tester) async {
    final ctrl = ScrollController();
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => AnticGlobalKeyboardScroll(
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: ctrl,
            child: Column(
              children: [
                for (var i = 0; i < 40; i++)
                  SizedBox(height: 80, child: Text('Row $i')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(ctrl.offset, 0.0);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(ctrl.offset, greaterThan(200.0));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageUp);
    await tester.pumpAndSettle();
    expect(ctrl.offset, closeTo(0.0, 1.0));

    // Home / End jump to top / bottom across any scrollable.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.end);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(ctrl.offset, closeTo(ctrl.position.maxScrollExtent, 1.0));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.home);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(ctrl.offset, closeTo(0.0, 1.0));
  });

  testWidgets('2: Scrolls real AppSettingsScreen pushed via GoRouter over another route, even with TextField focused', (tester) async {
    final prefs = _MemPrefs();
    final mgr = ManagedRuntimeManager(dio: Dio(), prefsStore: prefs);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  ElevatedButton(
                    onPressed: () => context.push('/settings'),
                    child: const Text('Open Settings'),
                  ),
                  for (var i = 0; i < 30; i++)
                    SizedBox(height: 80, child: Text('Home $i')),
                ],
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) => const AppSettingsScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPrefsStoreProvider.overrideWithValue(prefs),
          managedRuntimeManagerProvider.overrideWithValue(mgr),
          managedRuntimeStateProvider.overrideWith(
            (ref) => Stream.value(const ManagedRuntimeState()),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => AnticGlobalKeyboardScroll(
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Navigate to AppSettingsScreen (leaving Home route underneath in Navigator).
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    expect(find.text('App Settings'), findsAtLeastNWidgets(1));

    final settingsScrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(AppSettingsScreen),
        matching: find.byType(Scrollable),
      ).first,
    );
    expect(settingsScrollable.position.pixels, 0.0);

    // 2a: Normal browsing (nothing focused) — PageDown then PageUp returns to 0.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(settingsScrollable.position.pixels, greaterThan(200.0));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageUp);
    await tester.pumpAndSettle();
    expect(settingsScrollable.position.pixels, closeTo(0.0, 1.0));

    // 2b: Even with the User Name TextField focused — PageDown & PageUp scroll!
    final tf = find.byType(TextField).first;
    await tester.tap(tf);
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    final afterDown = settingsScrollable.position.pixels;
    expect(afterDown, greaterThan(200.0));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageUp);
    await tester.pumpAndSettle();
    expect(settingsScrollable.position.pixels, lessThan(afterDown));
  });

  testWidgets('3: Scrolls open modal dialog on top of a scrollable page', (tester) async {
    final bgCtrl = ScrollController();
    final dlgCtrl = ScrollController();
    addTearDown(bgCtrl.dispose);
    addTearDown(dlgCtrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => AnticGlobalKeyboardScroll(
          child: child ?? const SizedBox.shrink(),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: SingleChildScrollView(
              controller: bgCtrl,
              child: Column(
                children: [
                  ElevatedButton(
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder: (_) => Dialog(
                          child: SizedBox(
                            width: 400,
                            height: 300,
                            child: ListView.builder(
                              controller: dlgCtrl,
                              itemCount: 40,
                              itemBuilder: (_, i) =>
                                  SizedBox(height: 50, child: Text('Dlg $i')),
                            ),
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Modal'),
                  ),
                  for (var i = 0; i < 40; i++)
                    SizedBox(height: 80, child: Text('Bg $i')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Modal'));
    await tester.pumpAndSettle();

    // Hover over the dialog and press PageDown.
    final dlgCenter = tester.getCenter(find.byType(Dialog));
    final gesture = await tester.createGesture();
    await gesture.addPointer(location: dlgCenter);
    await gesture.moveTo(dlgCenter);
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();

    expect(dlgCtrl.offset, greaterThan(100.0));
    expect(bgCtrl.offset, 0.0);
  });

  testWidgets('4: Model-chat layout (sidebar + SelectionArea ListView + inner thinking scroll + composer TextField) scrolls main chat when inner/sidebar is at edge', (tester) async {
    final sidebarCtrl = ScrollController();
    final chatCtrl = ScrollController();
    final innerCtrl = ScrollController();
    addTearDown(sidebarCtrl.dispose);
    addTearDown(chatCtrl.dispose);
    addTearDown(innerCtrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => AnticGlobalKeyboardScroll(
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 200,
                child: ListView.builder(
                  controller: sidebarCtrl,
                  itemCount: 30,
                  itemBuilder: (_, i) => SizedBox(height: 44, child: Text('Chat $i')),
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: AnticKeyboardScrollScope(
                        controller: chatCtrl,
                        builder: (context, sc) => SelectionArea(
                          child: ListView.builder(
                            controller: sc,
                            itemCount: 25,
                            itemBuilder: (_, i) => i == 0
                                ? SizedBox(
                                    height: 120,
                                    child: SingleChildScrollView(
                                      controller: innerCtrl,
                                      child: Column(
                                        children: [
                                          for (var j = 0; j < 10; j++)
                                            SizedBox(height: 30, child: Text('Think $j')),
                                        ],
                                      ),
                                    ),
                                  )
                                : SizedBox(height: 90, child: Text('Message $i')),
                          ),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: TextField(
                        decoration: InputDecoration(hintText: 'Ask model...'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Focus the composer TextField (like in Model Chat).
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    // Press PageDown -> main chat ListView scrolls down!
    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(chatCtrl.offset, greaterThan(200.0));

    // Move pointer over sidebar (which is at offset 0) and press PageUp:
    // sidebar cannot scroll up further, so it MUST fall through and scroll chatCtrl up!
    final sidebarCenter = tester.getCenter(find.text('Chat 1'));
    final g = await tester.createGesture();
    await g.addPointer(location: sidebarCenter);
    await g.moveTo(sidebarCenter);
    await tester.pump();

    final beforeUp = chatCtrl.offset;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.pageUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.pageUp);
    await tester.pumpAndSettle();
    expect(chatCtrl.offset, lessThan(beforeUp));
  });

  testWidgets(
    '5: Ctrl+A selects entire chat (not empty composer hint) and Ctrl+C copies full chat transcript',
    (tester) async {
      final scrollCtrl = ScrollController();
      final draftCtrl = TextEditingController();
      addTearDown(scrollCtrl.dispose);
      addTearDown(draftCtrl.dispose);

      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final draftFocus = FocusNode();
      addTearDown(draftFocus.dispose);

      final msgs = <AnticChatMessageItem>[
        for (var i = 1; i <= 20; i++)
          AnticChatMessageItem(
            id: 'm-$i',
            role: i.isOdd ? 'user' : 'assistant',
            modelLabel: i.isOdd ? '' : 'qwen3.5:4b',
            content: i.isOdd ? 'User message #$i' : 'Assistant reply #$i',
          ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: SelectionArea(
            child: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: AnticChatConversationView(
                      scrollController: scrollCtrl,
                      messages: msgs,
                      emptyText: 'Empty',
                    ),
                  ),
                  AnticChatComposer(
                    controller: draftCtrl,
                    focusNode: draftFocus,
                    hintText: 'Ask qwen3.5:4b anything…',
                    onSend: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Focus the empty composer TextField (exact scenario where Ctrl+A used
      // to highlight "Ask qwen3.5:4b anything…" instead of the chat!).
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(copiedText, isNotNull);
      expect(copiedText, contains('User message #1'));
      expect(copiedText, contains('Assistant reply #20'));
      expect(copiedText, isNot(contains('Ask qwen3.5:4b anything')));
    },
  );
}
