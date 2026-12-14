import 'package:material_ui/material_ui.dart';

import '../../core/layout/screen_tier.dart';
import '../../core/theme/antic_theme.dart';
import '../../core/widgets/antic_brand.dart';
import '../../core/widgets/antic_panel.dart';
import 'widgets/workspace_manager_panel.dart';
import 'widgets/workspace_tile.dart';

/// Initial launch experience: brand header above a single workspace manager.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  static const double _maxPanelWidth = 760;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnticBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final tier = ScreenTier.of(box.maxWidth);
              final orientation = MediaQuery.orientationOf(context);
              final compact = tier.isCompact(orientation);
              final textScale = MediaQuery.textScalerOf(context).scale(1);
              final rowExtent = WorkspaceTile.extentFor(
                compact: compact,
                textScale: textScale,
              );

              // Fit the list into the remaining viewport height (no height
              // breakpoints: short screens get a shorter list, then scroll).
              final brandHeight = 96 * tier.brandScale * textScale.clamp(1, 1.4);
              final chrome = (compact ? 240 : 196) * textScale.clamp(1, 1.4);
              final available =
                  box.maxHeight - brandHeight - chrome - Gap.xxl * 2;
              final listHeight = available.clamp(
                rowExtent * 3,
                rowExtent * (compact ? 6 : 5.6),
              );

              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: tier.horizontalPadding,
                  vertical: compact ? Gap.lg : Gap.xxl,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: box.maxHeight - (compact ? Gap.lg : Gap.xxl) * 2,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnticBrand(scale: tier.brandScale),
                        SizedBox(height: compact ? Gap.xl : Gap.xxl),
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
              );
            },
          ),
        ),
      ),
    );
  }
}

