import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/antic_colors.dart';
import '../../core/theme/antic_theme.dart';
import '../../core/widgets/antic_brand.dart';
import '../../core/widgets/antic_panel.dart';
import '../studio/widgets/studio_settings_view.dart';

/// Standalone route for global ANTIC application settings, reachable from
/// the onboarding screen's bottom-right Settings button.
class AppSettingsScreen extends StatelessWidget {
  const AppSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Scaffold(
      body: AnticBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                color: AnticColors.obsidian.withValues(alpha: 0.85),
                child: Row(
                  children: [
                    IconButton(
                      key: const ValueKey('settings-back'),
                      tooltip: 'Back to Workspaces',
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(AppRoutes.onboarding);
                        }
                      },
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        size: 19,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const AnticBrand(scale: 0.34),
                    const SizedBox(width: 10),
                    Text(
                      'App Settings',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              const Expanded(child: StudioSettingsView()),
            ],
          ),
        ),
      ),
    );
  }
}
