import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';

import '../../../application/providers.dart';
import '../../../application/server/workspace_sync_bus.dart';
import '../../../application/speech/workspace_speech_controller.dart';
import '../../../application/workspace/workspace_list_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/antic_secret_field.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../core/widgets/antic_toast.dart';
import '../../../core/widgets/speech_provider_logo.dart';
import '../../../domain/runtime/host_runtime_suite.dart';
import '../../../domain/speech/speech_entities.dart';
import '../../../domain/speech/speech_routing.dart';
import '../../../domain/speech/speech_types.dart';
import '../../../domain/workspace/deployment.dart';
import 'host_runtime_suite_section.dart';
import 'live_voice_bar.dart';
import 'shared_chat_widgets.dart';
import 'voice_catalog_browser_dialog.dart';

/// Workspace-scoped **Voice & Speech** settings screen with Adaptive
/// Multilingual & Dialect Speech Routing:
/// 1. Recommended Local Neural Speech Models (Whisper Large V3, VoxCPM2, SeamlessM4T v2)
/// 2. Default Cloud Speech Providers (Google Cloud, OpenAI Audio, Azure Speech, ElevenLabs)
/// 3. Custom Local & Custom Cloud Integrations (incl. specialized dialect models like Moroccan Darija)
/// 4. Adaptive Routing & Text-to-Speech (TTS + optional playback debug tag)
/// 5. Adaptive Speech-to-Text (STT + post-transcription AI correction)
enum SpeechSettingsMode {
  /// Full view (engines + routing + TTS + STT) — used in unit tests & legacy mounts.
  full,

  /// Global App Settings hub: installs, API keys, custom engines + global defaults.
  globalHub,

  /// Workspace Settings selector: lightweight engine/voice picker + remote execution
  /// target switch (zero duplicate install buttons or API key forms).
  workspaceSelector,
}

class VoiceSpeechSettingsView extends ConsumerStatefulWidget {
  const VoiceSpeechSettingsView({
    super.key,
    required this.workspaceId,
    this.mode = SpeechSettingsMode.full,
  });

  final String workspaceId;
  final SpeechSettingsMode mode;

  @override
  ConsumerState<VoiceSpeechSettingsView> createState() =>
      _VoiceSpeechSettingsViewState();
}

