import 'package:material_ui/material_ui.dart';

import '../../application/app_prefs_provider.dart';

/// Dynamic ANTIC Design System color tokens.
///
/// Every color in the UI reads from the currently active Dark or Light
/// [AnticPaletteColors]. No UI color is hardcoded.
abstract final class AnticColors {
  static AnticPaletteColors _active = AnticPalettePresets.darkEmerald;

  static AnticPaletteColors get active => _active;

  static void apply(AnticPaletteColors palette) {
    _active = palette;
  }

  /// Registers a dependency on the active [Theme] so widgets rebuild live
  /// whenever the user changes theme mode or any palette color.
  static AnticPaletteColors of(BuildContext context) {
    Theme.of(context);
    return _active;
  }

  static bool get isDark => _active.isDark;

  // Core surfaces
  static Color get canvasBlack => _active.background;
  static Color get obsidian => _active.surface;
  static Color get surface => _active.surface;
  static Color get surfaceRaised => _active.surfaceRaised;
  static Color get surfaceInput => _active.surfaceInput;
  static Color get surfaceHover => _active.surfaceHover;

  // Primary brand & interactive tones
  static Color get emerald => _active.primary;
  static Color get deepEmerald => _active.primaryDeep;
  static Color get softEmerald => _active.primarySoft;
  static Color get mutedEmerald => _active.primaryMuted;
  static Color get onPrimary => _active.onPrimary;

  // Borders
  static Color get hairline => _active.border;
  static Color get emeraldLine => _active.primary.withValues(alpha: 0.62);
  static Color get mutedEmeraldLine =>
      _active.primaryMuted.withValues(alpha: 0.85);

  // Typography & icons
  static Color get textPrimary => _active.textPrimary;
  static Color get textSecondary => _active.textSecondary;
  static Color get textMuted => _active.textMuted;

  // Accent / heritage tones (user-configurable per theme)
  static Color get heritageGold => _active.accent;
  static Color get heritageBronze => _active.accentDeep;
  static Color get heritageMarble => _active.textPrimary;

  // Semantic status / auxiliary
  static Color get steel => Color.lerp(_active.primary, _active.textSecondary, 0.45)!;
  static Color get steelBright => Color.lerp(steel, _active.textPrimary, 0.30)!;
  static Color get warning => _active.accent;
  static Color get danger => _active.danger;
  static Color get shadow => _active.shadow;
  static Color get barrier => _active.barrier;

  // Legacy aliases mapped dynamically to the active palette
  static Color get marble => textPrimary;
  static Color get gold => emerald;
  static Color get goldLine => emeraldLine;
  static Color get patina => deepEmerald;
  static Color get patinaBright => softEmerald;
  static Color get patinaLine => mutedEmeraldLine;
  static Color get steelLine => steel.withValues(alpha: 0.42);
}
