import 'package:material_ui/material_ui.dart';

import '../../application/app_prefs_provider.dart';

/// Spacing scale (4-pt grid).
abstract final class Gap {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class AnticRadii {
  static const double control = 10;
  static const double panel = 18;
  static const double pill = 999;
}

abstract final class AnticMotion {
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration medium = Duration(milliseconds: 240);
  static const Curve curve = Curves.easeOutCubic;
}

abstract final class AnticTheme {
  static const String displayFont = 'Cinzel';

  static ThemeData fromPalette(AnticPaletteColors palette) {
    final brightness = palette.isDark ? Brightness.dark : Brightness.light;
    final primary = palette.primary;
    final secondary = palette.accent;
    final tertiary = palette.primarySoft;

    final bg = palette.background;
    final surface = palette.surface;
    final surfaceRaised = palette.surfaceRaised;
    final inputFill = palette.surfaceInput;
    final onSurface = palette.textPrimary;
    final textSec = palette.textSecondary;
    final textMut = palette.textMuted;
    final borderCol = palette.border;
    final onPrimary = palette.onPrimary;
    final danger = palette.danger;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: onPrimary,
      secondary: secondary,
      onSecondary: onSurface,
      tertiary: tertiary,
      onTertiary: onPrimary,
      error: danger,
      onError: onPrimary,
      surface: surface,
      onSurface: onSurface,
      surfaceContainerHighest: surfaceRaised,
      outline: borderCol,
      outlineVariant: primary.withValues(alpha: 0.35),
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      visualDensity: VisualDensity.standard,
      splashFactory: NoSplash.splashFactory,
    );

    final text = base.textTheme.apply(
      bodyColor: onSurface,
      displayColor: onSurface,
    );

    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AnticRadii.control),
      borderSide: BorderSide(color: c, width: w),
    );

    return base.copyWith(
      textTheme: text.copyWith(
        titleMedium: text.titleMedium?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
        bodyMedium: text.bodyMedium?.copyWith(fontSize: 14),
        bodySmall: text.bodySmall?.copyWith(fontSize: 12.5, color: textSec),
        labelLarge: text.labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.1,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: inputFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Gap.md,
          vertical: 13,
        ),
        hintStyle: TextStyle(color: textMut),
        labelStyle: TextStyle(color: textSec),
        floatingLabelStyle: TextStyle(color: primary),
        prefixIconColor: textSec,
        suffixIconColor: textSec,
        border: border(borderCol),
        enabledBorder: border(borderCol),
        focusedBorder: border(primary.withValues(alpha: 0.75), 1.2),
        errorBorder: border(danger.withValues(alpha: 0.7)),
        focusedErrorBorder: border(danger, 1.2),
        errorStyle: TextStyle(color: danger, fontSize: 12),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primary,
        selectionColor: primary.withValues(alpha: 0.25),
        selectionHandleColor: primary,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? onPrimary
              : textSec,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? primary
              : surfaceRaised,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? primary
              : borderCol,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: borderCol,
        thumbColor: tertiary,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceRaised,
        selectedColor: primary.withValues(alpha: 0.2),
        side: BorderSide(color: borderCol),
        labelStyle: TextStyle(color: onSurface, fontSize: 12.5),
      ),
      focusColor: primary.withValues(alpha: 0.14),
      hoverColor: primary.withValues(alpha: 0.10),
      highlightColor: primary.withValues(alpha: 0.08),
      splashColor: Colors.transparent,
      dividerTheme: DividerThemeData(color: borderCol, thickness: 1, space: 1),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: surfaceRaised,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: borderCol),
        ),
        textStyle: TextStyle(color: onSurface, fontSize: 12),
        waitDuration: const Duration(milliseconds: 500),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(textSec.withValues(alpha: 0.28)),
        radius: const Radius.circular(8),
        thickness: const WidgetStatePropertyAll(4),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceRaised,
        contentTextStyle: TextStyle(color: onSurface),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AnticRadii.control),
          side: BorderSide(color: borderCol),
        ),
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final p in TargetPlatform.values)
            p: const FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}
