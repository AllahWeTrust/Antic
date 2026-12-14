import 'package:material_ui/material_ui.dart';

import 'antic_colors.dart';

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

  static ThemeData dark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AnticColors.gold,
      onPrimary: AnticColors.obsidian,
      secondary: AnticColors.patina,
      onSecondary: AnticColors.marble,
      tertiary: AnticColors.steel,
      onTertiary: AnticColors.obsidian,
      error: AnticColors.danger,
      onError: AnticColors.obsidian,
      surface: AnticColors.surface,
      onSurface: AnticColors.marble,
      surfaceContainerHighest: AnticColors.surfaceRaised,
      outline: AnticColors.hairline,
      outlineVariant: AnticColors.hairline,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AnticColors.obsidian,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
    );

    final text = base.textTheme.apply(
      bodyColor: AnticColors.textPrimary,
      displayColor: AnticColors.textPrimary,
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
        bodySmall: text.bodySmall?.copyWith(
          fontSize: 12.5,
          color: AnticColors.textSecondary,
        ),
        labelLarge: text.labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.1,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: AnticColors.obsidian.withValues(alpha: 0.6),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Gap.md,
          vertical: 13,
        ),
        hintStyle: const TextStyle(color: AnticColors.textMuted),
        labelStyle: const TextStyle(color: AnticColors.textSecondary),
        floatingLabelStyle: const TextStyle(color: AnticColors.gold),
        prefixIconColor: AnticColors.textSecondary,
        suffixIconColor: AnticColors.textSecondary,
        border: border(AnticColors.hairline),
        enabledBorder: border(AnticColors.hairline),
        focusedBorder: border(AnticColors.goldLine, 1.2),
        errorBorder: border(AnticColors.danger.withValues(alpha: 0.7)),
        focusedErrorBorder: border(AnticColors.danger, 1.2),
        errorStyle: const TextStyle(color: AnticColors.danger, fontSize: 12),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AnticColors.gold,
        selectionColor: AnticColors.gold.withValues(alpha: 0.3),
        selectionHandleColor: AnticColors.gold,
      ),
      focusColor: AnticColors.gold.withValues(alpha: 0.12),
      hoverColor: AnticColors.marble.withValues(alpha: 0.04),
      highlightColor: AnticColors.gold.withValues(alpha: 0.06),
      splashColor: AnticColors.gold.withValues(alpha: 0.08),
      dividerTheme: const DividerThemeData(
        color: AnticColors.hairline,
        thickness: 1,
        space: 1,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AnticColors.surfaceRaised,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AnticColors.hairline),
        ),
        textStyle: const TextStyle(color: AnticColors.marble, fontSize: 12),
        waitDuration: const Duration(milliseconds: 500),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(
          AnticColors.marble.withValues(alpha: 0.22),
        ),
        radius: const Radius.circular(8),
        thickness: const WidgetStatePropertyAll(4),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AnticColors.gold,
        linearTrackColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AnticColors.surfaceRaised,
        contentTextStyle: const TextStyle(color: AnticColors.marble),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AnticRadii.control),
          side: const BorderSide(color: AnticColors.hairline),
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

