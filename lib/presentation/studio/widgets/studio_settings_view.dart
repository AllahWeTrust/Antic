import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/app_prefs_provider.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/antic_segmented.dart';

/// Global App Settings screen:
/// - User Profile (name, default Adam)
/// - Appearance: Active Theme (Dark / Light) + independent Dark Mode Palette
///   and Light Mode Palette editors (presets + per-role color customization).
class StudioSettingsView extends ConsumerStatefulWidget {
  const StudioSettingsView({super.key});

  @override
  ConsumerState<StudioSettingsView> createState() => _StudioSettingsViewState();
}

class _StudioSettingsViewState extends ConsumerState<StudioSettingsView> {
  late final TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: ref.read(appPrefsProvider).displayName,
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final prefs = ref.watch(appPrefsProvider);
    final prefsCtrl = ref.read(appPrefsProvider.notifier);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Gap.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Settings',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontFamily: AnticTheme.displayFont,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: Gap.lg),

              // 1. User Profile
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'User Profile',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: Gap.xs),
                    Text(
                      'Used as the human participant name in agent conversations.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: Gap.md),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('settings-profile-name'),
                            controller: _nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Your Name',
                              hintText: 'Adam',
                              prefixIcon: Icon(
                                Icons.person_outline_rounded,
                                size: 18,
                              ),
                            ),
                            onSubmitted: (v) => prefsCtrl.setProfileName(v),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        AnticButton(
                          label: 'Save',
                          onPressed: () {
                            prefsCtrl.setProfileName(_nameCtrl.text);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Profile saved as ${_nameCtrl.text.trim().isEmpty ? 'Adam' : _nameCtrl.text.trim()}.',
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.lg),

              // 2. Active Theme Mode
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Appearance',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: Gap.xs),
                    Text(
                      'Switch between Dark and Light themes. Every color in the interface reads dynamically from the palettes below.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: Gap.md),
                    AnticSegmented<ThemeMode>(
                      keyPrefix: 'settings-theme',
                      expand: true,
                      selected: prefs.themeMode,
                      onChanged: prefsCtrl.setThemeMode,
                      segments: const [
                        AnticSegment(
                          value: ThemeMode.dark,
                          label: 'Dark Theme',
                          icon: Icons.dark_mode_outlined,
                        ),
                        AnticSegment(
                          value: ThemeMode.light,
                          label: 'Light Theme',
                          icon: Icons.light_mode_outlined,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.lg),

              // 3. Dark Mode Palette
              _PaletteEditorCard(
                keyPrefix: 'dark-palette',
                title: 'Dark Mode Palette',
                subtitle: 'Colors used whenever Dark Theme is active.',
                isActive: prefs.themeMode == ThemeMode.dark,
                palette: prefs.darkPalette,
                presets: AnticPalettePresets.darkPresets,
                onChanged: prefsCtrl.setDarkPalette,
                onReset: () =>
                    prefsCtrl.setDarkPalette(AnticPalettePresets.darkEmerald),
              ),
              const SizedBox(height: Gap.lg),

              // 4. Light Mode Palette
              _PaletteEditorCard(
                keyPrefix: 'light-palette',
                title: 'Light Mode Palette',
                subtitle: 'Colors used whenever Light Theme is active.',
                isActive: prefs.themeMode == ThemeMode.light,
                palette: prefs.lightPalette,
                presets: AnticPalettePresets.lightPresets,
                onChanged: prefsCtrl.setLightPalette,
                onReset: () =>
                    prefsCtrl.setLightPalette(AnticPalettePresets.lightEmerald),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaletteEditorCard extends StatelessWidget {
  const _PaletteEditorCard({
    required this.keyPrefix,
    required this.title,
    required this.subtitle,
    required this.isActive,
    required this.palette,
    required this.presets,
    required this.onChanged,
    required this.onReset,
  });

  final String keyPrefix;
  final String title;
  final String subtitle;
  final bool isActive;
  final AnticPaletteColors palette;
  final List<AnticPaletteColors> presets;
  final ValueChanged<AnticPaletteColors> onChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final roles = <(String, Color, AnticPaletteColors Function(Color))>[
      ('Primary', palette.primary, (c) => palette.copyWith(name: 'Custom', primary: c)),
      ('Accent', palette.accent, (c) => palette.copyWith(name: 'Custom', accent: c)),
      ('Background', palette.background, (c) => palette.copyWith(name: 'Custom', background: c)),
      ('Text', palette.text, (c) => palette.copyWith(name: 'Custom', text: c)),
    ];

    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AnticColors.emerald.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(
                                AnticRadii.pill,
                              ),
                              border: Border.all(
                                color: AnticColors.emerald.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                            child: Text(
                              'ACTIVE',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                                color: AnticColors.emerald,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: onReset,
                child: Text(
                  'Reset',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AnticColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.md),

          // Presets
          Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            children: [
              for (final preset in presets)
                InkWell(
                  key: ValueKey('$keyPrefix-preset-${preset.name}'),
                  onTap: () => onChanged(preset),
                  borderRadius: BorderRadius.circular(AnticRadii.control),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AnticRadii.control),
                      color: palette == preset
                          ? preset.primary.withValues(alpha: 0.14)
                          : AnticColors.surfaceRaised,
                      border: Border.all(
                        color: palette == preset
                            ? preset.primary
                            : AnticColors.hairline,
                        width: palette == preset ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: preset.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: preset.border),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: preset.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          preset.name,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Gap.md),
          const Divider(height: 1),
          const SizedBox(height: Gap.md),

          // Per-role customizable color chips
          Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            children: [
              for (final (roleLabel, currentColor, applyColor) in roles)
                InkWell(
                  key: ValueKey('$keyPrefix-role-$roleLabel'),
                  onTap: () async {
                    final picked = await _showColorPickerDialog(
                      context,
                      title: '$title — $roleLabel',
                      initial: currentColor,
                      isDarkRole: palette.isDark,
                    );
                    if (picked != null) onChanged(applyColor(picked));
                  },
                  borderRadius: BorderRadius.circular(AnticRadii.control),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AnticColors.surfaceInput,
                      borderRadius: BorderRadius.circular(AnticRadii.control),
                      border: Border.all(color: AnticColors.hairline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: currentColor,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: AnticColors.hairline),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              roleLabel,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              _hexOf(currentColor),
                              style: TextStyle(
                                fontSize: 10,
                                color: AnticColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _hexOf(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

Future<Color?> _showColorPickerDialog(
  BuildContext context, {
  required String title,
  required Color initial,
  required bool isDarkRole,
}) {
  const swatches = <Color>[
    // Brand / Accent hues
    Color(0xFF00C896),
    Color(0xFF087F63),
    Color(0xFF397A70),
    Color(0xFFC6A66B),
    Color(0xFF8D7045),
    Color(0xFF4A90E2),
    Color(0xFF2B5F9E),
    Color(0xFFA076E8),
    Color(0xFF6B48AD),
    Color(0xFFE06C75),
    Color(0xFFE5A04C),
    Color(0xFF38BDF8),
    // Dark neutrals
    Color(0xFF080B09),
    Color(0xFF0D110F),
    Color(0xFF121815),
    Color(0xFF202D27),
    Color(0xFF0B0E14),
    Color(0xFF14120E),
    // Light neutrals & text tones
    Color(0xFFFFFFFF),
    Color(0xFFF3F7F5),
    Color(0xFFF7F4EE),
    Color(0xFFCFE0D8),
    Color(0xFFE8F0EB),
    Color(0xFF87958D),
    Color(0xFF4F635A),
    Color(0xFF0E1713),
  ];

  final hexCtrl = TextEditingController(text: _hexOf(initial));
  Color selected = initial;

  return showDialog<Color>(
    context: context,
    barrierColor: AnticColors.barrier,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        backgroundColor: AnticColors.surface,
        title: Text(title, style: const TextStyle(fontSize: 15)),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in swatches)
                    InkWell(
                      onTap: () => setLocal(() {
                        selected = s;
                        hexCtrl.text = _hexOf(s);
                      }),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: s,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: selected == s
                                ? AnticColors.emerald
                                : AnticColors.hairline,
                            width: selected == s ? 2.2 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Gap.md),
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: selected,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AnticColors.hairline),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: TextField(
                      controller: hexCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Hex color (#RRGGBB)',
                      ),
                      onChanged: (v) {
                        final cleaned = v.trim().replaceFirst('#', '');
                        if (cleaned.length == 6) {
                          final parsed = int.tryParse(cleaned, radix: 16);
                          if (parsed != null) {
                            setLocal(() => selected = Color(0xFF000000 | parsed));
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          AnticButton(
            label: 'Apply',
            onPressed: () => Navigator.of(ctx).pop(selected),
          ),
        ],
      ),
    ),
  );
}
