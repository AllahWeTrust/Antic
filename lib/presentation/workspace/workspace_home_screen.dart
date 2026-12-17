import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../application/workspace/opened_workspace.dart';
import '../../core/layout/screen_tier.dart';
import '../../core/theme/antic_colors.dart';
import '../../core/theme/antic_theme.dart';
import '../../core/widgets/antic_brand.dart';
import '../../core/widgets/antic_button.dart';
import '../../core/widgets/antic_keyboard_scroll.dart';
import '../../core/widgets/antic_panel.dart';
import '../../core/widgets/deployment_style.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';

/// Shell for an opened workspace. Agent Studio will live here; for now it
/// shows the workspace identity and a "Coming soon" placeholder.
class WorkspaceHomeScreen extends ConsumerWidget {
  const WorkspaceHomeScreen({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(openedWorkspaceProvider(workspaceId));
    final tier = ScreenTier.fromContext(context);

    return Scaffold(
      body: AnticBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              _TopBar(tier: tier),
              Expanded(
                child: workspace.when(
                  data: (ws) => _Body(workspace: ws, tier: tier),
                  loading: () => const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  error: (e, _) => _NotFound(message: '$e'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.tier});

  final ScreenTier tier;

  @override
  Widget build(BuildContext context) {
    final compact = tier == ScreenTier.phone;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tier.horizontalPadding,
        vertical: Gap.md,
      ),
      child: Row(
        children: [
          const AnticBrand(scale: 0.62, showTagline: false),
          const Spacer(),
          AnticButton(
            key: const ValueKey('switch-workspace'),
            label: compact ? 'Switch' : 'Switch workspace',
            icon: Icons.swap_horiz_rounded,
            variant: AnticButtonVariant.outline,
            onPressed: () => context.go(AppRoutes.onboarding),
          ),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.workspace, required this.tier});

  final Workspace workspace;
  final ScreenTier tier;

  @override
  Widget build(BuildContext context) {
    final ws = workspace;
    return AnticKeyboardScrollScope(
      builder: (context, scrollCtrl) => SingleChildScrollView(
        controller: scrollCtrl,
        padding: EdgeInsets.symmetric(
          horizontal: tier.horizontalPadding,
          vertical: Gap.xl,
        ),
        child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ws.name,
                key: const ValueKey('workspace-name'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AnticTheme.displayFont,
                  fontSize: tier == ScreenTier.phone ? 26 : 34,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.marble,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: Gap.md),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Gap.md,
                runSpacing: Gap.sm,
                children: [
                  DeploymentBadge(ws.deployment),
                  ConnectionIndicator(ws.status),
                ],
              ),
              const SizedBox(height: Gap.sm),
              SelectableText(
                ws.location,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AnticColors.textSecondary,
                ),
              ),
              const SizedBox(height: Gap.xxl),
              AnticPanel(
                child: Column(
                  children: [
                    Icon(
                      Icons.hourglass_empty_rounded,
                      color: AnticColors.gold,
                      size: 28,
                    ),
                    const SizedBox(height: Gap.md),
                    Text(
                      'Coming soon',
                      key: const ValueKey('coming-soon'),
                      style: TextStyle(
                        fontFamily: AnticTheme.displayFont,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.gold,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    Text(
                      ws.isRemote && ws.status != ConnectionStatus.online
                          ? 'Agent Studio is under construction. This remote '
                                'workspace is not connected yet.'
                          : 'Agent Studio for this workspace is under construction.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AnticColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Gap.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, color: AnticColors.danger),
            const SizedBox(height: Gap.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: AnticColors.textSecondary),
            ),
            const SizedBox(height: Gap.lg),
            AnticButton(
              label: 'Back to workspaces',
              variant: AnticButtonVariant.outline,
              onPressed: () => context.go(AppRoutes.onboarding),
            ),
          ],
        ),
      ),
    );
  }
}
