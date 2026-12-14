import 'package:material_ui/material_ui.dart';

/// Width-only responsive tiers (worst-case aspect ratio per tier):
///
/// | Tier       | Width        | Typical |
/// |------------|--------------|---------|
/// | phone      | < 444        | 9:16    |
/// | tablet     | 444 – 665    | 9:16 / 16:9 (tilted phone) |
/// | laptop     | 666 – 1023   | 9:16 / 21:9 (tilted tablet) |
/// | desktop    | 1024 – 1999  | 21:9    |
/// | ultrawide  | ≥ 2000       | 32:9    |
///
/// Height is never used as a breakpoint; short viewports scroll instead of
/// clipping.
enum ScreenTier {
  phone,
  tablet,
  laptop,
  desktop,
  ultrawide;

  static ScreenTier of(double width) {
    if (width < 444) return phone;
    if (width < 666) return tablet;
    if (width < 1024) return laptop;
    if (width < 2000) return desktop;
    return ultrawide;
  }

  static ScreenTier fromContext(BuildContext context) =>
      of(MediaQuery.sizeOf(context).width);

  /// Stacked, touch-first layout (phones and portrait tablets).
  bool isCompact(Orientation orientation) =>
      this == phone || (this == tablet && orientation == Orientation.portrait);

  double get horizontalPadding => switch (this) {
    phone => 12,
    tablet => 20,
    laptop => 32,
    desktop || ultrawide => 48,
  };

  /// Brand header scale.
  double get brandScale => switch (this) {
    phone => 0.82,
    tablet => 0.9,
    laptop || desktop => 1,
    ultrawide => 1.15,
  };
}

