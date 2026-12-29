import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/app_prefs_provider.dart';
import '../application/server/local_host_controller.dart';
import '../core/theme/antic_colors.dart';
import '../core/theme/antic_theme.dart';
import '../core/widgets/antic_keyboard_scroll.dart';
import '../core/widgets/antic_undo_redo.dart';
import '../infrastructure/platform/desktop_tray_service.dart';
import '../presentation/auth/web_auth_gate.dart';
import '../presentation/onboarding/onboarding_screen.dart';
import '../presentation/settings/app_settings_screen.dart';
import '../presentation/studio/agent_studio_screen.dart';
import '../presentation/studio/agent_workspace_screen.dart';
import 'routes.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.onboarding,
    routes: [
      GoRoute(
        path: AppRoutes.onboarding,
        pageBuilder: (context, state) =>
            _fade(state, const OnboardingScreen()),
      ),
      GoRoute(
        path: AppRoutes.settings,
        pageBuilder: (context, state) =>
            _fade(state, const AppSettingsScreen()),
      ),
      GoRoute(
        path: AppRoutes.workspacePattern,
        pageBuilder: (context, state) => _fade(
          state,
          AgentStudioScreen(workspaceId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: AppRoutes.agentWorkspacePattern,
        pageBuilder: (context, state) => _fade(
          state,
          AgentWorkspaceScreen(
            workspaceId: state.pathParameters['id']!,
            agentId: state.pathParameters['agentId']!,
          ),
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

CustomTransitionPage<void> _fade(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      // Do NOT wrap the entire route in a blanket SelectionArea: nesting
      // SelectionArea above AnticChatConversationView / DiffViewer's inner
      // SelectionArea causes Flutter's _OverridableContextAction mutual
      // recursion + _TypeError on Arrow Down/Up keys and freezes the UI.
      child: child,
      transitionDuration: AnticMotion.medium,
      reverseTransitionDuration: AnticMotion.fast,
      transitionsBuilder: (context, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: AnticMotion.curve),
        child: child,
      ),
    );

class AnticApp extends ConsumerWidget {
  const AnticApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(appPrefsProvider);
    AnticColors.apply(prefs.activePalette);
    return MaterialApp.router(
      title: 'ANTIC',
      debugShowCheckedModeBanner: false,
      theme: AnticTheme.fromPalette(prefs.lightPalette),
      darkTheme: AnticTheme.fromPalette(prefs.darkPalette),
      themeMode: prefs.themeMode,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => _DesktopTrayBinder(
        child: AnticGlobalKeyboardScroll(
          child: AnticUndoRedoScope(
            child: WebAuthGate(child: child ?? const SizedBox.shrink()),
          ),
        ),
      ),
    );
  }
}

class _DesktopTrayBinder extends ConsumerStatefulWidget {
  const _DesktopTrayBinder({required this.child});
  final Widget child;

  @override
  ConsumerState<_DesktopTrayBinder> createState() => _DesktopTrayBinderState();
}

class _DesktopTrayBinderState extends ConsumerState<_DesktopTrayBinder> {
  late final DesktopTrayService _tray;

  @override
  void initState() {
    super.initState();
    _tray = createDesktopTrayService();
    _tray.init(
      shouldMinimizeToTrayOnClose: () =>
          ref.read(localHostControllerProvider).minimizeToTrayOnClose,
      onQuitRequested: () =>
          ref.read(localHostControllerProvider.notifier).shutdownAll(),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<LocalHostState>(localHostControllerProvider, (prev, next) {
      if (prev != null &&
          prev.serverRunning == next.serverRunning &&
          prev.port == next.port &&
          prev.publicUrl == next.publicUrl) {
        return;
      }
      _tray.updateStatus(
        serverRunning: next.serverRunning,
        port: next.port,
        publicUrl: next.publicUrl,
      );
    });
    return widget.child;
  }
}
