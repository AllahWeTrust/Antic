import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../application/agent/studio_controller.dart';
import '../../../application/app_prefs_provider.dart';
import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../application/server/remote_proxy_resolver.dart';
import '../../../application/server/workspace_bundle_service.dart';
import '../../../application/server/workspace_sync_service.dart';
import '../../../application/speech/workspace_speech_controller.dart';
import '../../../application/workspace/workspace_list_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/antic_secret_field.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../core/widgets/deployment_style.dart';
import '../../../core/widgets/provider_logo.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/runtime/host_runtime_suite.dart';
import '../../../domain/runtime/managed_runtime.dart';
import '../../../domain/speech/speech_routing.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../infrastructure/platform/file_download_helper.dart';
import 'voice_speech_settings_view.dart';

/// Workspace-level management dashboard:
/// - Identity, deployment & storage location
/// (Model management lives in Models; settings export/import lives in Settings.)
class WorkspaceSectionView extends ConsumerWidget {
  const WorkspaceSectionView({
    super.key,
    required this.workspace,
    required this.studio,
    required this.controller,
  });

  final Workspace workspace;
  final StudioState studio;
  final StudioController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    AnticColors.of(context);
    final hub = ref.watch(modelHubControllerProvider(workspace.id));

    return AnticKeyboardScrollScope(
      builder: (context, scrollCtrl) => SingleChildScrollView(
        controller: scrollCtrl,
        padding: const EdgeInsets.all(Gap.xxl),
        child: Center(
          child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          workspace.deployment.icon,
                          size: 20,
                          color: workspace.deployment.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            workspace.name,
                            style: const TextStyle(
                              fontFamily: AnticTheme.displayFont,
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AnticRadii.pill),
                            border: Border.all(color: AnticColors.hairline),
                          ),
                          child: Text(
                            workspace.deployment.label,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: workspace.deployment.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Host location: ${workspace.location}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (workspace.description != null &&
                        workspace.description!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        workspace.description!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: Gap.md),
                    Wrap(
                      spacing: Gap.md,
                      runSpacing: Gap.sm,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${formatCompactCount(studio.agents.length)} agents · '
                          '${formatCompactCount(studio.relationships.length)} relationships · '
                          '${formatCompactCount(hub.models.length)} registered models · '
                          '${formatCompactCount(hub.providers.length)} provider connections',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        AnticButton(
                          key: const ValueKey('workspace-export-bundle'),
                          label: 'Export Workspace',
                          icon: Icons.file_download_outlined,
                          variant: AnticButtonVariant.outline,
                          onPressed: () => _exportWorkspaceBundle(context, ref),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.lg),
              _WorkspaceExecutionTargetsCard(workspace: workspace),
              const SizedBox(height: Gap.lg),
              VoiceSpeechSettingsView(
                workspaceId: workspace.id,
                mode: SpeechSettingsMode.workspaceSelector,
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Future<void> _exportWorkspaceBundle(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
      final sync = WorkspaceSyncService(
        agentRepo: ref.read(agentRepositoryProvider),
        modelRepo: ref.read(modelRepositoryProvider),
        prefsStore: ref.read(appPrefsStoreProvider),
        speechRepo: ref.read(speechRepositoryProvider),
        workspaceRepo: ref.read(workspaceRepositoryProvider),
        usageRepo: ref.read(usageRepositoryProvider),
      );
      final snap = await sync.exportSnapshot(workspace.id);
      final bundle = WorkspaceBundleHelper.buildBundle(
        name: workspace.name,
        description: workspace.description,
        snapshot: snap,
      );
      final jsonStr = const JsonEncoder.withIndent('  ').convert(bundle);
      final filename = WorkspaceBundleHelper.suggestedFileName(workspace.name);
      final saved = await saveTextFileDownload(
        filename: filename,
        content: jsonStr,
        preferredDirectory:
            !kIsWeb && workspace.deployment == DeploymentType.local
                ? workspace.location
                : null,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            kIsWeb
                ? 'Exported workspace bundle ($saved).'
                : 'Exported workspace bundle to $saved',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Export failed: ${e.toString().replaceFirst("Exception: ", "")}',
          ),
        ),
      );
    }
  }
}

/// Shown on **every** workspace (Local AND Remote) so the user can inspect
/// globally installed runtimes at a glance AND switch both **Model & Media
/// Runtimes** and **Voice & Speech** between **This Device** and **Remote Host**
/// (with an inline remote server picker/URL when offloading a Local workspace).
class _WorkspaceExecutionTargetsCard extends ConsumerStatefulWidget {
  const _WorkspaceExecutionTargetsCard({required this.workspace});

  final Workspace workspace;

  @override
  ConsumerState<_WorkspaceExecutionTargetsCard> createState() =>
      _WorkspaceExecutionTargetsCardState();
}

class _WorkspaceExecutionTargetsCardState
    extends ConsumerState<_WorkspaceExecutionTargetsCard> {
  late bool _preferLocalRuntime;
  bool _loadingRuntimePref = true;
  final _remoteUrlCtrl = TextEditingController();
  final _remoteTokenCtrl = TextEditingController();
  String _savedRemoteOrigin = '';
  bool _savingRemote = false;

  @override
  void initState() {
    super.initState();
    _preferLocalRuntime = !widget.workspace.isRemote;
    _loadPrefs();
  }

  @override
  void didUpdateWidget(covariant _WorkspaceExecutionTargetsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspace.id != widget.workspace.id) {
      _preferLocalRuntime = !widget.workspace.isRemote;
      _loadPrefs();
    }
  }

  @override
  void dispose() {
    _remoteUrlCtrl.dispose();
    _remoteTokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final store = ref.read(appPrefsStoreProvider);
    final pref = await RemoteProxyResolver.preferLocalDeviceRuntime(
      prefsStore: store,
      workspaceId: widget.workspace.id,
      isRemoteWorkspace: widget.workspace.isRemote,
    );
    final custom = await RemoteProxyResolver.readCustomRemoteHost(
      prefsStore: store,
      workspaceId: widget.workspace.id,
    );
    if (!mounted) return;
    _remoteUrlCtrl.text = custom.origin;
    _remoteTokenCtrl.text = custom.token;
    setState(() {
      _preferLocalRuntime = pref;
      _savedRemoteOrigin = custom.origin;
      _loadingRuntimePref = false;
    });
  }

  Future<void> _setRuntimeTarget(bool preferLocal) async {
    setState(() => _preferLocalRuntime = preferLocal);
    await RemoteProxyResolver.setPreferLocalDeviceRuntime(
      prefsStore: ref.read(appPrefsStoreProvider),
      workspaceId: widget.workspace.id,
      preferLocalDevice: preferLocal,
    );
  }

  Future<void> _saveCustomRemoteHost({String? presetOrigin}) async {
    final url = (presetOrigin ?? _remoteUrlCtrl.text).trim();
    if (presetOrigin != null) {
      _remoteUrlCtrl.text = url;
    }
    setState(() => _savingRemote = true);
    try {
      await RemoteProxyResolver.saveCustomRemoteHost(
        prefsStore: ref.read(appPrefsStoreProvider),
        workspaceId: widget.workspace.id,
        origin: url,
        token: _remoteTokenCtrl.text.trim(),
      );
      final saved = await RemoteProxyResolver.readCustomRemoteHost(
        prefsStore: ref.read(appPrefsStoreProvider),
        workspaceId: widget.workspace.id,
      );
      await ref
          .read(workspaceSpeechControllerProvider(widget.workspace.id).notifier)
          .refresh();
      if (!mounted) return;
      setState(() => _savedRemoteOrigin = saved.origin);
    } finally {
      if (mounted) setState(() => _savingRemote = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final ws = widget.workspace;
    final speech = ref.watch(workspaceSpeechControllerProvider(ws.id));
    final speechCtrl = ref.read(
      workspaceSpeechControllerProvider(ws.id).notifier,
    );
    final speechTarget = speech.routingConfig.effectiveExecutionTarget(
      isRemoteWorkspace: ws.isRemote,
    );
    final usesRemoteHost =
        !_preferLocalRuntime ||
        speechTarget == SpeechExecutionTarget.workspaceHost;
    final showCustomRemoteConfig = !kIsWeb && !ws.isRemote && usesRemoteHost;

    // Live status of globally installed runtimes (read-only status chips —
    // zero duplicate install buttons!)
    final managedState = ref.watch(managedRuntimeStateProvider).asData?.value;
    final suiteSnap = !kIsWeb
        ? (ref.watch(hostRuntimeSuiteProvider).asData?.value ??
              ref.read(hostRuntimeProvisionerProvider).snapshot)
        : null;
    final ollamaState = suiteSnap?.component(HostRuntimeKind.ollama);
    final comfyState = suiteSnap?.component(HostRuntimeKind.comfyui);

    final knownRemoteHosts = ref
        .watch(workspaceListControllerProvider)
        .items
        .where((w) => w.isRemote && w.location.trim().isNotEmpty)
        .map((w) => (name: w.name, location: w.location.trim()))
        .toList(growable: false);

    final remoteHostDisplay = ws.isRemote
        ? ws.location
        : (_savedRemoteOrigin.isNotEmpty
              ? _savedRemoteOrigin
              : 'configured remote host');

    return AnticPanel(
      key: const ValueKey('ws-remote-execution-targets-card'),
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
                    Icons.alt_route_rounded,
                    size: 18,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Workspace Runtimes & Execution',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              AnticButton(
                key: const ValueKey('ws-exec-manage-global-btn'),
                label: 'Manage Global',
                icon: Icons.tune_rounded,
                variant: AnticButtonVariant.outline,
                onPressed: () => context.push(AppRoutes.settings),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            kIsWeb
                ? 'Browser sessions route local runtimes & speech through the connected host server.'
                : 'Choose whether this workspace runs local runtimes & speech engines on this device or a remote host.',
            style: TextStyle(
              fontSize: 12,
              color: AnticColors.textSecondary,
            ),
          ),

          if (!kIsWeb) ...[
            const SizedBox(height: Gap.sm),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _RuntimeStatusChip(
                  icon: const ProviderLogo(
                    kind: ProviderKind.anticManagedRuntime,
                    size: 13,
                  ),
                  label: 'Managed Runtime',
                  status: switch (managedState?.status) {
                    ManagedRuntimeStatus.runningHealthy => 'Running',
                    ManagedRuntimeStatus.installedStopped => 'Installed',
                    ManagedRuntimeStatus.installing => 'Installing…',
                    ManagedRuntimeStatus.starting => 'Starting…',
                    _ => 'Not Installed',
                  },
                  active:
                      managedState?.status ==
                      ManagedRuntimeStatus.runningHealthy,
                  installed: managedState?.status.isInstalled == true,
                ),
                _RuntimeStatusChip(
                  icon: const ProviderLogo(kind: ProviderKind.ollama, size: 13),
                  label: 'Ollama',
                  status: ollamaState == null
                      ? 'Checking…'
                      : (ollamaState.status.isActive
                            ? 'Running'
                            : ollamaState.status.label),
                  active: ollamaState?.status.isActive == true,
                  installed: ollamaState?.status.isInstalled == true,
                ),
                _RuntimeStatusChip(
                  icon: const ProviderLogo(
                    kind: ProviderKind.comfyUi,
                    size: 13,
                  ),
                  label: 'ComfyUI',
                  status: comfyState == null
                      ? 'Checking…'
                      : (comfyState.status.isActive
                            ? 'Running'
                            : comfyState.status.label),
                  active: comfyState?.status.isActive == true,
                  installed: comfyState?.status.isInstalled == true,
                ),
              ],
            ),
            // Only show This Device | Remote Host switches when connected to a
            // Remote workspace from Desktop — on Local workspaces, runtimes &
            // speech always run on this device without confusing the user.
            if (ws.isRemote) ...[
            const SizedBox(height: Gap.md),
            const Divider(height: 1),
            const SizedBox(height: Gap.md),

            // 1. Model & Media Runtimes
            Wrap(
              spacing: Gap.md,
              runSpacing: Gap.sm,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.memory_rounded,
                          size: 16,
                          color: AnticColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Model & Media Runtimes',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _preferLocalRuntime
                                  ? 'Ollama, Managed Runtime & ComfyUI run on this device.'
                                  : 'Ollama, Managed Runtime & ComfyUI proxy to $remoteHostDisplay.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IgnorePointer(
                  ignoring: _loadingRuntimePref,
                  child: AnimatedOpacity(
                    opacity: _loadingRuntimePref ? 0.55 : 1.0,
                    duration: const Duration(milliseconds: 120),
                    child: AnticSegmented<bool>(
                      key: const ValueKey('ws-runtime-exec-target-switch'),
                      selected: _preferLocalRuntime,
                      onChanged: _setRuntimeTarget,
                      segments: const [
                        AnticSegment(
                          value: true,
                          label: 'This Device',
                          icon: Icons.laptop_rounded,
                        ),
                        AnticSegment(
                          value: false,
                          label: 'Remote Host',
                          icon: Icons.dns_outlined,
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

            // 2. Voice & Speech
            Wrap(
              spacing: Gap.md,
              runSpacing: Gap.sm,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.graphic_eq_rounded,
                          size: 16,
                          color: AnticColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Voice & Speech',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              speechTarget == SpeechExecutionTarget.localDevice
                                  ? 'STT & TTS run locally using this device\'s global engines.'
                                  : 'STT & TTS proxy to $remoteHostDisplay.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                AnticSegmented<SpeechExecutionTarget>(
                  key: const ValueKey('ws-speech-exec-target-switch'),
                  selected: speechTarget,
                  onChanged: (target) async {
                    await speechCtrl.updateRoutingConfig(
                      (c) => c.copyWith(
                        executionTarget: target,
                        executionTargetExplicit: true,
                      ),
                    );
                    await speechCtrl.refresh();
                  },
                  segments: const [
                    AnticSegment(
                      value: SpeechExecutionTarget.localDevice,
                      label: 'This Device',
                      icon: Icons.laptop_rounded,
                    ),
                    AnticSegment(
                      value: SpeechExecutionTarget.workspaceHost,
                      label: 'Remote Host',
                      icon: Icons.dns_outlined,
                    ),
                  ],
                ),
              ],
            ),
            ],

            // 3. Inline Remote Host picker when offloading a Local workspace
            if (showCustomRemoteConfig) ...[
              const SizedBox(height: Gap.md),
              Container(
                key: const ValueKey('ws-local-remote-host-config'),
                padding: const EdgeInsets.all(Gap.md),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Remote ANTIC Host',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _savedRemoteOrigin.isEmpty
                          ? 'Pick a connected server or enter a remote ANTIC server URL to route requests remotely.'
                          : 'Routing remote targets to $_savedRemoteOrigin',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: _savedRemoteOrigin.isEmpty
                            ? AnticColors.heritageGold
                            : AnticColors.emerald,
                      ),
                    ),
                    if (knownRemoteHosts.isNotEmpty) ...[
                      const SizedBox(height: Gap.sm),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final h in knownRemoteHosts)
                            ActionChip(
                              avatar: Icon(
                                Icons.dns_outlined,
                                size: 14,
                                color: AnticColors.emerald,
                              ),
                              label: Text(
                                '${h.name} (${h.location})',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onPressed: () => _saveCustomRemoteHost(
                                presetOrigin: h.location,
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: Gap.sm),
                    Wrap(
                      spacing: Gap.sm,
                      runSpacing: Gap.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 280,
                          child: TextField(
                            key: const ValueKey('ws-custom-remote-url-field'),
                            controller: _remoteUrlCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Remote Server URL',
                              hintText: 'https://your-antic-server.com',
                              isDense: true,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: AnticSecretField(
                            key: const ValueKey('ws-custom-remote-token-field'),
                            controller: _remoteTokenCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Access Token (optional)',
                              hintText: 'Bearer / X-Antic-Token',
                              isDense: true,
                            ),
                          ),
                        ),
                        AnticButton(
                          key: const ValueKey('ws-custom-remote-save-btn'),
                          label: 'Apply',
                          icon: Icons.check_rounded,
                          busy: _savingRemote,
                          onPressed: _savingRemote
                              ? null
                              : () => _saveCustomRemoteHost(),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _RuntimeStatusChip extends StatelessWidget {
  const _RuntimeStatusChip({
    required this.icon,
    required this.label,
    required this.status,
    required this.active,
    required this.installed,
  });

  final Widget icon;
  final String label;
  final String status;
  final bool active;
  final bool installed;

  @override
  Widget build(BuildContext context) {
    final dotColor = active
        ? AnticColors.emerald
        : (installed ? AnticColors.softEmerald : AnticColors.textMuted);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        border: Border.all(
          color: active
              ? AnticColors.emerald.withValues(alpha: 0.45)
              : AnticColors.hairline,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
          ),
          const SizedBox(width: 6),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            status,
            style: TextStyle(fontSize: 11, color: dotColor),
          ),
        ],
      ),
    );
  }
}
