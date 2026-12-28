import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'server/workspace_sync_bus.dart';

/// Complete 4-color palette for a theme mode (Dark or Light).
///
/// Every single color across the entire ANTIC UI — surfaces, borders, hover
/// states, muted text, buttons, shadows, and badges — is derived strictly from
/// these 4 colors with zero hardcoded colors.
class AnticPaletteColors {
  const AnticPaletteColors({
    required this.name,
    required this.isDark,
    required this.primary,
    required this.accent,
    required this.background,
    required this.text,
  });

  final String name;
  final bool isDark;
  final Color primary;
  final Color accent;
  final Color background;
  final Color text;

  // All UI tokens derived strictly from the 4 palette colors:
  Color get textPrimary => text;
  Color get textSecondary => Color.lerp(text, background, 0.38)!;
  Color get textMuted => Color.lerp(text, background, 0.58)!;

  Color get surface =>
      Color.lerp(background, text, isDark ? 0.045 : 0.035)!;
  Color get surfaceRaised =>
      Color.lerp(background, text, isDark ? 0.085 : 0.07)!;
  Color get surfaceInput =>
      Color.lerp(background, text, isDark ? 0.025 : 0.02)!;
  Color get surfaceHover =>
      Color.lerp(surface, primary, isDark ? 0.14 : 0.10)!;

  Color get border => Color.lerp(
    Color.lerp(background, text, isDark ? 0.14 : 0.16)!,
    primary,
    0.18,
  )!;

  Color get primaryDeep => Color.lerp(primary, background, 0.34)!;
  Color get primarySoft => Color.lerp(primary, text, 0.26)!;
  Color get primaryMuted => Color.lerp(primary, surface, 0.72)!;

  Color get accentDeep => Color.lerp(accent, background, 0.28)!;
  Color get danger => accent;

  /// Picks whichever of [background] or [text] gives higher contrast on [primary].
  Color get onPrimary {
    final pLum = primary.computeLuminance();
    final bgDiff = (pLum - background.computeLuminance()).abs();
    final txtDiff = (pLum - text.computeLuminance()).abs();
    return bgDiff >= txtDiff ? background : text;
  }

  Color get shadow =>
      (isDark ? background : text).withValues(alpha: isDark ? 0.85 : 0.14);

  Color get barrier =>
      (isDark ? background : text).withValues(alpha: isDark ? 0.78 : 0.42);

  AnticPaletteColors copyWith({
    String? name,
    bool? isDark,
    Color? primary,
    Color? accent,
    Color? background,
    Color? text,
  }) => AnticPaletteColors(
    name: name ?? this.name,
    isDark: isDark ?? this.isDark,
    primary: primary ?? this.primary,
    accent: accent ?? this.accent,
    background: background ?? this.background,
    text: text ?? this.text,
  );

