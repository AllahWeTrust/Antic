import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../application/app_prefs_provider.dart';
import '../../core/layout/responsive_scale.dart';
import '../../core/theme/antic_theme.dart';
import '../../core/widgets/antic_brand.dart';
import '../../core/widgets/antic_button.dart';
import '../../core/widgets/antic_keyboard_scroll.dart';
import '../../core/widgets/antic_panel.dart';
import '../auth/web_auth_gate.dart';
import 'widgets/workspace_manager_panel.dart';
import 'widgets/workspace_tile.dart';

/// Initial launch experience: brand header above a single workspace manager.
/// On first run (when profile name isn't set yet), prompts for the user's name.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  static const double _maxPanelWidth = 760;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(appPrefsProvider);
    final prefsCtrl = ref.read(appPrefsProvider.notifier);

    return Scaffold(
      body: AnticBackdrop(
        child: SafeArea(
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, box) {
                  final rs = ResponsiveScale.fromSize(
                    box.biggest,
                    MediaQuery.orientationOf(context),
                  );
                  final compact = box.maxWidth < 620;
                  final textScale = MediaQuery.textScalerOf(context).scale(1);
                  final rowExtent = WorkspaceTile.extentFor(
                    compact: compact,
                    textScale: textScale,
                  );

                  final brandScale = (rs.tier.brandScale * rs.scale).clamp(
                    0.48,
                    1.15,
                  );
                  final brandHeight = 104 * brandScale;
                  final vPad = rs.gap(compact ? Gap.md : Gap.lg);
                  final brandGap = rs.gap(compact ? Gap.md : Gap.lg);
                  final panelChrome = compact ? 268.0 : 226.0;
                  final available =
                      box.maxHeight -
                      brandHeight -
                      brandGap -
                      panelChrome -
                      vPad * 2;
                  final minListH = rs.isShortViewport
                      ? rowExtent * 1.6
                      : rowExtent * 2.2;
                  final listHeight = available.clamp(
                    minListH,
                    rowExtent * (compact ? 5.5 : 5.2),
                  );

                  return AnticKeyboardScrollScope(
                    builder: (context, scrollCtrl) => SingleChildScrollView(
                      controller: scrollCtrl,
                      padding: EdgeInsets.symmetric(
                        horizontal: rs.gap(rs.tier.horizontalPadding),
                        vertical: vPad,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: (box.maxWidth -
                                  rs.gap(rs.tier.horizontalPadding) * 2)
                              .clamp(0.0, double.infinity),
                          minHeight: (box.maxHeight - vPad * 2).clamp(
                            0.0,
                            double.infinity,
                          ),
                        ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnticBrand(scale: brandScale),
                            SizedBox(height: brandGap),
                            if (prefs.needsProfileSetup)
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 420,
                                ),
                                child: _FirstRunProfileCard(
                                  onSave: prefsCtrl.setProfileName,
                                ),
                              )
                            else
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: _maxPanelWidth,
                                ),
                                child: WorkspaceManagerPanel(
                                  compact: compact,
                                  listHeight: listHeight,
                                  rowExtent: rowExtent,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    ),
                  );
                },
              ),
              // Subtle Dark / Light theme switch (+ Sign Out on Web) in the top-right corner
              Positioned(
                top: 10,
                right: 12,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: prefs.themeMode == ThemeMode.dark
                          ? 'Switch to Light theme'
                          : 'Switch to Dark theme',
                      child: IconButton(
                        key: const ValueKey('onboarding-theme-toggle'),
                        onPressed: () => prefsCtrl.setThemeMode(
                          prefs.themeMode == ThemeMode.dark
                              ? ThemeMode.light
                              : ThemeMode.dark,
                        ),
                        icon: Icon(
                          prefs.themeMode == ThemeMode.dark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          size: 19,
                        ),
                      ),
                    ),
                    if (ref.watch(webAuthSessionProvider).authenticated)
                      Tooltip(
                        message: 'Sign Out',
                        child: IconButton(
                          key: const ValueKey('onboarding-sign-out'),
                          onPressed: () =>
                              ref.read(webAuthSessionProvider.notifier).signOut(),
                          icon: const Icon(Icons.logout_rounded, size: 19),
                        ),
                      ),
                  ],
                ),
              ),
              // Global App Settings button in the bottom-right corner
              Positioned(
                bottom: 12,
                right: 14,
                child: Tooltip(
                  message: 'App Settings',
                  child: IconButton(
                    key: const ValueKey('onboarding-settings'),
                    onPressed: () => context.push(AppRoutes.settings),
                    icon: const Icon(Icons.settings_outlined, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FirstRunProfileCard extends StatefulWidget {
  const _FirstRunProfileCard({required this.onSave});

  final Future<void> Function(String name) onSave;

  @override
  State<_FirstRunProfileCard> createState() => _FirstRunProfileCardState();
}

class _FirstRunProfileCardState extends State<_FirstRunProfileCard> {
  final _name = TextEditingController(text: 'Adam');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnticPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Welcome to ANTIC',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: Gap.xs),
          Text(
            'Enter your name so your agents know who they are working with. '
            'You can update your profile anytime in Settings.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: Gap.lg),
          TextField(
            key: const ValueKey('first-run-profile-name'),
            controller: _name,
            autofocus: true,
            onSubmitted: (v) => widget.onSave(v),
            decoration: const InputDecoration(
              labelText: 'Your name',
              hintText: 'Adam',
              prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
            ),
          ),
          const SizedBox(height: Gap.lg),
          AnticButton(
            key: const ValueKey('first-run-profile-continue'),
            label: 'Continue',
            icon: Icons.arrow_forward_rounded,
            expand: true,
            onPressed: () => widget.onSave(_name.text),
          ),
        ],
      ),
    );
  }
}
