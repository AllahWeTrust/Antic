import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'screen_tier.dart';

/// Scales typography, spacing, and chrome relative to the 5 width tiers and
/// each tier's worst-case aspect-ratio height so 100% of content remains
/// visible with zero clipping across 250px..3000px+.
///
/// Mirrors the width-only 5-tier worst-case aspect-ratio system:
/// - Tier 1 (<444):        9:16  (360px = 1.0, down to 250px = 0.69)
/// - Tier 2 (444–665):     9:16 portrait / 16:9 landscape (min H ~206)
/// - Tier 3 (666–1023):    9:16 portrait / 21:9 landscape (min H ~213)
/// - Tier 4 (1024–1999):   21:9  (min H ~367, full 1.0 at 1440px+)
/// - Tier 5 (2000+):       32:9  (min H ~491, full 1.0 at 2860px+)
class ResponsiveScale {
  const ResponsiveScale._({
    required this.tier,
    required this.orientation,
    required this.size,
    required this.scale,
  });

  final ScreenTier tier;
  final Orientation orientation;
  final Size size;

  /// Multiplier relative to 16px base (typically 0.62 .. 1.05).
  final double scale;

  bool get isCompact => tier.isCompact(orientation);
  bool get isShortViewport => size.height < 420;
  bool get isDesktopWide => size.width >= 1024 && size.height >= 420;

  double sp(double base) => base * scale;
  double gap(double base) => math.max(2.0, base * scale);

  static ResponsiveScale of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final orientation = MediaQuery.orientationOf(context);
    return fromSize(size, orientation);
  }

  static ResponsiveScale fromSize(Size size, Orientation orientation) {
    final w = size.width;
    final h = size.height;
    final tier = ScreenTier.of(w);
    final landscape = orientation == Orientation.landscape;

    // Width-tier base scale (mirrors root rem scale).
    double widthScale;
    switch (tier) {
      case ScreenTier.phone:
        widthScale = (w / 360.0).clamp(0.625, 1.0);
      case ScreenTier.tablet:
        widthScale = landscape ? (w * 0.0148 / 16.0).clamp(0.55, 0.78) : 1.0;
      case ScreenTier.laptop:
        widthScale = landscape ? (w * 0.0105 / 16.0).clamp(0.58, 0.85) : 1.0;
      case ScreenTier.desktop:
        widthScale = (w / 1440.0).clamp(0.75, 1.0);
      case ScreenTier.ultrawide:
        widthScale = (w * 0.0056 / 16.0).clamp(0.82, 1.05);
    }

    // Clamp gently against worst-case short landscape heights (e.g. 444x206,
    // 666x213, 1024x367) so headers/chrome never crush the main canvas.
    final heightScale = (h / 520.0).clamp(0.62, 1.0);
    final combined = math.min(widthScale, heightScale).clamp(0.60, 1.05);

    return ResponsiveScale._(
      tier: tier,
      orientation: orientation,
      size: size,
      scale: combined,
    );
  }
}