class _VoiceSpeechSettingsViewState
    extends ConsumerState<VoiceSpeechSettingsView> {
  final _testTextCtrl = TextEditingController(
    text: 'Hello from ANTIC Adaptive Multilingual Speech.',
  );
  final _voiceIdCtrl = TextEditingController();
  final _sttLangCtrl = TextEditingController();
  final _voiceIdFocus = FocusNode();
  final _sttLangFocus = FocusNode();
  bool _showCloudProviders = false;
  bool _controllersHydrated = false;

  @override
  void dispose() {
    _testTextCtrl.dispose();
    _voiceIdCtrl.dispose();
    _sttLangCtrl.dispose();
    _voiceIdFocus.dispose();
    _sttLangFocus.dispose();
    super.dispose();
  }

  void _syncControllerIfUnfocused(
    TextEditingController ctrl,
    FocusNode focus,
    String value,
  ) {
    if (focus.hasFocus) return;
    if (ctrl.text.trim() != value) {
      ctrl.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final speech = ref.watch(
      workspaceSpeechControllerProvider(widget.workspaceId),
    );
    final ctrl = ref.read(
      workspaceSpeechControllerProvider(widget.workspaceId).notifier,
    );

    // Always surface speech errors in a floating overlay popup regardless of
    // scroll position (never buried at the top of a long settings page).
    ref.listen<String?>(
      workspaceSpeechControllerProvider(widget.workspaceId)
          .select((s) => s.lastError),
      (prev, next) {
        if (next != null && next.trim().isNotEmpty && next != prev && mounted) {
          AnticToast.showError(
            context,
            next,
            title: 'Voice & Speech',
            onDismiss: ctrl.clearError,
          );
        }
      },
    );

    ref.listen<WorkspaceSpeechSettings>(
      workspaceSpeechControllerProvider(widget.workspaceId)
          .select((s) => s.settings),
      (prev, next) {
        if (!mounted) return;
        if (prev == null || prev.ttsVoiceId != next.ttsVoiceId) {
          _syncControllerIfUnfocused(
            _voiceIdCtrl,
            _voiceIdFocus,
            next.ttsVoiceId,
          );
        }
        if (prev == null || prev.sttLanguage != next.sttLanguage) {
          _syncControllerIfUnfocused(
            _sttLangCtrl,
            _sttLangFocus,
            next.sttLanguage,
          );
        }
      },
    );

    if (speech.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(Gap.xl),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (!_controllersHydrated) {
      _controllersHydrated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _syncControllerIfUnfocused(
          _voiceIdCtrl,
          _voiceIdFocus,
          speech.settings.ttsVoiceId,
        );
        _syncControllerIfUnfocused(
          _sttLangCtrl,
          _sttLangFocus,
          speech.settings.sttLanguage,
        );
      });
    }

    final ws = ref
        .watch(workspaceListControllerProvider)
        .items
        .where((w) => w.id == widget.workspaceId)
        .firstOrNull;
    final deployment = ws?.deployment ?? DeploymentType.local;
    final remoteHostLabel = ws?.location ?? '';
    final isRemoteWorkspace = ws != null && ws.isRemote;
    final useLocalDeviceSuite =
        !kIsWeb &&
        speech.routingConfig.effectiveExecutionTarget(
              isRemoteWorkspace: isRemoteWorkspace,
            ) ==
            SpeechExecutionTarget.localDevice;
    final isRemoteHost = !useLocalDeviceSuite;
    final localSuiteSnap = isRemoteHost
        ? null
        : (ref.watch(hostRuntimeSuiteProvider).asData?.value ??
              ref.read(hostRuntimeProvisionerProvider).snapshot);

    bool isRecommendedModelAvailable(SpeechProviderConnection c) {
      final spec = SpeechCatalog.findLocalByKind(c.kind);
      if (spec == null) return true;
      final isLoopback =
          c.endpointUrl.contains('127.0.0.1') ||
          c.endpointUrl.contains('localhost');
      if (!isLoopback) return true;
      final disc = speech.discoveries[c.id];
      if (localSuiteSnap != null) {
        final rtKind = HostRuntimeKind.tryFromWire(spec.runtimeComponentWire);
        if (rtKind != null) {
          final rt = localSuiteSnap.component(rtKind);
          final detailLow = rt.detail.toLowerCase();
          if (!rt.status.isInstalled ||
              detailLow.contains('not downloaded') ||
              detailLow.contains('downloading') ||
              detailLow.contains('missing weights')) {
            return false;
          }
        }
      } else {
        // Web / Remote Host: only show local recommended engines that the host
        // has actually discovered as connected/installed (never uninstalled stubs).
        final hasDiscovered =
            disc != null && (disc.models.isNotEmpty || disc.voices.isNotEmpty);
        if (!c.isConnected && !hasDiscovered) {
          return false;
        }
      }
      return true;
    }

    final customConns = speech.connections
        .where(
          (c) =>
              c.kind == SpeechProviderKind.customLocal ||
              c.kind == SpeechProviderKind.customHttp,
        )
        .toList(growable: false);

    final ttsConns = speech.connections
        .where(
          (c) =>
              c.enabled &&
              c.kind.supportsTts &&
              SpeechProviderKind.pickerOptions.contains(c.kind) &&
              isRecommendedModelAvailable(c),
        )
        .toList(growable: false);
    final sttConns = speech.connections
        .where(
          (c) =>
              c.enabled &&
              c.kind.supportsStt &&
              SpeechProviderKind.pickerOptions.contains(c.kind) &&
              isRecommendedModelAvailable(c),
        )
        .toList(growable: false);
    final activeTts = speech.defaultTtsConnection;
    final ttsDiscovery = activeTts == null
        ? null
        : speech.discoveries[activeTts.id];

    final customLocalConns = customConns
        .where((c) => c.kind == SpeechProviderKind.customLocal)
        .toList(growable: false);
    final customCloudConns = customConns
        .where((c) => c.kind == SpeechProviderKind.customHttp)
        .toList(growable: false);

    final showEnginesHub = widget.mode != SpeechSettingsMode.workspaceSelector;
    final showRoutingAndControls = widget.mode != SpeechSettingsMode.globalHub;
    final isWorkspaceSelector =
        widget.mode == SpeechSettingsMode.workspaceSelector;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showEnginesHub) ...[
        // 1. Unified Speech Engines Card (Local / Cloud Switch + Custom)
        AnticPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.sm,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _showCloudProviders
                            ? Icons.cloud_outlined
                            : Icons.graphic_eq_rounded,
                        size: 18,
                        color: AnticColors.emerald,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Speech Engines',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: Gap.sm,
                    runSpacing: Gap.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AnticSegmented<bool>(
                        key: const ValueKey('speech-provider-scope-switch'),
                        selected: _showCloudProviders,
                        onChanged: (v) =>
                            setState(() => _showCloudProviders = v),
                        segments: const [
                          AnticSegment(
                            value: false,
                            label: 'Local',
                            icon: Icons.memory_rounded,
                          ),
                          AnticSegment(
                            value: true,
                            label: 'Cloud',
                            icon: Icons.cloud_outlined,
                          ),
                        ],
                      ),
                      if (!_showCloudProviders)
                        AnticButton(
                          key: const ValueKey('speech-add-custom-local'),
                          label: 'Custom Local',
                          icon: Icons.add_rounded,
                          variant: AnticButtonVariant.outline,
                          onPressed: () => _openConnectionDialog(
                            context,
                            ctrl,
                            initialKind: SpeechProviderKind.customLocal,
                          ),
                        )
                      else
                        AnticButton(
                          key: const ValueKey('speech-add-provider'),
                          label: 'Custom Cloud',
                          icon: Icons.add_rounded,
                          variant: AnticButtonVariant.outline,
                          onPressed: () => _openConnectionDialog(
                            context,
                            ctrl,
                            initialKind: SpeechProviderKind.customHttp,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: Gap.xs),
              if (widget.mode == SpeechSettingsMode.globalHub) ...[
                Text(
                  'Install and configure speech engines once — shared across all workspaces.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AnticColors.textSecondary,
                  ),
                ),
                const SizedBox(height: Gap.md),
              ] else
                const SizedBox(height: Gap.sm),
              if (!_showCloudProviders) ...[
                for (final spec in SpeechCatalog.recommendedLocalModels)
                  Builder(
                    builder: (_) {
                      final conn = speech.connections
                          .where((c) => c.kind == spec.providerKind)
                          .firstOrNull;
                      return _RecommendedLocalModelCard(
                        spec: spec,
                        connection: conn,
                        discovery: conn == null
                            ? null
                            : speech.discoveries[conn.id],
                        workspaceId: widget.workspaceId,
                        deployment: deployment,
                        remoteHostLabel: remoteHostLabel,
                        onToggleEnabled: (enabled) =>
                            ctrl.setRecommendedLocalModelEnabled(spec, enabled),
                        onRemoveFromWorkspace: () =>
                            ctrl.removeRecommendedLocalModel(spec),
                        onCountOtherWorkspaces: () =>
                            ctrl.countOtherWorkspacesUsing(spec.providerKind),
                        onRuntimeReady: (comp) async {
                          final saved = await ctrl
                              .setRecommendedLocalModelEnabled(
                                spec,
                                true,
                                endpointUrl: comp.endpointUrl,
                              );
                          await ctrl.testAndDiscoverConnection(saved);
                        },
                        onTest: (c) => ctrl.testAndDiscoverConnection(c),
                        onEdit: (c) =>
                            _openConnectionDialog(context, ctrl, existing: c),
                      );
                    },
                  ),
                if (customLocalConns.isNotEmpty) ...[
                  const SizedBox(height: Gap.xs),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      'CUSTOM LOCAL',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.9,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ),
                  AnticBoundedListContainer(
                    itemCount: customLocalConns.length,
                    estimatedItemHeight: 74.0,
                    maxHeight: 280.0,
                    itemBuilder: (context, idx) {
                      final c = customLocalConns[idx];
                      return _CustomSpeechConnectionTile(
                        conn: c,
                        discovery: speech.discoveries[c.id],
                        onToggleEnabled: (v) =>
                            ctrl.toggleConnectionEnabled(c, v),
                        onTest: () => ctrl.testAndDiscoverConnection(c),
                        onEdit: () =>
                            _openConnectionDialog(context, ctrl, existing: c),
                        onDelete: () async {
                          final isGlobalScope =
                              widget.workspaceId == kGlobalSpeechScopeId;
                          final ok = await confirmAnticDelete(
                            context,
                            title: 'Delete Speech Provider?',
                            message: isGlobalScope
                                ? 'Remove "${c.name}" (${c.kind.label}) from Global Speech Engines?'
                                : 'Remove "${c.name}" (${c.kind.label}) from this workspace?',
                          );
                          if (ok) {
                            await ctrl.deleteConnection(c.id);
                          }
                        },
                      );
                    },
                  ),
                ],
              ] else ...[
                for (final spec in SpeechCatalog.defaultCloudProviders)
                  Builder(
                    builder: (_) {
                      final conn = speech.connections
                          .where((c) => c.kind == spec.providerKind)
                          .firstOrNull;
                      return _DefaultCloudProviderCard(
                        spec: spec,
                        connection: conn,
                        discovery: conn == null
                            ? null
                            : speech.discoveries[conn.id],
                        onToggleEnabled: (enabled) async {
                          if (enabled &&
                              (conn == null || conn.apiKey.trim().isEmpty)) {
                            await _openCloudConfigDialog(
                              context,
                              ctrl,
                              spec: spec,
                              existing: conn,
                            );
                          } else {
                            await ctrl.upsertDefaultCloudProvider(
                              spec,
                              enabled: enabled,
                            );
                          }
                        },
                        onConfigure: () => _openCloudConfigDialog(
                          context,
                          ctrl,
                          spec: spec,
                          existing: conn,
                        ),
                        onTest: (c) => ctrl.testAndDiscoverConnection(c),
                      );
                    },
                  ),
                if (customCloudConns.isNotEmpty) ...[
                  const SizedBox(height: Gap.xs),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      'CUSTOM CLOUD',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.9,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ),
                  AnticBoundedListContainer(
                    itemCount: customCloudConns.length,
                    estimatedItemHeight: 74.0,
                    maxHeight: 280.0,
                    itemBuilder: (context, idx) {
                      final c = customCloudConns[idx];
                      return _CustomSpeechConnectionTile(
                        conn: c,
                        discovery: speech.discoveries[c.id],
                        onToggleEnabled: (v) =>
                            ctrl.toggleConnectionEnabled(c, v),
                        onTest: () => ctrl.testAndDiscoverConnection(c),
                        onEdit: () =>
                            _openConnectionDialog(context, ctrl, existing: c),
                        onDelete: () async {
                          final isGlobalScope =
                              widget.workspaceId == kGlobalSpeechScopeId;
                          final ok = await confirmAnticDelete(
                            context,
                            title: 'Delete Speech Provider?',
                            message: isGlobalScope
                                ? 'Remove "${c.name}" (${c.kind.label}) from Global Speech Engines?'
                                : 'Remove "${c.name}" (${c.kind.label}) from this workspace?',
                          );
                          if (ok) {
                            await ctrl.deleteConnection(c.id);
                          }
                        },
                      );
                    },
                  ),
                ],
              ],
            ],
          ),
        ),
        if (showRoutingAndControls) const SizedBox(height: Gap.lg),
        ],

        if (showRoutingAndControls) ...[
        // Unified card holding Workspace Voice & Speech header + TTS + STT
        AnticPanel(
          key: const ValueKey('ws-voice-speech-card'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isWorkspaceSelector) ...[
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.sm,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.graphic_eq_rounded,
                              size: 18,
                              color: AnticColors.emerald,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Workspace Voice & Speech',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          speech.routingConfig.effectiveExecutionTarget(
                                    isRemoteWorkspace: isRemoteWorkspace,
                                  ) ==
                                  SpeechExecutionTarget.workspaceHost
                              ? 'Select which speech engines on the remote host this workspace uses.'
                              : 'Select which globally installed speech engines this workspace uses.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AnticColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    AnticButton(
                      key: const ValueKey('ws-manage-global-speech-btn'),
                      label: 'Manage Engines',
                      icon: Icons.tune_rounded,
                      variant: AnticButtonVariant.outline,
                      onPressed: () => context.push(AppRoutes.settings),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.md),
                const Divider(height: 1),
                const SizedBox(height: Gap.md),
              ],

              // 4. Adaptive Routing & Text-to-Speech (TTS)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.volume_up_rounded,
                        size: 16,
                        color: AnticColors.emerald,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Adaptive Routing & Text-to-Speech (TTS)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: Gap.xs,
                    runSpacing: Gap.xs,
                    children: [
                      AnticButton(
                        key: const ValueKey('browse-local-voices-btn'),
                        label: 'Browse Voices',
                        icon: Icons.record_voice_over_rounded,
                        variant: AnticButtonVariant.outline,
                        onPressed: () {
                          final localTtsConn = speech.connections
                              .where((c) => c.kind == SpeechProviderKind.voxcpm2)
                              .firstOrNull;
                          final ep = localTtsConn?.endpointUrl.trim().isNotEmpty == true
                              ? localTtsConn!.endpointUrl
                              : 'http://127.0.0.1:18432';
                          showDialog<void>(
                            context: context,
                            builder: (_) => VoiceCatalogBrowserDialog(
                              endpointUrl: ep,
                              activeVoiceId: speech.settings.ttsVoiceId,
                              onSelectVoice: (vid) {
                                _voiceIdCtrl.text = vid;
                                unawaited(
                                  ctrl.updateSettings(
                                    (s) => s.copyWith(ttsVoiceId: vid),
                                  ),
                                );
                              },
                              onPreviewVoice: (vid, samplePhrase) =>
                                  ctrl.speakMessage(
                                    messageId: 'voice-preview-$vid',
                                    text: samplePhrase,
                                    overrideVoiceId: vid,
                                  ),
                            ),
                          );
                        },
                      ),
                      if (activeTts != null)
                        AnticButton(
                          label: 'Discover Voices',
                          icon: Icons.refresh_rounded,
                          variant: AnticButtonVariant.outline,
                          onPressed: () =>
                              ctrl.testAndDiscoverConnection(activeTts),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: Gap.md),
              DropdownButtonFormField<SpeechRoutingPreference>(
                key: ValueKey(
                  'speech-routing-pref-${speech.routingConfig.routingPreference.wireName}',
                ),
                isExpanded: true,
                initialValue: speech.routingConfig.routingPreference,
                dropdownColor: AnticColors.obsidian,
                decoration: const InputDecoration(
                  labelText: 'Adaptive Engine Selection Priority',
                ),
                items: [
                  for (final pref in SpeechRoutingPreference.values)
                    DropdownMenuItem(
                      value: pref,
                      child: Text(pref.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (pref) {
                  if (pref != null) {
                    ctrl.updateRoutingConfig(
                      (c) => c.copyWith(routingPreference: pref),
                    );
                  }
                },
              ),
              const SizedBox(height: Gap.sm),
              if (ttsConns.isEmpty)
                Text(
                  isWorkspaceSelector
                      ? 'No TTS engines installed or enabled yet. Open Manage Engines to install or configure one.'
                      : 'Enable a local model (VoxCPM2 / SeamlessM4T v2) or cloud provider above to use Text-to-Speech.',
                  style: TextStyle(fontSize: 12, color: AnticColors.textSecondary),
                )
              else ...[
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.sm,
                  children: [
                    SizedBox(
                      width: 280,
                      child: DropdownButtonFormField<String?>(
                        key: ValueKey(
                          'tts-conn-${speech.settings.defaultTtsConnectionId}-${ttsConns.map((c) => '${c.id}:${c.enabled}').join(',')}',
                        ),
                        isExpanded: true,
                        initialValue:
                            speech.settings.defaultTtsConnectionId != null &&
                                ttsConns.any(
                                  (c) =>
                                      c.id ==
                                      speech.settings.defaultTtsConnectionId,
                                )
                            ? speech.settings.defaultTtsConnectionId
                            : null,
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'TTS Engine (Auto Adaptive or Override)',
                        ),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 15,
                                  color: AnticColors.emerald,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Auto (Adaptive Multilingual)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (final c in ttsConns)
                            DropdownMenuItem<String?>(
                              value: c.id,
                              child: Row(
                                children: [
                                  SpeechBrandLogo.forKind(c.kind, size: 15),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${c.name} (${c.kind.isLocal ? 'Local' : 'Cloud'})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (id) {
                          ctrl.updateSettings(
                            (s) => s.copyWith(defaultTtsConnectionId: () => id),
                          );
                          ctrl.updateRoutingConfig(
                            (c) => c.copyWith(manualTtsOverride: id != null),
                          );
                        },
                      ),
                    ),
                    SizedBox(
                      width: 260,
                      child: (ttsDiscovery != null &&
                              ttsDiscovery.voices.isNotEmpty)
                          ? DropdownButtonFormField<String>(
                              key: ValueKey(
                                'tts-voice-${speech.settings.ttsVoiceId}-${ttsDiscovery.voices.length}',
                              ),
                              isExpanded: true,
                              initialValue:
                                  speech.settings.ttsVoiceId.isEmpty ||
                                      !ttsDiscovery.voices.any(
                                        (v) =>
                                            v.id == speech.settings.ttsVoiceId,
                                      )
                                  ? ''
                                  : speech.settings.ttsVoiceId,
                              dropdownColor: AnticColors.obsidian,
                              decoration: const InputDecoration(
                                labelText: 'Voice',
                              ),
                              items: [
                                const DropdownMenuItem<String>(
                                  value: '',
                                  child: Text(
                                    'Auto (Match Language / Dialect)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                for (final v in ttsDiscovery.voices)
                                  DropdownMenuItem<String>(
                                    value: v.id,
                                    child: Text(
                                      '${v.name}${v.language.isNotEmpty ? ' (${v.language})' : ''}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  ctrl.updateSettings(
                                    (s) => s.copyWith(ttsVoiceId: v),
                                  );
                                }
                              },
                            )
                          : TextField(
                              controller: _voiceIdCtrl,
                              focusNode: _voiceIdFocus,
                              decoration: const InputDecoration(
                                labelText: 'Voice ID (blank = Auto)',
                              ),
                              onChanged: (v) => ctrl.updateSettings(
                                (s) => s.copyWith(ttsVoiceId: v.trim()),
                              ),
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.md),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Speed: ${speech.settings.ttsSpeed.toStringAsFixed(2)}x',
                            style: const TextStyle(fontSize: 12),
                          ),
                          Slider(
                            value: speech.settings.ttsSpeed.clamp(0.5, 2.0),
                            min: 0.5,
                            max: 2.0,
                            divisions: 15,
                            onChanged: (v) => ctrl.updateSettings(
                              (s) => s.copyWith(ttsSpeed: v),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (ttsDiscovery?.supportsPitch == true) ...[
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pitch: ${speech.settings.ttsPitch.toStringAsFixed(2)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            Slider(
                              value: speech.settings.ttsPitch.clamp(0.5, 1.5),
                              min: 0.5,
                              max: 1.5,
                              divisions: 10,
                              onChanged: (v) => ctrl.updateSettings(
                                (s) => s.copyWith(ttsPitch: v),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Enable voice output (TTS)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  value: speech.isVoiceEnabled,
                  onChanged: (v) => ctrl.setVoiceEnabled(v),
                ),
                const SizedBox(height: Gap.sm),
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 320,
                      child: TextField(
                        controller: _testTextCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Test playback phrase…',
                        ),
                      ),
                    ),
                    if (speech.isSynthesizing)
                      AnticButton(
                        label: 'Synthesizing…',
                        icon: Icons.stop_rounded,
                        busy: true,
                        variant: AnticButtonVariant.outline,
                        onPressed: ctrl.stopSpeaking,
                      )
                    else if (speech.isSpeaking)
                      AnticButton(
                        label: 'Stop',
                        icon: Icons.stop_rounded,
                        variant: AnticButtonVariant.outline,
                        onPressed: ctrl.stopSpeaking,
                      )
                    else
                      AnticButton(
                        label: 'Test Playback',
                        icon: Icons.play_arrow_rounded,
                        onPressed: () => ctrl.speakMessage(
                          messageId: 'settings-test',
                          text: _testTextCtrl.text,
                        ),
                      ),
                    if (speech.routingConfig.showPlaybackDebugTag &&
                        speech.activePlaybackMeta != null)
                      AnticTtsPlaybackDebugTag(
                        meta: speech.activePlaybackMeta!,
                        isActive: speech.isSpeaking || speech.isSynthesizing,
                      ),
                  ],
                ),
              ],
              SwitchListTile.adaptive(
                key: const ValueKey('speech-debug-tag-switch'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Show playback debug tag',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Show provider, model, and voice for TTS playback & STT transcription.',
                  style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
                ),
                value: speech.routingConfig.showPlaybackDebugTag,
                onChanged: (v) => ctrl.updateRoutingConfig(
                  (c) => c.copyWith(showPlaybackDebugTag: v),
                ),
              ),
              const SizedBox(height: Gap.md),
              const Divider(height: 1),
              const SizedBox(height: Gap.md),

              // 5. Adaptive Speech-to-Text (STT) & Post-Transcription AI Correction
              Row(
                children: [
                  Icon(
                    Icons.mic_none_rounded,
                    size: 16,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Adaptive Speech-to-Text (STT)',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.md),
              if (sttConns.isEmpty)
                Text(
                  isWorkspaceSelector
                      ? 'No STT engines installed or enabled yet. Open Manage Engines to install or configure one.'
                      : 'Enable Whisper Large V3, SeamlessM4T v2, or a cloud STT provider (Google, OpenAI, Azure) above.',
                  style: TextStyle(fontSize: 12, color: AnticColors.textSecondary),
                )
              else ...[
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.sm,
                  children: [
                    SizedBox(
                      width: 280,
                      child: DropdownButtonFormField<String?>(
                        key: ValueKey(
                          'stt-conn-${speech.settings.defaultSttConnectionId}-${sttConns.map((c) => '${c.id}:${c.enabled}').join(',')}',
                        ),
                        isExpanded: true,
                        initialValue:
                            speech.settings.defaultSttConnectionId != null &&
                                sttConns.any(
                                  (c) =>
                                      c.id ==
                                      speech.settings.defaultSttConnectionId,
                                )
                            ? speech.settings.defaultSttConnectionId
                            : null,
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'STT Engine (Auto Adaptive or Override)',
                        ),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 15,
                                  color: AnticColors.emerald,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Auto (Adaptive Multilingual)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (final c in sttConns)
                            DropdownMenuItem<String?>(
                              value: c.id,
                              child: Row(
                                children: [
                                  SpeechBrandLogo.forKind(c.kind, size: 15),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${c.name} (${c.kind.isLocal ? 'Local' : 'Cloud'})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (id) {
                          ctrl.updateSettings(
                            (s) => s.copyWith(defaultSttConnectionId: () => id),
                          );
                          ctrl.updateRoutingConfig(
                            (c) => c.copyWith(manualSttOverride: id != null),
                          );
                        },
                      ),
                    ),
                    SizedBox(
                      width: 260,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(
                          'stt-mic-${speech.settings.sttMicrophoneId}-${speech.microphones.length}',
                        ),
                        isExpanded: true,
                        initialValue:
                            speech.microphones.any(
                              (m) => m.id == speech.settings.sttMicrophoneId,
                            )
                            ? speech.settings.sttMicrophoneId
                            : '',
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'Microphone',
                        ),
                        items: [
                          if (!speech.microphones.any((m) => m.id == ''))
                            const DropdownMenuItem<String>(
                              value: '',
                              child: Text(
                                'System Default',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          for (final m in speech.microphones)
                            DropdownMenuItem<String>(
                              value: m.id,
                              child: Text(
                                m.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            ctrl.updateSettings(
                              (s) => s.copyWith(sttMicrophoneId: v),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.sm),
                Wrap(
                  spacing: Gap.md,
                  runSpacing: Gap.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      child: TextField(
                        controller: _sttLangCtrl,
                        focusNode: _sttLangFocus,
                        enabled: !speech.settings.sttAutoDetect,
                        decoration: const InputDecoration(
                          labelText: 'Recognition language (e.g. en, fr, es, ar)',
                        ),
                        onChanged: (v) => ctrl.updateSettings(
                          (s) => s.copyWith(sttLanguage: v.trim()),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 240,
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'Auto-detect language & dialect',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: speech.settings.sttAutoDetect,
                        onChanged: (v) => ctrl.updateSettings(
                          (s) => s.copyWith(sttAutoDetect: v),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.sm),
                if (speech.isRecording)
                  LiveVoiceBar(
                    liveTranscript: speech.liveTranscript,
                    detectedLanguage: speech.detectedSttLanguage,
                    sttDebugMeta: speech.routingConfig.showPlaybackDebugTag
                        ? speech.activeSttMeta
                        : null,
                    audioLevels: speech.audioLevels,
                    onCancel: ctrl.cancelRecording,
                    onStop: ctrl.stopAndTranscribe,
                  )
                else
                  Wrap(
                    spacing: Gap.md,
                    runSpacing: Gap.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AnticButton(
                        label: speech.isTranscribing
                            ? 'Transcribing…'
                            : 'Test Record & Transcribe',
                        icon: Icons.mic_rounded,
                        busy: speech.isTranscribing,
                        onPressed: speech.isTranscribing
                            ? null
                            : ctrl.startRecording,
                      ),
                      if (speech.isTranscribing)
                        AnticButton(
                          label: 'Cancel',
                          icon: Icons.close_rounded,
                          variant: AnticButtonVariant.outline,
                          onPressed: ctrl.cancelTranscription,
                        ),
                      if (speech.routingConfig.showPlaybackDebugTag &&
                          speech.activeSttMeta != null)
                        AnticSttDebugTag(
                          meta: speech.activeSttMeta!,
                          isActive: speech.isTranscribing,
                        ),
                      if (speech.lastTranscription.isNotEmpty)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Transcript: "${speech.lastTranscription}"',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AnticColors.emerald,
                                ),
                              ),
                              if (speech.lastOriginalTranscription.isNotEmpty &&
                                  speech.lastOriginalTranscription !=
                                      speech.lastTranscription)
                                Text(
                                  'Original: "${speech.lastOriginalTranscription}"',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: AnticColors.textMuted,
                                  ),
                                ),
                              if (speech.lastSttDebugNote.isNotEmpty)
                                Text(
                                  speech.lastSttDebugNote,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AnticColors.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
              SwitchListTile.adaptive(
                key: const ValueKey('speech-post-stt-ai-switch'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Post-transcription AI correction',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Review and clean up recognition errors after speaking finishes.',
                  style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
                ),
                value: speech.routingConfig.enablePostTranscriptionAiCorrection,
                onChanged: (v) => ctrl.updateRoutingConfig(
                  (c) => c.copyWith(enablePostTranscriptionAiCorrection: v),
                ),
              ),
            ],
          ),
        ),
        ],
      ],
    );
  }

  Future<void> _openCloudConfigDialog(
    BuildContext context,
    WorkspaceSpeechController ctrl, {
    required DefaultCloudSpeechProviderSpec spec,
    SpeechProviderConnection? existing,
  }) async {
    final endpointCtrl = TextEditingController(
      text: existing?.endpointUrl ?? spec.defaultEndpoint,
    );
    final apiKeyCtrl = TextEditingController(text: existing?.apiKey ?? '');
    final extraCtrl = TextEditingController(
      text: existing?.extraConfigJson ??
          jsonEncode({'modelId': spec.defaultModelId}),
    );
    var enabled = existing?.enabled ?? true;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: AnticColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AnticColors.emeraldLine),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        SpeechBrandLogo(brandId: spec.brandId, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Configure ${spec.name}',
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.md),
                    TextField(
                      controller: endpointCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Endpoint URL',
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    AnticSecretField(
                      controller: apiKeyCtrl,
                      decoration: const InputDecoration(
                        labelText: 'API Key / Subscription Key',
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    TextField(
                      controller: extraCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Model / Region JSON (optional)',
                      ),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        'Enable ${spec.name} for adaptive routing',
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: enabled,
                      onChanged: (v) => setModalState(() => enabled = v),
                    ),
                    if (err != null) ...[
                      const SizedBox(height: Gap.xs),
                      InlineMessage.error(err!),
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
                          label: 'Save',
                          onPressed: () async {
                            try {
                              if (extraCtrl.text.trim().isNotEmpty) {
                                jsonDecode(extraCtrl.text.trim());
                              }
                              await ctrl.upsertDefaultCloudProvider(
                                spec,
                                enabled: enabled,
                                endpointUrl: endpointCtrl.text,
                                apiKey: apiKeyCtrl.text,
                                extraConfigJson: extraCtrl.text,
                              );
                              if (ctx.mounted) Navigator.of(ctx).pop();
                            } catch (e) {
                              setModalState(
                                () => err = e
                                    .toString()
                                    .replaceFirst('Exception: ', ''),
                              );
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
      ),
    );
    endpointCtrl.dispose();
    apiKeyCtrl.dispose();
    extraCtrl.dispose();
  }

  Future<void> _openConnectionDialog(
    BuildContext context,
    WorkspaceSpeechController ctrl, {
    SpeechProviderConnection? existing,
    SpeechProviderKind? initialKind,
  }) async {
    var selectedKind =
        existing?.kind ?? initialKind ?? SpeechProviderKind.customHttp;
    final nameCtrl = TextEditingController(
      text: existing?.name ?? selectedKind.label,
    );
    final endpointCtrl = TextEditingController(
      text: existing?.endpointUrl ?? selectedKind.defaultEndpoint,
    );
    final apiKeyCtrl = TextEditingController(text: existing?.apiKey ?? '');
    final existingExtra = existing?.extraConfig ?? const <String, dynamic>{};
    final dialectCtrl = TextEditingController(
      text: existingExtra['specializedDialects'] is List
          ? (existingExtra['specializedDialects'] as List).join(', ')
          : (existingExtra['specializedDialects']?.toString() ?? ''),
    );
    final modelCtrl = TextEditingController(
      text: existingExtra['modelId']?.toString() ?? '',
    );
    final extraCtrl = TextEditingController(
      text: existing?.extraConfigJson ?? '{}',
    );
    var showAdvanced = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: AnticColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AnticColors.emeraldLine),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 700),
            child: Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        SpeechBrandLogo.forKind(selectedKind, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            existing == null
                                ? 'Add Speech Provider'
                                : 'Edit ${existing.name}',
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.sm),
                    DropdownButtonFormField<SpeechProviderKind>(
                      isExpanded: true,
                      initialValue: selectedKind,
                      dropdownColor: AnticColors.obsidian,
                      decoration: const InputDecoration(
                        labelText: 'Speech Engine / Provider',
                      ),
                      items: [
                        for (final k in <SpeechProviderKind>{
                          ...SpeechProviderKind.pickerOptions,
                          if (existing != null) existing.kind,
                        })
                          DropdownMenuItem(
                            value: k,
                            child: Row(
                              children: [
                                SpeechBrandLogo.forKind(k, size: 16),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${k.label} · ${k.capabilityBadge}',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AnticColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: existing != null
                          ? null
                          : (k) {
                              if (k == null) return;
                              setModalState(() {
                                selectedKind = k;
                                nameCtrl.text = k.label;
                                endpointCtrl.text = k.defaultEndpoint;
                                dialogError = null;
                              });
                            },
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _TagPill(
                          label: selectedKind.capabilityBadge,
                          color: AnticColors.emerald,
                        ),
                        _TagPill(
                          label: selectedKind.isLocal
                              ? 'Local / Offline'
                              : 'Cloud Service',
                          color: selectedKind.isLocal
                              ? AnticColors.softEmerald
                              : AnticColors.heritageGold,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      selectedKind.summary,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: Gap.md),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Connection name',
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    TextField(
                      controller: endpointCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Endpoint URL',
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    AnticSecretField(
                      controller: apiKeyCtrl,
                      decoration: InputDecoration(
                        labelText: selectedKind.requiresApiKey
                            ? 'API Key / Subscription Key (required)'
                            : 'API Key (optional for local / self-hosted)',
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    TextField(
                      controller: modelCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Model ID (optional, e.g. large-v3 or custom model ID)',
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    TextField(
                      controller: dialectCtrl,
                      decoration: const InputDecoration(
                        labelText:
                            'Specialized language / dialect tags (optional, comma-separated BCP-47)',
                      ),
                    ),
                    const SizedBox(height: Gap.xs),
                    TextButton.icon(
                      onPressed: () =>
                          setModalState(() => showAdvanced = !showAdvanced),
                      icon: Icon(
                        showAdvanced
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 16,
                      ),
                      label: const Text(
                        'Advanced provider JSON (custom paths / auth headers)',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                    if (showAdvanced)
                      TextField(
                        controller: extraCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Extra config JSON',
                          hintText:
                              '{"ttsPath":"/v1/audio/speech","sttPath":"/v1/audio/transcriptions","authHeader":"Authorization","authPrefix":"Bearer "}',
                        ),
                      ),
                    if (dialogError != null) ...[
                      const SizedBox(height: Gap.sm),
                      InlineMessage.error(dialogError!),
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
                          label: 'Save Connection',
                          onPressed: () async {
                            try {
                              final baseMap = extraCtrl.text.trim().isEmpty
                                  ? <String, dynamic>{}
                                  : Map<String, dynamic>.from(
                                      jsonDecode(extraCtrl.text.trim()) as Map,
                                    );
                              if (modelCtrl.text.trim().isNotEmpty) {
                                baseMap['modelId'] = modelCtrl.text.trim();
                              }
                              final dialects = dialectCtrl.text
                                  .split(RegExp(r'[,;\s]+'))
                                  .map((e) => e.trim())
                                  .where((e) => e.isNotEmpty)
                                  .toList();
                              if (dialects.isNotEmpty) {
                                baseMap['specializedDialects'] = dialects;
                              } else {
                                baseMap.remove('specializedDialects');
                              }
                              await ctrl.saveConnection(
                                existingId: existing?.id,
                                kind: selectedKind,
                                name: nameCtrl.text,
                                endpointUrl: endpointCtrl.text,
                                apiKey: apiKeyCtrl.text,
                                extraConfigJson: jsonEncode(baseMap),
                              );
                              if (ctx.mounted) Navigator.of(ctx).pop();
                            } catch (e) {
                              setModalState(
                                () => dialogError = e
                                    .toString()
                                    .replaceFirst('Exception: ', ''),
                              );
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
      ),
    );
    nameCtrl.dispose();
    endpointCtrl.dispose();
    apiKeyCtrl.dispose();
    dialectCtrl.dispose();
    modelCtrl.dispose();
    extraCtrl.dispose();
  }
}

class _RecommendedLocalModelCard extends ConsumerStatefulWidget {
  const _RecommendedLocalModelCard({
    required this.spec,
    required this.connection,
    required this.discovery,
    required this.workspaceId,
    required this.deployment,
    required this.remoteHostLabel,
    required this.onToggleEnabled,
    required this.onRemoveFromWorkspace,
    required this.onCountOtherWorkspaces,
    required this.onRuntimeReady,
    required this.onTest,
    required this.onEdit,
  });

  final RecommendedLocalSpeechModel spec;
  final SpeechProviderConnection? connection;
  final SpeechCapabilitiesDiscovery? discovery;
  final String workspaceId;
  final DeploymentType deployment;
  final String remoteHostLabel;
  final ValueChanged<bool> onToggleEnabled;
  final Future<void> Function() onRemoveFromWorkspace;
  final Future<int> Function() onCountOtherWorkspaces;
  final Future<void> Function(HostRuntimeComponentState) onRuntimeReady;
  final ValueChanged<SpeechProviderConnection> onTest;
  final ValueChanged<SpeechProviderConnection> onEdit;

  @override
  ConsumerState<_RecommendedLocalModelCard> createState() =>
      _RecommendedLocalModelCardState();
}

class _RecommendedLocalModelCardState
    extends ConsumerState<_RecommendedLocalModelCard> {
  HostRuntimeSuiteSnapshot? _remoteSnap;
  bool _actionBusy = false;
  String? _actionError;
  StreamSubscription<void>? _remoteSub;
  Timer? _remoteDebounce;

  bool get _isRemote => kIsWeb || widget.deployment != DeploymentType.local;

  HostRuntimeKind get _runtimeKind =>
      HostRuntimeKind.tryFromWire(widget.spec.runtimeComponentWire) ??
      HostRuntimeKind.speechStt;

  @override
  void initState() {
    super.initState();
    if (_isRemote) {
      _remoteSub = WorkspaceSyncBus.instance.remoteRuntimeChangedStream.listen((
        _,
      ) {
        if (!mounted || !_isRemote) return;
        _remoteDebounce?.cancel();
        _remoteDebounce = Timer(const Duration(milliseconds: 500), () {
          if (mounted) unawaited(_refreshRemote(force: true));
        });
      });
      Future.microtask(() => _refreshRemote(force: false));
    }
  }

  @override
  void dispose() {
    _remoteDebounce?.cancel();
    _remoteSub?.cancel();
    super.dispose();
  }

  Future<void> _refreshRemote({required bool force}) async {
    if (!mounted || !_isRemote) return;
    final host = await HostRuntimeSuiteRemoteClient.resolveHost(
      ref,
      workspaceId: widget.workspaceId,
      remoteHostLabel: widget.remoteHostLabel,
    );
    if (!mounted || host == null) return;
    try {
      final snap = await HostRuntimeSuiteRemoteClient.fetchStatus(
        origin: host.origin,
        token: host.token,
        force: force,
      );
      if (mounted && snap != null) {
        setState(() {
          _remoteSnap = snap;
          _actionError = null;
        });
      }
    } catch (_) {}
  }

  Future<void> _runRuntimeAction(String action) async {
    if (_actionBusy) return;
    setState(() {
      _actionBusy = true;
      _actionError = null;
    });
    try {
      HostRuntimeComponentState resultState;
      if (_isRemote) {
        final host = await HostRuntimeSuiteRemoteClient.resolveHost(
          ref,
          workspaceId: widget.workspaceId,
          remoteHostLabel: widget.remoteHostLabel,
        );
        if (host == null) throw Exception('Host server unavailable.');
        final snap = await HostRuntimeSuiteRemoteClient.runAction(
          origin: host.origin,
          token: host.token,
          kind: _runtimeKind,
          action: action,
          workspaceId: widget.workspaceId,
        );
        if (mounted) setState(() => _remoteSnap = snap);
        resultState = snap.component(_runtimeKind);
      } else {
        final prov = ref.read(hostRuntimeProvisionerProvider);
        switch (action) {
          case 'install':
            resultState = await prov.install(_runtimeKind);
            break;
          case 'start':
            resultState = await prov.start(_runtimeKind);
            break;
          case 'stop':
            resultState = await prov.stop(_runtimeKind);
            break;
          case 'uninstall':
            resultState = await prov.uninstall(_runtimeKind);
            break;
          default:
            resultState = await prov.refresh(_runtimeKind);
        }
      }
      if (resultState.status.isActive) {
        await widget.onRuntimeReady(resultState);
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        setState(() => _actionError = msg);
        AnticToast.showError(context, msg, title: widget.spec.name);
      }
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _confirmUninstall() async {
    int otherCount = 0;
    try {
      if (_isRemote) {
        final host = await HostRuntimeSuiteRemoteClient.resolveHost(
          ref,
          workspaceId: widget.workspaceId,
          remoteHostLabel: widget.remoteHostLabel,
        );
        if (host != null) {
          otherCount = await HostRuntimeSuiteRemoteClient.queryOtherWorkspaceCount(
            origin: host.origin,
            token: host.token,
            kind: _runtimeKind,
            workspaceId: widget.workspaceId,
          );
        }
      } else {
        otherCount = await widget.onCountOtherWorkspaces();
      }
    } catch (_) {}
    if (!mounted) return;

    final isGlobalScope = widget.workspaceId == kGlobalSpeechScopeId;
    if (otherCount > 0 && !isGlobalScope) {
      final ok = await confirmAnticDelete(
        context,
        title: 'Remove ${widget.spec.name} from this workspace?',
        message:
            '${widget.spec.name} is also used by $otherCount other workspace${otherCount == 1 ? '' : 's'}. Removing it here disables it for this workspace while keeping the shared installed files on disk.',
        confirmLabel: 'Remove Here',
      );
      if (ok) {
        await widget.onRemoveFromWorkspace();
      }
      return;
    }

    final ok = await confirmAnticDelete(
      context,
      title: 'Uninstall ${widget.spec.name}?',
      message: isGlobalScope
          ? (otherCount > 0
                ? '${widget.spec.name} is used by $otherCount workspace${otherCount == 1 ? '' : 's'}. Uninstalling removes its shared runtime files from this device.'
                : 'ANTIC will remove ${widget.spec.name} and uninstall its runtime files from disk.')
          : 'No other workspace uses ${widget.spec.name}. ANTIC will remove it from this workspace and uninstall its runtime files from disk.',
      confirmLabel: 'Uninstall',
    );
    if (ok) {
      await widget.onRemoveFromWorkspace();
      await _runRuntimeAction('uninstall');
    }
  }

  Color _statusColor(HostRuntimeStatus s) => switch (s) {
    HostRuntimeStatus.running || HostRuntimeStatus.ready => AnticColors.emerald,
    HostRuntimeStatus.installedStopped => AnticColors.softEmerald,
    HostRuntimeStatus.installing ||
    HostRuntimeStatus.starting ||
    HostRuntimeStatus.uninstalling => AnticColors.heritageGold,
    HostRuntimeStatus.error => AnticColors.danger,
    HostRuntimeStatus.notInstalled => AnticColors.textMuted,
  };

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final spec = widget.spec;
    final connection = widget.connection;
    final enabled = connection?.enabled ?? false;

    final suiteSnap = _isRemote
        ? _remoteSnap
        : (ref.watch(hostRuntimeSuiteProvider).asData?.value ??
              ref.read(hostRuntimeProvisionerProvider).snapshot);
    final rt =
        suiteSnap?.component(_runtimeKind) ??
        HostRuntimeComponentState(
          kind: _runtimeKind,
          endpointUrl: spec.defaultEndpoint,
        );
    final isInstalled = rt.status.isInstalled;
    final effectiveEnabled = isInstalled && enabled;
    final busy = _actionBusy || rt.status.isBusy;
    final isDownloadingWeights =
        rt.status == HostRuntimeStatus.running &&
        rt.detail.startsWith('Downloading model weights');
    double? weightDownloadFraction;
    if (isDownloadingWeights) {
      final m = RegExp(r'\((\d+)\s*/\s*(\d+)\s*MB\)').firstMatch(rt.detail);
      if (m != null) {
        final dl = double.tryParse(m.group(1) ?? '') ?? 0;
        final tot = double.tryParse(m.group(2) ?? '') ?? 0;
        if (tot > 0) weightDownloadFraction = (dl / tot).clamp(0.0, 1.0);
      }
    }
    final statusCol = isDownloadingWeights
        ? AnticColors.heritageGold
        : _statusColor(rt.status);
    final statusLabel = isDownloadingWeights
        ? 'Downloading Weights'
        : rt.status.label;
    final showProgress =
        (rt.status == HostRuntimeStatus.installing &&
            rt.progressStage.isNotEmpty) ||
        isDownloadingWeights;
    final errorMsg =
        _actionError ??
        (rt.lastError != null && rt.lastError!.trim().isNotEmpty
            ? rt.lastError
            : (connection?.lastError != null &&
                      connection!.lastError!.trim().isNotEmpty
                  ? connection.lastError
                  : null));

    final isInstalling =
        rt.status == HostRuntimeStatus.installing ||
        (_actionBusy && !rt.status.isInstalled);
    final isStarting = rt.status == HostRuntimeStatus.starting;

    Widget buildHeaderDetails() => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: SpeechBrandLogo(brandId: spec.brandId, size: 22),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    spec.name,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  _TagPill(
                    label: spec.capabilitySummary,
                    color: AnticColors.emerald,
                  ),
                  _TagPill(
                    label: spec.license,
                    color: AnticColors.softEmerald,
                  ),
                  _TagPill(label: statusLabel, color: statusCol),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                spec.hardwareRequirements,
                style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
              ),
              if (widget.discovery != null &&
                  widget.discovery!.languages.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  'Languages: ${widget.discovery!.languages.take(10).join(', ')}'
                  '${widget.discovery!.languages.length > 10 ? ' (+${widget.discovery!.languages.length - 10})' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AnticColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    Widget buildActionControls({bool compact = false}) => Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: compact ? WrapAlignment.start : WrapAlignment.end,
      children: [
        if (!isInstalled)
          AnticButton(
            key: ValueKey('speech-rec-install-${spec.id}'),
            label: isInstalling ? 'Installing…' : 'Install',
            icon: Icons.download_rounded,
            variant: AnticButtonVariant.outline,
            busy: busy,
            onPressed: busy ? null : () => _runRuntimeAction('install'),
          )
        else ...[
          if (rt.status != HostRuntimeStatus.running)
            AnticButton(
              key: ValueKey('speech-rec-start-${spec.id}'),
              label: isStarting ? 'Starting…' : 'Start',
              icon: Icons.play_arrow_rounded,
              variant: AnticButtonVariant.outline,
              busy: busy,
              onPressed: busy ? null : () => _runRuntimeAction('start'),
            )
          else
            AnticButton(
              key: ValueKey('speech-rec-stop-${spec.id}'),
              label: busy ? 'Stopping…' : 'Stop',
              icon: Icons.stop_rounded,
              variant: AnticButtonVariant.outline,
              busy: busy,
              onPressed: busy ? null : () => _runRuntimeAction('stop'),
            ),
          IconButton(
            key: ValueKey('speech-rec-uninstall-${spec.id}'),
            tooltip: 'Remove or uninstall ${spec.name}',
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 16,
              color: AnticColors.textMuted,
            ),
            onPressed: busy ? null : _confirmUninstall,
          ),
          Tooltip(
            message: effectiveEnabled
                ? 'Disable ${spec.name} in this workspace'
                : 'Use shared ${spec.name} in this workspace',
            child: Switch.adaptive(
              key: ValueKey('speech-rec-enable-${spec.id}'),
              value: effectiveEnabled,
              onChanged: (v) async {
                widget.onToggleEnabled(v);
                if (v && rt.status == HostRuntimeStatus.installedStopped) {
                  await _runRuntimeAction('start');
                }
              },
            ),
          ),
        ],
      ],
    );

    // Unified single-card layout (UI Pro Max: zero nested card-inside-card,
    // single official brand logo, single title, responsive <520px stacking).
    return Container(
      key: ValueKey('speech-rec-model-${spec.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: effectiveEnabled ? AnticColors.emeraldLine : AnticColors.hairline,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 520;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isNarrow) ...[
                buildHeaderDetails(),
                const SizedBox(height: 10),
                buildActionControls(compact: true),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: buildHeaderDetails()),
                    const SizedBox(width: 12),
                    buildActionControls(),
                  ],
                ),
              if (showProgress) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        isDownloadingWeights ? rt.detail : rt.progressStage,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: AnticColors.heritageGold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${(((isDownloadingWeights ? (weightDownloadFraction ?? 0.0) : rt.progressFraction)) * 100).round()}%',
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: isDownloadingWeights
                      ? (weightDownloadFraction != null &&
                                weightDownloadFraction > 0
                            ? weightDownloadFraction
                            : null)
                      : (rt.progressFraction > 0 ? rt.progressFraction : null),
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(4),
                  color: isDownloadingWeights
                      ? AnticColors.heritageGold
                      : AnticColors.emerald,
                  backgroundColor: AnticColors.hairline,
                ),
              ],
              if (connection != null && isInstalled) ...[
                const SizedBox(height: 8),
                Divider(
                  height: 1,
                  color: AnticColors.hairline.withValues(alpha: 0.6),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        connection.endpointUrl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontFamily: 'monospace',
                          color: AnticColors.textMuted,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => widget.onTest(connection),
                      child: const Text('Test', style: TextStyle(fontSize: 11.5)),
                    ),
                    IconButton(
                      tooltip: 'Configure endpoint / dialects',
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 15,
                        color: AnticColors.textSecondary,
                      ),
                      onPressed: () => widget.onEdit(connection),
                    ),
                  ],
                ),
              ],
              if (errorMsg != null) ...[
                const SizedBox(height: 6),
                Text(
                  errorMsg,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: AnticColors.danger),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _DefaultCloudProviderCard extends StatelessWidget {
  const _DefaultCloudProviderCard({
    required this.spec,
    required this.connection,
    required this.discovery,
    required this.onToggleEnabled,
    required this.onConfigure,
    required this.onTest,
  });

  final DefaultCloudSpeechProviderSpec spec;
  final SpeechProviderConnection? connection;
  final SpeechCapabilitiesDiscovery? discovery;
  final ValueChanged<bool> onToggleEnabled;
  final VoidCallback onConfigure;
  final ValueChanged<SpeechProviderConnection> onTest;

  @override
  Widget build(BuildContext context) {
    final enabled = connection?.enabled ?? false;
    final hasKey = connection?.apiKey.trim().isNotEmpty ?? false;
    final capBadge = spec.supportsStt && spec.supportsTts
        ? 'STT + TTS'
        : (spec.supportsStt ? 'STT' : 'TTS');

    final discoveredMeta = <String>[
      if (discovery != null && discovery!.languages.isNotEmpty)
        '${formatCompactCount(discovery!.languages.length)} languages',
      if (discovery != null && discovery!.voices.isNotEmpty)
        '${formatCompactCount(discovery!.voices.length)} voices',
    ].join(' · ');

    Widget buildCloudInfo() => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: SpeechBrandLogo(brandId: spec.brandId, size: 22),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    spec.name,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  _TagPill(label: capBadge, color: AnticColors.emerald),
                  _TagPill(
                    label: connection?.isConnected == true
                        ? 'Connected'
                        : (hasKey ? 'Configured' : 'Key Required'),
                    color: connection?.isConnected == true
                        ? AnticColors.emerald
                        : (hasKey
                              ? AnticColors.softEmerald
                              : AnticColors.heritageGold),
                  ),
                ],
              ),
              if (discoveredMeta.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  discoveredMeta,
                  style: TextStyle(
                    fontSize: 11,
                    color: AnticColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    Widget buildCloudActions() => Wrap(
      spacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton(
          key: ValueKey('speech-cloud-cfg-${spec.id}'),
          onPressed: onConfigure,
          child: Text(
            hasKey ? 'Configure' : 'Set Key',
            style: const TextStyle(fontSize: 11.5),
          ),
        ),
        if (connection != null && hasKey)
          TextButton(
            onPressed: () => onTest(connection!),
            child: const Text('Test', style: TextStyle(fontSize: 11.5)),
          ),
        Switch.adaptive(
          key: ValueKey('speech-cloud-enable-${spec.id}'),
          value: enabled,
          onChanged: onToggleEnabled,
        ),
      ],
    );

    return Container(
      key: ValueKey('speech-cloud-provider-${spec.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: enabled ? AnticColors.emeraldLine : AnticColors.hairline,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 480;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isNarrow) ...[
                buildCloudInfo(),
                const SizedBox(height: 8),
                buildCloudActions(),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: buildCloudInfo()),
                    const SizedBox(width: 6),
                    buildCloudActions(),
                  ],
                ),
              if (connection?.lastError != null &&
                  connection!.lastError!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  connection!.lastError!,
                  style: TextStyle(fontSize: 11, color: AnticColors.danger),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _CustomSpeechConnectionTile extends StatelessWidget {
  const _CustomSpeechConnectionTile({
    required this.conn,
    required this.discovery,
    required this.onToggleEnabled,
    required this.onTest,
    required this.onEdit,
    required this.onDelete,
  });

  final SpeechProviderConnection conn;
  final SpeechCapabilitiesDiscovery? discovery;
  final ValueChanged<bool> onToggleEnabled;
  final VoidCallback onTest;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final statusColor = conn.isConnected
        ? AnticColors.emerald
        : conn.lastError != null
        ? AnticColors.danger
        : AnticColors.heritageGold;
    final statusLabel = conn.isConnected
        ? 'Connected'
        : conn.lastError != null
        ? 'Error'
        : 'Unverified';
    final dialects = conn.extraConfig['specializedDialects'];
    final dialectLabel = dialects is List && dialects.isNotEmpty
        ? dialects.join(', ')
        : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SpeechBrandLogo.forKind(conn.kind, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      conn.name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    _TagPill(
                      label: conn.kind.capabilityBadge,
                      color: AnticColors.emerald,
                    ),
                    _TagPill(
                      label: conn.kind.isLocal ? 'Custom Local' : 'Custom Cloud',
                      color: conn.kind.isLocal
                          ? AnticColors.softEmerald
                          : AnticColors.heritageGold,
                    ),
                    if (dialectLabel.isNotEmpty)
                      _TagPill(
                        label: 'Dialects: $dialectLabel',
                        color: AnticColors.emerald,
                      ),
                    _TagPill(label: statusLabel, color: statusColor),
                  ],
                ),
              ),
              Switch.adaptive(
                value: conn.enabled,
                onChanged: onToggleEnabled,
              ),
              TextButton(onPressed: onTest, child: const Text('Test')),
              IconButton(
                tooltip: 'Edit connection',
                icon: Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: AnticColors.textSecondary,
                ),
                onPressed: onEdit,
              ),
              IconButton(
                tooltip: 'Delete connection',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 17,
                  color: AnticColors.danger,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
          Text(
            '${conn.kind.label} · ${conn.endpointUrl}'
            '${discovery != null && discovery!.discoveryNote.isNotEmpty ? ' · ${discovery!.discoveryNote}' : ''}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (conn.lastError != null) ...[
            const SizedBox(height: 4),
            Text(
              conn.lastError!,
              style: TextStyle(fontSize: 11, color: AnticColors.danger),
            ),
          ],
        ],
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