  /// Enforces readable surface/text contrast so neither LLM tool calls nor
  /// imported JSON configs can ever produce an unreadable solid-neon screen
  /// (e.g., `background: #001CFF` in dark mode or dark backgrounds in light).
  AnticPaletteColors sanitized() {
    final bgHsl = HSLColor.fromColor(background);
    Color safeBg = background;
    Color safeText = text;
    if (isDark) {
      if (bgHsl.lightness > 0.16 || bgHsl.saturation > 0.45) {
        safeBg = HSLColor.fromAHSL(
          1.0,
          bgHsl.hue,
          bgHsl.saturation.clamp(0.0, 0.30),
          bgHsl.lightness.clamp(0.03, 0.08),
        ).toColor();
      }
      if (safeText.computeLuminance() < 0.55) {
        safeText = HSLColor.fromAHSL(1.0, bgHsl.hue, 0.16, 0.92).toColor();
      }
    } else {
      if (bgHsl.lightness < 0.86 || bgHsl.saturation > 0.25) {
        safeBg = HSLColor.fromAHSL(
          1.0,
          bgHsl.hue,
          bgHsl.saturation.clamp(0.0, 0.16),
          0.96,
        ).toColor();
      }
      if (safeText.computeLuminance() > 0.18) {
        safeText = HSLColor.fromAHSL(1.0, bgHsl.hue, 0.22, 0.11).toColor();
      }
    }
    double contrast(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final hi = la > lb ? la : lb;
      final lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    Color safePrimary = primary;
    if (contrast(safePrimary, safeBg) < 2.5) {
      final pHsl = HSLColor.fromColor(primary);
      safePrimary = HSLColor.fromAHSL(
        1.0,
        pHsl.hue,
        pHsl.saturation.clamp(0.35, 0.85),
        isDark ? 0.60 : 0.36,
      ).toColor();
    }
    Color safeAccent = accent;
    if (contrast(safeAccent, safeBg) < 2.2) {
      final aHsl = HSLColor.fromColor(accent);
      safeAccent = HSLColor.fromAHSL(
        1.0,
        aHsl.hue,
        aHsl.saturation.clamp(0.30, 0.80),
        isDark ? 0.62 : 0.38,
      ).toColor();
    }
    return copyWith(
      primary: safePrimary,
      accent: safeAccent,
      background: safeBg,
      text: safeText,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'isDark': isDark,
    'primary': primary.toARGB32(),
    'accent': accent.toARGB32(),
    'background': background.toARGB32(),
    'text': text.toARGB32(),
  };

  static AnticPaletteColors? tryFromJson(
    String? raw, {
    required AnticPaletteColors fallback,
  }) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      Color readColor(String key, Color def) =>
          m[key] is int ? Color(m[key] as int) : def;
      return AnticPaletteColors(
        name: (m['name'] as String?) ?? fallback.name,
        isDark: fallback.isDark,
        primary: readColor('primary', fallback.primary),
        accent: readColor('accent', fallback.accent),
        background: readColor('background', fallback.background),
        text: readColor(
          'text',
          readColor('textPrimary', fallback.text),
        ),
      ).sanitized();
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AnticPaletteColors &&
      other.name == name &&
      other.isDark == isDark &&
      other.primary == primary &&
      other.accent == accent &&
      other.background == background &&
      other.text == text;

  @override
  int get hashCode =>
      Object.hash(name, isDark, primary, accent, background, text);
}

/// Curated 4-color Dark & Light palette presets.
abstract final class AnticPalettePresets {
  // ── Dark Mode Presets (4 colors each) ─────────────────────────────────────
  static const darkEmerald = AnticPaletteColors(
    name: 'Emerald Tech',
    isDark: true,
    primary: Color(0xFF00C896),
    accent: Color(0xFFC6A66B),
    background: Color(0xFF080B09),
    text: Color(0xFFE8F0EB),
  );

  static const darkAntiqueGold = AnticPaletteColors(
    name: 'Antique Gold',
    isDark: true,
    primary: Color(0xFFC6A66B),
    accent: Color(0xFF397A70),
    background: Color(0xFF0C0B09),
    text: Color(0xFFEFE8D8),
  );

  static const darkCobalt = AnticPaletteColors(
    name: 'Cobalt Steel',
    isDark: true,
    primary: Color(0xFF4A90E2),
    accent: Color(0xFFC6A66B),
    background: Color(0xFF080B10),
    text: Color(0xFFE6EEF7),
  );

  static const darkAmethyst = AnticPaletteColors(
    name: 'Amethyst Neural',
    isDark: true,
    primary: Color(0xFFA076E8),
    accent: Color(0xFFC6A66B),
    background: Color(0xFF0B0811),
    text: Color(0xFFEEE8F8),
  );

  static const List<AnticPaletteColors> darkPresets = [
    darkEmerald,
    darkAntiqueGold,
    darkCobalt,
    darkAmethyst,
  ];

  // ── Light Mode Presets (4 colors each) ────────────────────────────────────
  static const lightEmerald = AnticPaletteColors(
    name: 'Emerald Mist',
    isDark: false,
    primary: Color(0xFF087F63),
    accent: Color(0xFF8D7045),
    background: Color(0xFFF3F7F5),
    text: Color(0xFF0E1713),
  );

  static const lightMarble = AnticPaletteColors(
    name: 'Warm Marble',
    isDark: false,
    primary: Color(0xFF8D7045),
    accent: Color(0xFF2D6B62),
    background: Color(0xFFF7F4EE),
    text: Color(0xFF1B1712),
  );

  static const lightCobalt = AnticPaletteColors(
    name: 'Cobalt Day',
    isDark: false,
    primary: Color(0xFF2B5F9E),
    accent: Color(0xFF8D7045),
    background: Color(0xFFF2F5FA),
    text: Color(0xFF101926),
  );

  static const lightAmethyst = AnticPaletteColors(
    name: 'Amethyst Light',
    isDark: false,
    primary: Color(0xFF6B48AD),
    accent: Color(0xFF8D7045),
    background: Color(0xFFF6F3FA),
    text: Color(0xFF1A1226),
  );

  static const List<AnticPaletteColors> lightPresets = [
    lightEmerald,
    lightMarble,
    lightCobalt,
    lightAmethyst,
  ];
}

/// Persisted global user preferences (profile name, theme mode, dark & light palettes).
abstract interface class AppPrefsStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class AppPrefsState {
  const AppPrefsState({
    this.profileName,
    this.themeMode = ThemeMode.dark,
    this.darkPalette = AnticPalettePresets.darkEmerald,
    this.lightPalette = AnticPalettePresets.lightEmerald,
    this.loaded = false,
  });

  final String? profileName;
  final ThemeMode themeMode;
  final AnticPaletteColors darkPalette;
  final AnticPaletteColors lightPalette;
  final bool loaded;

  AnticPaletteColors get activePalette =>
      themeMode == ThemeMode.light ? lightPalette : darkPalette;

  String get displayName =>
      (profileName == null || profileName!.trim().isEmpty)
      ? 'Adam'
      : profileName!.trim();

  bool get needsProfileSetup =>
      loaded && (profileName == null || profileName!.trim().isEmpty);

  AppPrefsState copyWith({
    String? Function()? profileName,
    ThemeMode? themeMode,
    AnticPaletteColors? darkPalette,
    AnticPaletteColors? lightPalette,
    bool? loaded,
  }) => AppPrefsState(
    profileName: profileName != null ? profileName() : this.profileName,
    themeMode: themeMode ?? this.themeMode,
    darkPalette: darkPalette ?? this.darkPalette,
    lightPalette: lightPalette ?? this.lightPalette,
    loaded: loaded ?? this.loaded,
  );
}

final appPrefsStoreProvider = Provider<AppPrefsStore>(
  (_) => _InMemoryAppPrefsStore(),
);

class _InMemoryAppPrefsStore implements AppPrefsStore {
  final Map<String, String> _map = {'profile_name': 'Adam'};

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async => _map[key] = value;
}

class AppPrefsController extends Notifier<AppPrefsState> {
  AppPrefsStore get _store => ref.read(appPrefsStoreProvider);
  bool _themeEdited = false;
  bool _darkPaletteEdited = false;
  bool _lightPaletteEdited = false;

  @override
  AppPrefsState build() {
    final remoteSub =
        WorkspaceSyncBus.instance.remoteHostPrefsAppliedStream.listen((_) {
      if (ref.mounted) {
        _themeEdited = false;
        _darkPaletteEdited = false;
        _lightPaletteEdited = false;
        _reloadFromRemote();
      }
    });
    ref.onDispose(remoteSub.cancel);
    Future.microtask(_load);
    return const AppPrefsState();
  }

  Future<void> _reloadFromRemote() async {
    final name = await _store.read('profile_name');
    final modeRaw = await _store.read('theme_mode');
    final darkRaw = await _store.read('dark_palette_json');
    final lightRaw = await _store.read('light_palette_json');
    if (!ref.mounted) return;
    state = AppPrefsState(
      profileName: name ?? state.profileName,
      themeMode: modeRaw == 'light' ? ThemeMode.light : ThemeMode.dark,
      darkPalette: AnticPaletteColors.tryFromJson(
            darkRaw,
            fallback: AnticPalettePresets.darkEmerald,
          ) ??
          AnticPalettePresets.darkEmerald,
      lightPalette: AnticPaletteColors.tryFromJson(
            lightRaw,
            fallback: AnticPalettePresets.lightEmerald,
          ) ??
          AnticPalettePresets.lightEmerald,
      loaded: true,
    );
  }

  Future<void> _load() async {
    final name = await _store.read('profile_name');
    final modeRaw = await _store.read('theme_mode');
    final darkRaw = await _store.read('dark_palette_json');
    final lightRaw = await _store.read('light_palette_json');
    if (!ref.mounted) return;
    final existingName = state.profileName?.trim();
    final resolvedName = (existingName != null && existingName.isNotEmpty)
        ? existingName
        : name;
    state = AppPrefsState(
      profileName: resolvedName,
      themeMode: _themeEdited
          ? state.themeMode
          : (modeRaw == 'light' ? ThemeMode.light : ThemeMode.dark),
      darkPalette: _darkPaletteEdited
          ? state.darkPalette
          : (AnticPaletteColors.tryFromJson(
                darkRaw,
                fallback: AnticPalettePresets.darkEmerald,
              ) ??
              AnticPalettePresets.darkEmerald),
      lightPalette: _lightPaletteEdited
          ? state.lightPalette
          : (AnticPaletteColors.tryFromJson(
                lightRaw,
                fallback: AnticPalettePresets.lightEmerald,
              ) ??
              AnticPalettePresets.lightEmerald),
      loaded: true,
    );
  }

  Future<void> setProfileName(String name) async {
    final cleaned = name.trim().isEmpty ? 'Adam' : name.trim();
    state = state.copyWith(profileName: () => cleaned, loaded: true);
    await _store.write('profile_name', cleaned);
    WorkspaceSyncBus.instance.emitHostPrefsChanged();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeEdited = true;
    state = state.copyWith(themeMode: mode);
    await _store.write(
      'theme_mode',
      mode == ThemeMode.light ? 'light' : 'dark',
    );
    WorkspaceSyncBus.instance.emitHostPrefsChanged();
  }

  Future<void> setDarkPalette(AnticPaletteColors palette) async {
    _darkPaletteEdited = true;
    state = state.copyWith(darkPalette: palette);
    await _store.write('dark_palette_json', jsonEncode(palette.toJson()));
    WorkspaceSyncBus.instance.emitHostPrefsChanged();
  }

  Future<void> setLightPalette(AnticPaletteColors palette) async {
    _lightPaletteEdited = true;
    state = state.copyWith(lightPalette: palette);
    await _store.write('light_palette_json', jsonEncode(palette.toJson()));
    WorkspaceSyncBus.instance.emitHostPrefsChanged();
  }
}

final appPrefsProvider = NotifierProvider<AppPrefsController, AppPrefsState>(
  AppPrefsController.new,
);
