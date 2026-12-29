import 'package:material_ui/material_ui.dart';

import '../theme/antic_colors.dart';
import '../theme/antic_theme.dart';

/// Theme-aware primary panel container (deep black in dark mode, clean white
/// in light mode, subtle accent border).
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
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AnticRadii.panel),
        color: cs.surface,
        border: Border.all(color: cs.outline),
        boxShadow: [
          BoxShadow(
            color: cs.primary.withValues(alpha: isDark ? 0.04 : 0.06),
            blurRadius: 24,
          ),
          BoxShadow(
            color: AnticColors.shadow,
            blurRadius: isDark ? 36 : 22,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Theme-aware application backdrop shared DRY across Web, Desktop,
/// Model Playground, and Agent Studio panels so gradients look identical
/// everywhere (explicit stops + opaque alpha-blended colors for Skia/CanvasKit parity).
class AnticBackdrop extends StatelessWidget {
  const AnticBackdrop({super.key, required this.child});

  final Widget child;

  static BoxDecoration decoration(BuildContext context, {BorderRadius? borderRadius}) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final bg = theme.scaffoldBackgroundColor;
    final tint = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.14 : 0.08),
      bg,
    );
    return BoxDecoration(
      color: bg,
      borderRadius: borderRadius,
      gradient: RadialGradient(
        center: const Alignment(0, -1.15),
        radius: 1.15,
        stops: const [0.0, 0.55, 1.0],
        colors: [
          tint,
          Color.lerp(tint, bg, 0.55)!,
          bg,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: DecoratedBox(
        decoration: decoration(context),
        child: child,
      ),
    );
  }
}
