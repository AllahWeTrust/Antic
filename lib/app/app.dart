import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/antic_theme.dart';
import '../presentation/onboarding/onboarding_screen.dart';
import '../presentation/workspace/workspace_home_screen.dart';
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
        path: AppRoutes.workspacePattern,
        pageBuilder: (context, state) => _fade(
          state,
          WorkspaceHomeScreen(workspaceId: state.pathParameters['id']!),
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
    return MaterialApp.router(
      title: 'ANTIC',
      debugShowCheckedModeBanner: false,
      theme: AnticTheme.dark(),
      darkTheme: AnticTheme.dark(),
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
