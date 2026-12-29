import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
import '../../../application/server/local_host_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../core/widgets/antic_toast.dart';
import '../../../core/widgets/antic_undo_redo.dart';
import '../../../domain/speech/speech_routing.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/server_address.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../domain/workspace/workspace_manifest.dart';
import '../../auth/web_auth_gate.dart';
import 'host_runtime_suite_section.dart';
import 'managed_runtime_section.dart';
import 'voice_speech_settings_view.dart';

/// Global App Settings screen:
/// - User Profile (name, default Adam)
/// - Appearance: Active Theme (Dark / Light) + independent Dark Mode Palette
///   and Light Mode Palette editors (presets + per-role color customization).
class StudioSettingsView extends ConsumerStatefulWidget {
  const StudioSettingsView({super.key, this.workspace});

  /// Active workspace when opened inside Agent Studio. When null (opened from
  /// the top-level app settings screen), host-level local runtime controls are
  /// displayed.
  final Workspace? workspace;

  @override
  ConsumerState<StudioSettingsView> createState() => _StudioSettingsViewState();
}

class _StudioSettingsViewState extends ConsumerState<StudioSettingsView> {
  late final TextEditingController _nameCtrl;
  final FocusNode _nameFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: ref.read(appPrefsProvider).displayName,
    );
  }

  @override
  void dispose() {
    _nameFocus.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final prefs = ref.watch(appPrefsProvider);
    final prefsCtrl = ref.read(appPrefsProvider.notifier);
    ref.listen<String>(
      appPrefsProvider.select((p) => p.displayName),
      (prev, next) {
        if (!mounted || _nameFocus.hasFocus || prev == next) return;
        if (_nameCtrl.text != next) {
          _nameCtrl.value = TextEditingValue(
            text: next,
            selection: TextSelection.collapsed(offset: next.length),
          );
        }
      },
    );

    return AnticKeyboardScrollScope(
      builder: (context, scrollCtrl) => SingleChildScrollView(
        controller: scrollCtrl,
        padding: const EdgeInsets.all(Gap.xxl),
        child: Center(
          child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.workspace == null
                    ? 'App Settings'
                    : 'Workspace Settings — ${widget.workspace!.name}',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontFamily: AnticTheme.displayFont,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: Gap.lg),

              if (widget.workspace != null) ...[
                AnticPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Workspace Details',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: Gap.xs),
                      Text(
                        'Deployment: ${widget.workspace!.deployment.name}  •  Location: ${widget.workspace!.location}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.lg),
              ],

              // 1. User Profile (Global App Settings only)
              if (widget.workspace == null) ...[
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
                            focusNode: _nameFocus,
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
                    if (ref.watch(webAuthSessionProvider).authenticated) ...[
                      const SizedBox(height: Gap.md),
                      const Divider(height: 1),
                      const SizedBox(height: Gap.md),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              ref.watch(webAuthSessionProvider).email.isNotEmpty
                                  ? 'Signed in as ${ref.watch(webAuthSessionProvider).email}'
                                  : 'Signed in to ANTIC',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          AnticButton(
                            key: const ValueKey('settings-sign-out'),
                            label: 'Sign Out',
                            icon: Icons.logout_rounded,
                            variant: AnticButtonVariant.outline,
                            onPressed: () => ref
                                .read(webAuthSessionProvider.notifier)
                                .signOut(),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: Gap.lg),

              // 2. Appearance (Theme Mode + Palettes) FIRST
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
                      onChanged: (nextMode) {
                        final prevMode = prefs.themeMode;
                        prefsCtrl.setThemeMode(nextMode);
                        AnticParamUndoManager.instance.record(
                          AnticUndoableAction(
                            label: 'Theme mode',
                            undo: () => prefsCtrl.setThemeMode(prevMode),
                            redo: () => prefsCtrl.setThemeMode(nextMode),
                          ),
                        );
                      },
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
                onChanged: (nextPal) {
                  final prevPal = prefs.darkPalette;
                  prefsCtrl.setDarkPalette(nextPal);
                  AnticParamUndoManager.instance.record(
                    AnticUndoableAction(
                      label: 'Dark palette',
                      undo: () => prefsCtrl.setDarkPalette(prevPal),
                      redo: () => prefsCtrl.setDarkPalette(nextPal),
                    ),
                  );
                },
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
                onChanged: (nextPal) {
                  final prevPal = prefs.lightPalette;
                  prefsCtrl.setLightPalette(nextPal);
                  AnticParamUndoManager.instance.record(
                    AnticUndoableAction(
                      label: 'Light palette',
                      undo: () => prefsCtrl.setLightPalette(prevPal),
                      redo: () => prefsCtrl.setLightPalette(nextPal),
                    ),
                  );
                },
                onReset: () =>
                    prefsCtrl.setLightPalette(AnticPalettePresets.lightEmerald),
              ),
              const SizedBox(height: Gap.lg),

              // 5. Remote Access & System Tray (Desktop) OR Connected Server & API Keys (Web)
              const _RemoteAccessAndTrayCard(),
              if (kIsWeb) const _WebRemoteAccessCard(),
              ],

              // 5. Inference Runtimes & Diagnostics (advanced infrastructure)
              if (!kIsWeb ||
                  widget.workspace != null ||
                  ref.watch(webAuthSessionProvider).serverBacked) ...[
                AnticPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Inference Runtimes & Diagnostics',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: Gap.xs),
                      Text(
                        'Inspect status, hardware, logs, or repair runtimes.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: Gap.md),
                      ManagedRuntimeSection(
                        workspaceId: widget.workspace?.id,
                        deployment: widget.workspace?.deployment ??
                            (kIsWeb
                                ? DeploymentType.custom
                                : DeploymentType.local),
                        remoteHostLabel: widget.workspace?.location ??
                            (kIsWeb ? Uri.base.origin : ''),
                        showLocalEngines: false,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.lg),
                AnticPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Local Inference Engines',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: Gap.xs),
                      Text(
                        'Manage Ollama and ComfyUI independently from the ANTIC Managed Runtime.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: Gap.md),
                      HostRuntimeSuiteSection(
                        workspaceId: widget.workspace?.id,
                        deployment: widget.workspace?.deployment ??
                            (kIsWeb
                                ? DeploymentType.custom
                                : DeploymentType.local),
                        remoteHostLabel: widget.workspace?.location ??
                            (kIsWeb ? Uri.base.origin : ''),
                        initiallyExpanded: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.lg),
                if (widget.workspace == null) ...[
                  const VoiceSpeechSettingsView(
                    workspaceId: kGlobalSpeechScopeId,
                    mode: SpeechSettingsMode.globalHub,
                  ),
                  const SizedBox(height: Gap.lg),
                ],
              ],

              // 6. Settings & Workspace Configuration Export / Import
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Export & Import Settings',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: Gap.xs),
                    Text(
                      'Export your profile, theme, palettes, and active workspace configuration as portable JSON, or import a predefined settings file.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: Gap.md),
                    Wrap(
                      spacing: Gap.sm,
                      runSpacing: Gap.sm,
                      children: [
                        AnticButton(
                          key: const ValueKey('settings-export-json'),
                          label: 'Export Settings (JSON)',
                          icon: Icons.file_download_outlined,
                          variant: AnticButtonVariant.outline,
                          onPressed: _exportSettingsJson,
                        ),
                        AnticButton(
                          key: const ValueKey('settings-import-json'),
                          label: 'Import Settings (JSON)',
                          icon: Icons.file_upload_outlined,
                          variant: AnticButtonVariant.outline,
                          onPressed: _showImportSettingsDialog,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Future<void> _exportSettingsJson() async {
    final prefs = ref.read(appPrefsProvider);
    final payload = <String, dynamic>{
      'format': WorkspaceManifest.formatId,
      'schemaVersion': WorkspaceManifest.currentSchemaVersion,
      'appSettings': {
        'profileName': prefs.displayName,
        'themeMode': prefs.themeMode == ThemeMode.light ? 'light' : 'dark',
        'darkPalette': prefs.darkPalette.toJson(),
        'lightPalette': prefs.lightPalette.toJson(),
      },
    };
    await Clipboard.setData(
      ClipboardData(text: const JsonEncoder.withIndent('  ').convert(payload)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Settings JSON copied to clipboard.'),
      ),
    );
  }

  Future<void> _showImportSettingsDialog() async {
    final ctrl = TextEditingController();
    String? error;
    await showDialog<void>(
      context: context,
      barrierColor: AnticColors.barrier,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: AnticColors.obsidian,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AnticRadii.panel),
            side: BorderSide(color: AnticColors.emeraldLine),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Import Settings (JSON)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AnticButton(
                      label: 'Load JSON File',
                      icon: Icons.folder_open_rounded,
                      variant: AnticButtonVariant.outline,
                      onPressed: () async {
                        final files = await ref
                            .read(nativeFilePickerProvider)
                            .pickFiles(
                              allowMultiple: false,
                              allowedExtensions: ['json'],
                            );
                        if (files.isEmpty) return;
                        String? content;
                        if (files.first.bytes != null) {
                          content = utf8.decode(
                            files.first.bytes!,
                            allowMalformed: true,
                          );
                        } else if (!kIsWeb && files.first.path.isNotEmpty) {
                          content = await File(files.first.path).readAsString();
                        }
                        if (content != null && ctx.mounted) {
                          ctrl.text = content;
                          setDialogState(() => error = null);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: Gap.sm),
                  TextField(
                    controller: ctrl,
                    maxLines: 8,
                    decoration: const InputDecoration(
                      labelText: 'Paste settings JSON',
                      hintText: '{"appSettings": {...}}',
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: Gap.sm),
                    InlineMessage.error(error!),
                  ],
                  const SizedBox(height: Gap.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      AnticButton(
                        label: 'Cancel',
                        variant: AnticButtonVariant.ghost,
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                      const SizedBox(width: Gap.sm),
                      AnticButton(
                        label: 'Apply Import',
                        onPressed: () async {
                          try {
                            final raw = jsonDecode(ctrl.text.trim());
                            if (raw is! Map<String, dynamic>) {
                              throw const FormatException(
                                'Expected a JSON object.',
                              );
                            }
                            final app = raw['appSettings'];
                            if (app is Map<String, dynamic>) {
                              final prefsCtrl =
                                  ref.read(appPrefsProvider.notifier);
                              final name = app['profileName']?.toString();
                              if (name != null && name.trim().isNotEmpty) {
                                await prefsCtrl.setProfileName(name);
                                _nameCtrl.text = name;
                              }
                              final tm = app['themeMode']?.toString();
                              if (tm == 'light') {
                                await prefsCtrl.setThemeMode(ThemeMode.light);
                              } else if (tm == 'dark') {
                                await prefsCtrl.setThemeMode(ThemeMode.dark);
                              }
                              final dp = app['darkPalette'];
                              if (dp is Map<String, dynamic>) {
                                final parsed = AnticPaletteColors.tryFromJson(
                                  jsonEncode(dp),
                                  fallback: AnticPalettePresets.darkEmerald,
                                );
                                if (parsed != null) {
                                  await prefsCtrl.setDarkPalette(parsed);
                                }
                              }
                              final lp = app['lightPalette'];
                              if (lp is Map<String, dynamic>) {
                                final parsed = AnticPaletteColors.tryFromJson(
                                  jsonEncode(lp),
                                  fallback: AnticPalettePresets.lightEmerald,
                                );
                                if (parsed != null) {
                                  await prefsCtrl.setLightPalette(parsed);
                                }
                              }
                            } else {
                              throw const FormatException(
                                'Missing "appSettings" section in JSON.',
                              );
                            }
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Settings imported and applied.',
                                  ),
                                ),
                              );
                            }
                          } catch (e) {
                            setDialogState(() => error = '$e');
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    ctrl.dispose();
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
}) async {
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

  return showDialog<Color>(
    context: context,
    barrierColor: AnticColors.barrier,
    builder: (ctx) => _ColorPickerDialog(
      title: title,
      initial: initial,
      swatches: swatches,
    ),
  );
}

class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog({
    required this.title,
    required this.initial,
    required this.swatches,
  });

  final String title;
  final Color initial;
  final List<Color> swatches;

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late final TextEditingController _hexCtrl;
  late Color _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
    _hexCtrl = TextEditingController(text: _hexOf(widget.initial));
  }

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AnticColors.surface,
      title: Text(widget.title, style: const TextStyle(fontSize: 15)),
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
                for (final s in widget.swatches)
                  InkWell(
                    onTap: () => setState(() {
                      _selected = s;
                      _hexCtrl.text = _hexOf(s);
                    }),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: s,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: _selected == s
                              ? AnticColors.emerald
                              : AnticColors.hairline,
                          width: _selected == s ? 2.2 : 1,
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
                    color: _selected,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AnticColors.hairline),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: TextField(
                    controller: _hexCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Hex color (#RRGGBB)',
                    ),
                    onChanged: (v) {
                      final cleaned = v.trim().replaceFirst('#', '');
                      if (cleaned.length == 6) {
                        final parsed = int.tryParse(cleaned, radix: 16);
                        if (parsed != null) {
                          setState(() => _selected = Color(0xFF000000 | parsed));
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
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        AnticButton(
          label: 'Apply',
          onPressed: () => Navigator.of(context).pop(_selected),
        ),
      ],
    );
  }
}

class _RemoteAccessAndTrayCard extends ConsumerStatefulWidget {
  const _RemoteAccessAndTrayCard();

  @override
  ConsumerState<_RemoteAccessAndTrayCard> createState() =>
      _RemoteAccessAndTrayCardState();
}

class _RemoteAccessAndTrayCardState
    extends ConsumerState<_RemoteAccessAndTrayCard> {
  bool _showToken = false;
  bool _showPermanentConfig = false;
  bool _showCfToken = false;
  final _cfHostnameCtrl = TextEditingController();
  final _cfTokenCtrl = TextEditingController();
  final _cfUrlCtrl = TextEditingController();

  @override
  void dispose() {
    _cfHostnameCtrl.dispose();
    _cfTokenCtrl.dispose();
    _cfUrlCtrl.dispose();
    super.dispose();
  }

  void _copy(String label, String value) {
    if (value.isEmpty) return;
    Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied to clipboard.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final host = ref.watch(localHostControllerProvider);
    if (!host.isSupported) return const SizedBox.shrink();
    final ctrl = ref.read(localHostControllerProvider.notifier);
    ref.listen<String?>(
      localHostControllerProvider.select((h) => h.lastError),
      (prev, next) {
        if (next != null && next.trim().isNotEmpty && next != prev && mounted) {
          AnticToast.showError(context, next, title: 'Host Server');
        }
      },
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.lg),
      child: AnticPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Remote Access & System Tray',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                _StatusBadge(
                  active: host.serverRunning,
                  label: host.serverRunning
                      ? (host.tunnelRunning ? 'Public HTTPS' : 'Local Server')
                      : 'Stopped',
                ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            Text(
              'Serve this ANTIC instance locally or over Cloudflare Tunnel.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: Gap.md),

            // 1. Minimize to System Tray on Close
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Gap.md,
                vertical: Gap.sm,
              ),
              decoration: BoxDecoration(
                color: AnticColors.surfaceRaised.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AnticColors.hairline),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.desktop_windows_outlined,
                    size: 18,
                    color: AnticColors.textSecondary,
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Keep running in system tray when closed',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          'Clicking X hides ANTIC to the taskbar tray (keeps server, tunnel, and triggers alive until you click Quit ANTIC).',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AnticColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    key: const ValueKey('settings-minimize-to-tray'),
                    value: host.minimizeToTrayOnClose,
                    onChanged: ctrl.setMinimizeToTray,
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.md),

            // 2. Local Server + Cloudflare Tunnel Actions
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              children: [
                AnticButton(
                  key: const ValueKey('settings-toggle-local-server'),
                  label: host.serverStarting
                      ? 'Starting...'
                      : (host.serverRunning
                            ? 'Stop Local Server'
                            : 'Start Local Server'),
                  icon: host.serverRunning
                      ? Icons.stop_circle_outlined
                      : Icons.play_arrow_rounded,
                  variant: host.serverRunning
                      ? AnticButtonVariant.outline
                      : AnticButtonVariant.primary,
                  onPressed: host.serverStarting
                      ? null
                      : () => host.serverRunning
                            ? ctrl.stopLocalServer()
                            : ctrl.startLocalServer(),
                ),
                AnticButton(
                  key: const ValueKey('settings-toggle-tunnel'),
                  label: host.tunnelStarting
                      ? 'Connecting Tunnel...'
                      : (host.tunnelRunning
                            ? 'Stop Public Tunnel'
                            : 'Expose to Internet (HTTPS)'),
                  icon: host.tunnelRunning
                      ? Icons.cloud_off_outlined
                      : Icons.public_rounded,
                  variant: host.tunnelRunning
                      ? AnticButtonVariant.outline
                      : AnticButtonVariant.primary,
                  onPressed: host.tunnelStarting
                      ? null
                      : () => host.tunnelRunning
                            ? ctrl.stopCloudflareTunnel()
                            : ctrl.startCloudflareTunnel(),
                ),
              ],
            ),

            if (host.tunnelStatus.isNotEmpty) ...[
              const SizedBox(height: Gap.sm),
              Text(
                host.tunnelStatus,
                style: TextStyle(
                  fontSize: 12,
                  color: host.tunnelRunning
                      ? AnticColors.emerald
                      : AnticColors.textSecondary,
                ),
              ),
            ],

            if (host.lastError != null && host.lastError!.isNotEmpty) ...[
              const SizedBox(height: Gap.sm),
              Container(
                padding: const EdgeInsets.all(Gap.sm),
                decoration: BoxDecoration(
                  color: AnticColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AnticColors.danger.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  host.lastError!,
                  style: TextStyle(fontSize: 12, color: AnticColors.danger),
                ),
              ),
            ],

            if (host.serverRunning) ...[
              const SizedBox(height: Gap.md),
              _CopyableFieldRow(
                label: 'Local Server URL',
                value: host.localUrl,
                onCopy: () => _copy('Local Server URL', host.localUrl),
              ),
            ],

            if (host.publicUrl.isNotEmpty) ...[
              const SizedBox(height: Gap.sm),
              _CopyableFieldRow(
                label: 'Public HTTPS URL',
                value: host.publicUrl,
                highlight: true,
                onCopy: () => _copy('Public HTTPS URL', host.publicUrl),
              ),
            ],

            if (host.accessToken.isNotEmpty) ...[
              const SizedBox(height: Gap.sm),
              _CopyableFieldRow(
                label: 'Access Token',
                value: _showToken
                    ? host.accessToken
                    : '${host.accessToken.substring(0, host.accessToken.length.clamp(0, 10))}••••••••••••••••',
                onCopy: () => _copy('Access Token', host.accessToken),
                trailing: [
                  IconButton(
                    tooltip: _showToken ? 'Hide token' : 'Show token',
                    icon: Icon(
                      _showToken
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 16,
                    ),
                    onPressed: () => setState(() => _showToken = !_showToken),
                  ),
                  IconButton(
                    tooltip: 'Rotate token',
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    onPressed: () async {
                      await ctrl.rotateAccessToken();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Access token rotated.'),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],

            const SizedBox(height: Gap.md),
            // 3. In-app Permanent Cloudflare Tunnel configuration
            Container(
              padding: const EdgeInsets.all(Gap.md),
              decoration: BoxDecoration(
                color: AnticColors.surfaceRaised.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: host.hasPermanentTunnelConfigured
                      ? AnticColors.emerald.withValues(alpha: 0.45)
                      : AnticColors.hairline,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () {
                      setState(() {
                        _showPermanentConfig = !_showPermanentConfig;
                        if (_showPermanentConfig) {
                          if (_cfHostnameCtrl.text.isEmpty &&
                              host.customHostname.isNotEmpty) {
                            _cfHostnameCtrl.text = host.customHostname;
                          }
                          if (_cfTokenCtrl.text.isEmpty &&
                              host.customTunnelToken.isNotEmpty) {
                            _cfTokenCtrl.text = host.customTunnelToken;
                          }
                          if (_cfUrlCtrl.text.isEmpty &&
                              host.customPublicUrl.isNotEmpty) {
                            _cfUrlCtrl.text = host.customPublicUrl;
                          }
                        }
                      });
                    },
                    child: Row(
                      children: [
                        Icon(
                          Icons.link_rounded,
                          size: 16,
                          color: host.hasPermanentTunnelConfigured
                              ? AnticColors.emerald
                              : AnticColors.textSecondary,
                        ),
                        const SizedBox(width: Gap.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                host.hasPermanentTunnelConfigured
                                    ? 'Permanent URL Active (${host.customPublicUrl.isNotEmpty ? host.customPublicUrl : host.customHostname})'
                                    : 'Configure Permanent URL (Never Changes on Restart)',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'Set up a Cloudflare Named Tunnel for a stable HTTPS URL.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AnticColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          _showPermanentConfig
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 18,
                          color: AnticColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                  if (_showPermanentConfig) ...[
                    const SizedBox(height: Gap.md),
                    const Divider(height: 1),
                    const SizedBox(height: Gap.md),
                    const Text(
                      'Option A — Automatic Setup with Your Cloudflare Domain',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: Gap.xs),
                    Wrap(
                      spacing: Gap.sm,
                      runSpacing: Gap.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AnticButton(
                          label: host.cloudflareLoggedIn
                              ? 'Cloudflare Authorized ✓'
                              : (host.cloudflareSetupBusy
                                    ? 'Authorizing…'
                                    : '1. Authorize Cloudflare Account'),
                          icon: host.cloudflareLoggedIn
                              ? Icons.verified_user_outlined
                              : Icons.login_rounded,
                          variant: host.cloudflareLoggedIn
                              ? AnticButtonVariant.outline
                              : AnticButtonVariant.primary,
                          onPressed: host.cloudflareSetupBusy
                              ? null
                              : ctrl.loginCloudflareAccount,
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.sm),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _cfHostnameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Permanent Hostname',
                              hintText: 'antic.yourdomain.com',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        AnticButton(
                          label: host.cloudflareSetupBusy
                              ? 'Setting up…'
                              : '2. Create Permanent Tunnel',
                          icon: Icons.rocket_launch_outlined,
                          onPressed: host.cloudflareSetupBusy
                              ? null
                              : () => ctrl.setupNamedTunnelForHostname(
                                    _cfHostnameCtrl.text,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.md),
                    const Divider(height: 1),
                    const SizedBox(height: Gap.md),
                    const Text(
                      'Option B — Paste Existing Cloudflare Tunnel Token',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: Gap.xs),
                    TextField(
                      controller: _cfUrlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Public HTTPS URL',
                        hintText: 'https://antic.yourdomain.com',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    TextField(
                      controller: _cfTokenCtrl,
                      obscureText: !_showCfToken,
                      decoration: InputDecoration(
                        labelText: 'Cloudflare Tunnel Token',
                        isDense: true,
                        suffixIcon: IconButton(
                          tooltip: _showCfToken
                              ? 'Hide tunnel token'
                              : 'Show tunnel token',
                          icon: Icon(
                            _showCfToken
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 16,
                          ),
                          onPressed: () =>
                              setState(() => _showCfToken = !_showCfToken),
                        ),
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    Wrap(
                      spacing: Gap.sm,
                      runSpacing: Gap.sm,
                      children: [
                        AnticButton(
                          label: 'Save Permanent Tunnel',
                          icon: Icons.save_outlined,
                          onPressed: () async {
                            await ctrl.savePermanentTunnelConfig(
                              tunnelToken: _cfTokenCtrl.text,
                              publicUrl: _cfUrlCtrl.text,
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Permanent tunnel config saved.'),
                              ),
                            );
                          },
                        ),
                        if (host.hasPermanentTunnelConfigured)
                          AnticButton(
                            label: 'Reset to Quick Tunnel',
                            icon: Icons.delete_outline_rounded,
                            variant: AnticButtonVariant.outline,
                            onPressed: () async {
                              _cfHostnameCtrl.clear();
                              _cfTokenCtrl.clear();
                              _cfUrlCtrl.clear();
                              await ctrl.clearPermanentTunnelConfig();
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.active, required this.label});
  final bool active;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = active ? AnticColors.emerald : AnticColors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _CopyableFieldRow extends StatelessWidget {
  const _CopyableFieldRow({
    required this.label,
    required this.value,
    required this.onCopy,
    this.highlight = false,
    this.trailing = const [],
  });

  final String label;
  final String value;
  final VoidCallback onCopy;
  final bool highlight;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.xs),
      decoration: BoxDecoration(
        color: highlight
            ? AnticColors.emerald.withValues(alpha: 0.08)
            : AnticColors.surfaceRaised.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight
              ? AnticColors.emerald.withValues(alpha: 0.45)
              : AnticColors.hairline,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: AnticColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SelectionContainer.disabled(
                  child: SelectableText(
                    value,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontFamily: 'monospace',
                      color: highlight
                          ? AnticColors.emerald
                          : AnticColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...trailing,
          IconButton(
            tooltip: 'Copy $label',
            icon: const Icon(Icons.copy_rounded, size: 16),
            onPressed: onCopy,
          ),
        ],
      ),
    );
  }
}

/// Web-only Remote Access & API Keys card shown in App Settings:
/// - On a server-backed Web Panel (e.g. Cloudflare Tunnel / Dokploy): displays
///   the active Server URL and lets the user create, copy, and revoke Personal
///   Access Tokens via `/api/v1/auth/tokens`.
/// - On a static Web Client (e.g. Vercel): displays connected remote server
///   URLs and their saved Access Tokens (masked with reveal & copy).
class _WebRemoteAccessCard extends ConsumerStatefulWidget {
  const _WebRemoteAccessCard();

  @override
  ConsumerState<_WebRemoteAccessCard> createState() =>
      _WebRemoteAccessCardState();
}

class _WebRemoteAccessCardState extends ConsumerState<_WebRemoteAccessCard> {
  static const _apiBase = String.fromEnvironment('ANTIC_API_BASE_URL');

  bool _loading = true;
  bool _creating = false;
  String? _error;
  String? _newlyCreatedToken;
  String _serverAccessToken = '';
  final _tokenNameCtrl = TextEditingController();
  final Set<String> _revealedKeys = {};
  List<Map<String, dynamic>> _serverTokens = const [];
  List<({String name, String url, String token})> _connectedRemotes = const [];

  String get _serverRoot {
    final base = _apiBase.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isNotEmpty) return base;
    return kIsWeb ? Uri.base.origin : '';
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _tokenNameCtrl.dispose();
    super.dispose();
  }

  void _copy(String label, String value) {
    if (value.isEmpty) return;
    Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied to clipboard.')),
    );
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final auth = ref.read(webAuthSessionProvider);
    try {
      if (auth.serverBacked) {
        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 6),
            validateStatus: (s) => s != null && s < 500,
          ),
        );
        final res = await dio.get<dynamic>('$_serverRoot/api/v1/auth/tokens');
        if (!mounted) return;
        if (res.statusCode == 200 && res.data is Map) {
          final dataMap = res.data as Map;
          final raw = dataMap['tokens'];
          final serverTok = dataMap['accessToken']?.toString().trim() ?? '';
          final list = raw is List
              ? raw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
              : <Map<String, dynamic>>[];
          setState(() {
            _serverAccessToken = serverTok;
            _serverTokens = list;
            _loading = false;
          });
          return;
        }
        setState(() {
          _loading = false;
          _error = 'Could not load API keys (HTTP ${res.statusCode}).';
        });
        return;
      }

      // Static Web Client: list connected remote workspaces & their saved tokens
      final wsSvc = ref.read(workspaceServiceProvider);
      final store = ref.read(appPrefsStoreProvider);
      final page = await wsSvc.fetchPage(limit: 200);
      final all = page.items;
      final remotes = <({String name, String url, String token})>[];
      for (final ws in all) {
        if (ws.deployment != DeploymentType.custom &&
            ws.deployment != DeploymentType.cloud) {
          continue;
        }
        final loc = ws.location.trim();
        if (loc.isEmpty) continue;
        var origin = loc;
        try {
          origin = parseServerAddress(loc).origin;
        } catch (_) {}
        final tok = (await store.read('remote_token_ws_${ws.id}'))?.trim() ??
            (await store.read('remote_token_$origin'))?.trim() ??
            '';
        remotes.add((name: ws.name, url: origin, token: tok));
      }
      if (!mounted) return;
      setState(() {
        _connectedRemotes = remotes;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _createToken() async {
    final name = _tokenNameCtrl.text.trim().isEmpty
        ? 'Web Key'
        : _tokenNameCtrl.text.trim();
    setState(() {
      _creating = true;
      _error = null;
      _newlyCreatedToken = null;
    });
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final res = await dio.post<dynamic>(
        '$_serverRoot/api/v1/auth/tokens',
        data: {'name': name},
      );
      if (!mounted) return;
      if (res.statusCode == 201 && res.data is Map) {
        final rawTok = (res.data as Map)['token']?.toString() ?? '';
        _tokenNameCtrl.clear();
        setState(() {
          _newlyCreatedToken = rawTok;
          _creating = false;
        });
        await _load();
      } else {
        setState(() {
          _creating = false;
          _error = (res.data is Map ? (res.data as Map)['error']?.toString() : null) ??
              'Failed to create API key (HTTP ${res.statusCode}).';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _revokeToken(String id) async {
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      await dio.delete<dynamic>('$_serverRoot/api/v1/auth/tokens/$id');
      await _load();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(webAuthSessionProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.lg),
      child: AnticPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Remote Access & API Keys',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                _StatusBadge(
                  active: auth.serverBacked || _connectedRemotes.isNotEmpty,
                  label: auth.serverBacked
                      ? 'Connected Server'
                      : '${formatCompactCount(_connectedRemotes.length)} Connected',
                ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            Text(
              auth.serverBacked
                  ? 'Use this Server URL and a Personal Access Token to connect ANTIC Desktop, Vercel Web, or external tools to this server.'
                  : 'Connected ANTIC servers and saved Access Tokens stored in this browser.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: Gap.md),
            if (_error != null) ...[
              InlineMessage.error(_error!),
              const SizedBox(height: Gap.sm),
            ],
            if (auth.serverBacked) ...[
              _CopyableFieldRow(
                label: 'Server URL',
                value: _serverRoot,
                highlight: true,
                onCopy: () => _copy('Server URL', _serverRoot),
              ),
              if (_serverAccessToken.isNotEmpty) ...[
                const SizedBox(height: Gap.sm),
                _CopyableFieldRow(
                  label: 'Access Token',
                  value: _revealedKeys.contains('server_access_token')
                      ? _serverAccessToken
                      : '${_serverAccessToken.substring(0, _serverAccessToken.length >= 10 ? 10 : _serverAccessToken.length)}••••••••••••••',
                  onCopy: () => _copy('Access Token', _serverAccessToken),
                  trailing: [
                    IconButton(
                      tooltip: _revealedKeys.contains('server_access_token')
                          ? 'Hide'
                          : 'Reveal',
                      icon: Icon(
                        _revealedKeys.contains('server_access_token')
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 16,
                      ),
                      onPressed: () => setState(() {
                        if (!_revealedKeys.remove('server_access_token')) {
                          _revealedKeys.add('server_access_token');
                        }
                      }),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: Gap.md),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('web-new-api-key-name'),
                      controller: _tokenNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'New API Key Name',
                        hintText: 'e.g. Laptop / Vercel / CLI',
                      ),
                      onSubmitted: (_) => _createToken(),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  AnticButton(
                    key: const ValueKey('web-create-api-key'),
                    label: 'Create Key',
                    icon: Icons.key_rounded,
                    busy: _creating,
                    onPressed: _creating ? null : _createToken,
                  ),
                ],
              ),
              if (_newlyCreatedToken != null &&
                  _newlyCreatedToken!.isNotEmpty) ...[
                const SizedBox(height: Gap.sm),
                _CopyableFieldRow(
                  label: 'New API Key (copy now — shown once)',
                  value: _newlyCreatedToken!,
                  highlight: true,
                  onCopy: () => _copy('API Key', _newlyCreatedToken!),
                ),
              ],
              const SizedBox(height: Gap.md),
              if (_loading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else if (_serverTokens.isEmpty)
                Text(
                  'No personal API keys created yet.',
                  style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
                )
              else
                AnticBoundedListContainer(
                  itemCount: _serverTokens.length,
                  estimatedItemHeight: 62.0,
                  maxHeight: 280.0,
                  itemBuilder: (context, idx) {
                    final t = _serverTokens[idx];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AnticColors.obsidian.withValues(alpha: 0.55),
                          borderRadius:
                              BorderRadius.circular(AnticRadii.control),
                          border: Border.all(color: AnticColors.hairline),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t['name']?.toString() ?? 'API Key',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${t['prefix'] ?? 'antic_'}••••••••',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontFamily: 'monospace',
                                      color: AnticColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  _revokeToken(t['id']?.toString() ?? ''),
                              child: Text(
                                'Revoke',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AnticColors.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ] else ...[
              if (_loading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else if (_connectedRemotes.isEmpty)
                Text(
                  'No remote servers connected yet. Use "Connect to Workspace" on the home screen to link a Desktop or self-hosted ANTIC server.',
                  style: TextStyle(fontSize: 12.5, color: AnticColors.textMuted),
                )
              else
                AnticBoundedListContainer(
                  itemCount: _connectedRemotes.length,
                  estimatedItemHeight: 112.0,
                  maxHeight: 320.0,
                  itemBuilder: (context, i) {
                    final remote = _connectedRemotes[i];
                    return Padding(
                      padding: EdgeInsets.only(
                        bottom: i < _connectedRemotes.length - 1 ? Gap.sm : 0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _CopyableFieldRow(
                            label: '${remote.name} — Server URL',
                            value: remote.url,
                            highlight: true,
                            onCopy: () => _copy('Server URL', remote.url),
                          ),
                          if (remote.token.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            _CopyableFieldRow(
                              label: '${remote.name} — Access Token',
                              value: _revealedKeys.contains('tok_$i')
                                  ? remote.token
                                  : '•' * 24,
                              onCopy: () =>
                                  _copy('Access Token', remote.token),
                              trailing: [
                                IconButton(
                                  tooltip: _revealedKeys.contains('tok_$i')
                                      ? 'Hide'
                                      : 'Reveal',
                                  icon: Icon(
                                    _revealedKeys.contains('tok_$i')
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    size: 16,
                                  ),
                                  onPressed: () => setState(() {
                                    if (!_revealedKeys.remove('tok_$i')) {
                                      _revealedKeys.add('tok_$i');
                                    }
                                  }),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }
}
