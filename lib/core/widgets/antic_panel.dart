import 'package:material_ui/material_ui.dart';

import '../theme/antic_colors.dart';
import '../theme/antic_theme.dart';

/// The bordered obsidian container used for primary surfaces.
class AnticPanel extends StatelessWidget {
  const AnticPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Gap.xl),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AnticRadii.panel),
        border: Border.all(color: AnticColors.goldLine),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AnticColors.surfaceRaised, AnticColors.surface],
        ),
        boxShadow: [
          BoxShadow(
            color: AnticColors.gold.withValues(alpha: 0.07),
            blurRadius: 32,
            spreadRadius: 1,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 40,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Subtle obsidian backdrop: a faint gold wash at the top, patina at the
/// bottom. No imagery.
class AnticBackdrop extends StatelessWidget {
  const AnticBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AnticColors.obsidian,
        gradient: RadialGradient(
          center: Alignment(0, -1.1),
          radius: 1.2,
          colors: [Color(0xFF1B1F18), AnticColors.obsidian],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, 1.4),
            radius: 1.1,
            colors: [
              AnticColors.patina.withValues(alpha: 0.07),
              Colors.transparent,
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}

