import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
import '../../../application/server/remote_proxy_resolver.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../domain/runtime/hardware_profile.dart';
import '../../../domain/runtime/managed_runtime.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/server_address.dart';
import '../../../infrastructure/runtime/managed_runtime_worker_script.dart';

/// Infrastructure-only ANTIC Managed Inference Runtime management panel
/// placed in Host / Workspace Settings (never inside model acquisition).
///
/// Respects deployment boundaries: manages local host runtimes for Local
/// workspaces, and clearly scopes Self-Hosted workspaces to their remote server.
class ManagedRuntimeSection extends ConsumerStatefulWidget {
  const ManagedRuntimeSection({
    super.key,
    this.workspaceId,
    this.deployment = DeploymentType.local,
    this.remoteHostLabel = '',
  });

  final String? workspaceId;
  final DeploymentType deployment;
  final String remoteHostLabel;

  @override
  ConsumerState<ManagedRuntimeSection> createState() =>
      _ManagedRuntimeSectionState();
}

class _ManagedRuntimeSectionState extends ConsumerState<ManagedRuntimeSection> {
  CancelToken? _installCancel;
  bool _showDiagnostics = false;
  bool _showVersionPicker = false;
  bool _showHardwareScale = false;
  bool _showRemoteGpu = false;
  bool _connectingRemote = false;
  String? _remoteGpuMessage;
  final _remoteUrlCtrl = TextEditingController();
  final _remoteKeyCtrl = TextEditingController();
  String? _draftDiffusers;
  String? _draftTransformers;
  String? _draftTorch;

  @override
  void dispose() {
    _remoteUrlCtrl.dispose();
    _remoteKeyCtrl.dispose();
    super.dispose();
  }

  String _fmtGb(int bytes) =>
      '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';

  Color _statusColor(ManagedRuntimeStatus s) => switch (s) {
    ManagedRuntimeStatus.runningHealthy => AnticColors.emerald,
    ManagedRuntimeStatus.installedStopped => AnticColors.softEmerald,
    ManagedRuntimeStatus.installing ||
    ManagedRuntimeStatus.starting ||
    ManagedRuntimeStatus.updating ||
    ManagedRuntimeStatus.repairing => AnticColors.heritageGold,
    ManagedRuntimeStatus.degraded ||
    ManagedRuntimeStatus.error ||
    ManagedRuntimeStatus.unsupportedHardware => AnticColors.danger,
    _ => AnticColors.textMuted,
  };

  Future<void> _installOrRepair({bool repair = false, bool update = false}) async {
    final mgr = ref.read(managedRuntimeManagerProvider);
    final cancel = CancelToken();
    setState(() => _installCancel = cancel);
    try {
      if (update) {
        await mgr.update(cancelToken: cancel);
      } else if (repair) {
        await mgr.repair(cancelToken: cancel);
      } else {
        await mgr.installOrReuse(cancelToken: cancel);
      }
      if (!cancel.isCancelled &&
          mgr.state.status.isInstalled &&
          mgr.state.status != ManagedRuntimeStatus.runningHealthy) {
        await mgr.start();
      }
    } catch (_) {
      // Error surfaced via ManagedRuntimeState.lastError.
    } finally {
      if (mounted) setState(() => _installCancel = null);
    }
  }

  Future<void> _applySelectedVersions(ManagedRuntimeState rt) async {
    final mgr = ref.read(managedRuntimeManagerProvider);
    final nextPrefs = rt.versionPreferences.copyWith(
      diffusersVersion: _draftDiffusers ?? rt.versionPreferences.diffusersVersion,
      transformersVersion:
          _draftTransformers ?? rt.versionPreferences.transformersVersion,
      torchVersion: _draftTorch ?? rt.versionPreferences.torchVersion,
    );
    final cancel = CancelToken();
    setState(() => _installCancel = cancel);
    try {
      await mgr.upgradePackages(preferences: nextPrefs, cancelToken: cancel);
    } catch (_) {
      // Error surfaced via ManagedRuntimeState.lastError.
    } finally {
      if (mounted) {
        setState(() {
          _installCancel = null;
          _draftDiffusers = null;
          _draftTransformers = null;
          _draftTorch = null;
        });
      }
    }
  }

  Widget _buildVersionDropdown({
    required String label,
    required String currentInstalled,
    required String selectedValue,
    required List<String> available,
    required bool enabled,
    required ValueChanged<String> onChanged,
  }) {
    final items = <String>['latest', ...available];
    if (!items.contains(selectedValue)) {
      items.add(selectedValue);
    }
    return Row(
      children: [
        SizedBox(
          width: 112,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.textPrimary,
                ),
              ),
              if (currentInstalled.isNotEmpty)
                Text(
                  'Installed: $currentInstalled',
                  style: TextStyle(
                    fontSize: 10,
                    color: AnticColors.textMuted,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: selectedValue,
            isExpanded: true,
            isDense: true,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AnticColors.hairline),
              ),
            ),
            items: [
              for (final ver in items)
                DropdownMenuItem<String>(
                  value: ver,
                  child: Text(
                    ver == 'latest'
                        ? (available.isNotEmpty
                            ? 'Latest (${available.first})'
                            : 'Latest (Recommended)')
                        : ver,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
            onChanged: enabled
                ? (v) {
                    if (v != null) onChanged(v);
                  }
                : null,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    if (widget.deployment != DeploymentType.local) {
      return _RemoteHostRuntimePanel(
        workspaceId: widget.workspaceId,
        remoteHostLabel: widget.remoteHostLabel,
      );
    }
    final asyncState = ref.watch(managedRuntimeStateProvider);
    final rt = asyncState.asData?.value ??
        ref.read(managedRuntimeManagerProvider).state;
    final mgr = ref.read(managedRuntimeManagerProvider);
    final hw = rt.hardwareProfile;
    final assess = rt.assessment;
    final statusCol = _statusColor(rt.status);

    return Container(
      key: const ValueKey('managed-runtime-panel'),
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                    Icons.memory_rounded,
                    size: 16,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'ANTIC Managed Runtime (v${rt.version})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusCol.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AnticRadii.pill),
                  border: Border.all(color: statusCol.withValues(alpha: 0.5)),
                ),
                child: Text(
                  rt.status.label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: statusCol,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            assess != null
                ? '${assess.summary} · Shared across all local workspaces'
                : 'Detecting local GPU, VRAM, and driver compatibility…',
            style: TextStyle(fontSize: 11.5, color: AnticColors.textSecondary),
          ),
          if (assess != null &&
              assess.dependencyPlan != null &&
              !rt.status.isInstalled) ...[
            const SizedBox(height: 4),
            Text(
              'Downloads ~${_fmtGb(assess.dependencyPlan!.estimatedDownloadBytes)} '
              'into an isolated ANTIC runtime (no external Python or ComfyUI required).',
              style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
            ),
          ],
          if (rt.status.isInstalled && rt.installedPackages.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                for (final key in const [
                  'diffusers',
                  'transformers',
                  'torch',
                  'accelerate',
                ])
                  if ((rt.installedPackages[key] ?? '').isNotEmpty)
                    Text(
                      '$key ${rt.installedPackages[key]}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontFamily: 'monospace',
                        color: AnticColors.textMuted,
                      ),
                    ),
              ],
            ),
          ],
          if (rt.availableUpdates.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AnticColors.emerald.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AnticColors.emerald.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.new_releases_outlined,
                    size: 15,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Updates available: '
                      '${rt.availableUpdates.entries.map((e) => "${e.key} → ${e.value}").join(", ")}',
                      style: TextStyle(
                        fontSize: 11,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                  ),
                  AnticButton(
                    label: 'Update Now',
                    onPressed: rt.status.isBusy
                        ? null
                        : () => _installOrRepair(update: true),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Auto-update runtime packages',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Automatically upgrades Diffusers & Transformers when newer model architectures require them.',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const ValueKey('managed-rt-auto-update-switch'),
                value: rt.versionPreferences.autoUpdate,
                onChanged: (v) => mgr.setVersionPreferences(
                  rt.versionPreferences.copyWith(autoUpdate: v),
                ),
              ),
            ],
          ),
          if (assess != null && assess.blockingIssues.isNotEmpty) ...[
            const SizedBox(height: 6),
            InlineMessage.error(assess.blockingIssues.join(' ')),
          ] else if (rt.lastError != null && rt.lastError!.isNotEmpty) ...[
            const SizedBox(height: 6),
            InlineMessage.error(rt.lastError!),
          ],
          if (rt.progress != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    rt.progress!.stage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AnticColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${(rt.progress!.fraction * 100).round()}%',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'monospace',
                    color: AnticColors.emerald,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(AnticRadii.pill),
              child: LinearProgressIndicator(
                minHeight: 5,
                value: rt.progress!.fraction,
                color: AnticColors.emerald,
                backgroundColor: AnticColors.surfaceRaised,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    rt.progress!.detail.isNotEmpty
                        ? rt.progress!.detail
                        : 'Working…',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontFamily: 'monospace',
                      color: AnticColors.textMuted,
                    ),
                  ),
                ),
                if (_installCancel != null)
                  AnticButton(
                    label: 'Cancel',
                    variant: AnticButtonVariant.ghost,
                    onPressed: () => _installCancel?.cancel('Cancelled by user'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (!rt.status.isInstalled && !rt.status.isBusy)
                AnticButton(
                  key: const ValueKey('managed-rt-install-btn'),
                  label: 'Install Runtime',
                  icon: Icons.download_rounded,
                  onPressed: assess?.canRunImageGeneration == true
                      ? () => _installOrRepair(repair: false)
                      : null,
                ),
              if (rt.status == ManagedRuntimeStatus.installedStopped)
                AnticButton(
                  label: 'Start Runtime',
                  icon: Icons.play_arrow_rounded,
                  onPressed: () => mgr.start(),
                ),
              if (rt.status == ManagedRuntimeStatus.runningHealthy)
                AnticButton(
                  label: 'Stop Runtime',
                  icon: Icons.stop_rounded,
                  variant: AnticButtonVariant.outline,
                  onPressed: () => mgr.stop(),
                ),
              if (rt.status.isInstalled && !rt.status.isBusy)
                AnticButton(
                  key: const ValueKey('managed-rt-update-btn'),
                  label: 'Update',
                  icon: Icons.system_update_alt_rounded,
                  variant: AnticButtonVariant.outline,
                  onPressed: () => _installOrRepair(update: true),
                ),
              if (!rt.status.isBusy)
                AnticButton(
                  key: const ValueKey('managed-rt-check-updates-btn'),
                  label: rt.checkingUpdates ? 'Checking…' : 'Check Updates',
                  icon: Icons.refresh_rounded,
                  variant: AnticButtonVariant.ghost,
                  onPressed: rt.checkingUpdates
                      ? null
                      : () => mgr.checkForUpdates(applyIfAutoUpdate: false),
                ),
              AnticButton(
                key: const ValueKey('managed-rt-versions-btn'),
                label: _showVersionPicker ? 'Hide Versions' : 'Versions',
                icon: Icons.tune_rounded,
                variant: AnticButtonVariant.ghost,
                onPressed: () {
                  final opening = !_showVersionPicker;
                  setState(() => _showVersionPicker = opening);
                  if (opening && rt.availableVersions.isEmpty) {
                    mgr.checkForUpdates(applyIfAutoUpdate: false);
                  }
                },
              ),
              AnticButton(
                key: const ValueKey('managed-rt-hw-scale-btn'),
                label: _showHardwareScale
                    ? 'Hide Hardware Scale'
                    : (rt.hardwareScale.hasOverrides
                        ? 'Hardware Scale (Custom)'
                        : 'Hardware Scale'),
                icon: Icons.speed_rounded,
                variant: AnticButtonVariant.ghost,
                onPressed: () =>
                    setState(() => _showHardwareScale = !_showHardwareScale),
              ),
              AnticButton(
                key: const ValueKey('managed-rt-remote-gpu-btn'),
                label: _showRemoteGpu
                    ? 'Hide Remote GPU'
                    : (rt.isUsingRemoteWorker
                        ? 'Remote GPU (Connected)'
                        : 'Remote GPU'),
                icon: Icons.cloud_outlined,
                variant: AnticButtonVariant.ghost,
                onPressed: () {
                  final opening = !_showRemoteGpu;
                  if (opening && _remoteUrlCtrl.text.isEmpty && rt.remoteWorkerUrl.isNotEmpty) {
                    _remoteUrlCtrl.text = rt.remoteWorkerUrl;
                    _remoteKeyCtrl.text = rt.remoteWorkerApiKey;
                  }
                  setState(() => _showRemoteGpu = opening);
                },
              ),
              if (rt.status == ManagedRuntimeStatus.degraded ||
                  rt.status == ManagedRuntimeStatus.error ||
                  (rt.status.isInstalled && !rt.status.isBusy))
                AnticButton(
                  label: 'Repair',
                  icon: Icons.build_rounded,
                  variant: AnticButtonVariant.outline,
                  onPressed: () => _installOrRepair(repair: true),
                ),
              if (rt.status.isInstalled && !rt.status.isBusy)
                AnticButton(
                  label: 'Uninstall',
                  icon: Icons.delete_outline_rounded,
                  variant: AnticButtonVariant.ghost,
                  onPressed: () async {
                    final ok = await confirmAnticDelete(
                      context,
                      title: 'Uninstall Managed Runtime?',
                      message:
                          'Removes only ANTIC\'s isolated Python/Diffusers runtime. '
                          'Your downloaded model weights and Ollama models will NOT be deleted.',
                      confirmLabel: 'Uninstall',
                    );
                    if (ok) await mgr.uninstall();
                  },
                ),
              AnticButton(
                label: _showDiagnostics ? 'Hide Diagnostics' : 'Diagnostics',
                icon: Icons.terminal_rounded,
                variant: AnticButtonVariant.ghost,
                onPressed: () =>
                    setState(() => _showDiagnostics = !_showDiagnostics),
              ),
            ],
          ),

          // Expandable Runtime Package Version Picker
          if (_showVersionPicker) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Package Versions',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                ),
                if (rt.checkingUpdates)
                  Text(
                    'Fetching releases from PyPI…',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AnticColors.textMuted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _buildVersionDropdown(
              label: 'Diffusers',
              currentInstalled: rt.installedPackages['diffusers'] ?? '',
              selectedValue:
                  _draftDiffusers ?? rt.versionPreferences.diffusersVersion,
              available: rt.availableVersions['diffusers'] ?? const [],
              enabled: !rt.status.isBusy,
              onChanged: (v) => setState(() => _draftDiffusers = v),
            ),
            const SizedBox(height: 6),
            _buildVersionDropdown(
              label: 'Transformers',
              currentInstalled: rt.installedPackages['transformers'] ?? '',
              selectedValue: _draftTransformers ??
                  rt.versionPreferences.transformersVersion,
              available: rt.availableVersions['transformers'] ?? const [],
              enabled: !rt.status.isBusy,
              onChanged: (v) => setState(() => _draftTransformers = v),
            ),
            const SizedBox(height: 6),
            _buildVersionDropdown(
              label: 'PyTorch',
              currentInstalled: rt.installedPackages['torch'] ?? '',
              selectedValue:
                  _draftTorch ?? rt.versionPreferences.torchVersion,
              available: rt.availableVersions['torch'] ?? const [],
              enabled: !rt.status.isBusy,
              onChanged: (v) => setState(() => _draftTorch = v),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AnticButton(
                  label: 'Reset to Latest',
                  variant: AnticButtonVariant.ghost,
                  onPressed: rt.status.isBusy
                      ? null
                      : () {
                          setState(() {
                            _draftDiffusers = 'latest';
                            _draftTransformers = 'latest';
                            _draftTorch = 'latest';
                          });
                        },
                ),
                const SizedBox(width: 8),
                AnticButton(
                  key: const ValueKey('managed-rt-apply-versions-btn'),
                  label: rt.status.isInstalled
                      ? 'Apply & Upgrade'
                      : 'Save Versions',
                  icon: Icons.check_rounded,
                  onPressed: rt.status.isBusy
                      ? null
                      : () async {
                          if (rt.status.isInstalled) {
                            await _applySelectedVersions(rt);
                          } else {
                            await mgr.setVersionPreferences(
                              rt.versionPreferences.copyWith(
                                diffusersVersion: _draftDiffusers ??
                                    rt.versionPreferences.diffusersVersion,
                                transformersVersion: _draftTransformers ??
                                    rt.versionPreferences.transformersVersion,
                                torchVersion: _draftTorch ??
                                    rt.versionPreferences.torchVersion,
                              ),
                            );
                          }
                        },
                ),
              ],
            ),
          ],

          // Expandable Hardware Scale Configuration
          if (_showHardwareScale) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Host Hardware Scale',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                ),
                if (rt.hardwareScale.hasOverrides)
                  AnticButton(
                    label: 'Reset to Auto',
                    variant: AnticButtonVariant.ghost,
                    onPressed: () => mgr.setHardwareScale(
                      const HardwareScaleConfig(),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Adjust if you added virtual RAM/pagefile, upgraded memory, or attached an eGPU. '
              'Used to gate model downloads before they exceed your machine\'s memory.',
              style: TextStyle(
                fontSize: 10.5,
                color: AnticColors.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            Builder(
              builder: (context) {
                final scale = rt.hardwareScale;
                final detRam = hw?.totalRamGb ?? 0;
                final detVram = hw?.primaryGpu?.vramGb ?? 0;
                final effRam = detRam + scale.extraMemoryGb;
                final usableRam = effRam * (scale.ramBudgetPercent / 100.0);
                final effVram =
                    scale.vramOverrideGb > 0 ? scale.vramOverrideGb : detVram;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Effective budget: ${usableRam.toStringAsFixed(1)} GB usable RAM '
                      '(${effRam.toStringAsFixed(1)} GB total @ ${scale.ramBudgetPercent}%)'
                      '${effVram > 0 ? " · ${effVram.toStringAsFixed(1)} GB VRAM" : ""}',
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color: AnticColors.emerald,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          width: 145,
                          child: Text(
                            'Extra RAM / Pagefile: +${scale.extraMemoryGb.toStringAsFixed(0)} GB',
                            style: TextStyle(
                              fontSize: 11,
                              color: AnticColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: scale.extraMemoryGb.clamp(0, 128),
                            min: 0,
                            max: 128,
                            divisions: 32,
                            label: '+${scale.extraMemoryGb.toStringAsFixed(0)} GB',
                            onChanged: (v) => mgr.setHardwareScale(
                              scale.copyWith(extraMemoryGb: v),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        SizedBox(
                          width: 145,
                          child: Text(
                            scale.vramOverrideGb > 0
                                ? 'VRAM Override: ${scale.vramOverrideGb.toStringAsFixed(0)} GB'
                                : 'VRAM Override: Auto',
                            style: TextStyle(
                              fontSize: 11,
                              color: AnticColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: scale.vramOverrideGb.clamp(0, 96),
                            min: 0,
                            max: 96,
                            divisions: 24,
                            label: scale.vramOverrideGb > 0
                                ? '${scale.vramOverrideGb.toStringAsFixed(0)} GB'
                                : 'Auto',
                            onChanged: (v) => mgr.setHardwareScale(
                              scale.copyWith(vramOverrideGb: v),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        SizedBox(
                          width: 145,
                          child: Text(
                            'RAM Budget Limit: ${scale.ramBudgetPercent}%',
                            style: TextStyle(
                              fontSize: 11,
                              color: AnticColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: scale.ramBudgetPercent
                                .clamp(50, 100)
                                .toDouble(),
                            min: 50,
                            max: 100,
                            divisions: 10,
                            label: '${scale.ramBudgetPercent.clamp(50, 100)}%',
                            onChanged: (v) => mgr.setHardwareScale(
                              scale.copyWith(ramBudgetPercent: v.round()),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],

          // Expandable Remote GPU Worker Connection
          if (_showRemoteGpu) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Connect Rented Cloud GPU Worker',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                ),
                if (rt.isUsingRemoteWorker)
                  AnticButton(
                    label: 'Disconnect (Use Local)',
                    variant: AnticButtonVariant.ghost,
                    onPressed: () async {
                      await mgr.disconnectRemoteGpuWorker();
                      if (mounted) {
                        setState(() => _remoteGpuMessage = 'Switched back to local runtime.');
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Keep your Local Workspace on this machine while running Diffusers inference '
              'on a rented GPU (RunPod, Vast.ai, Lambda, or SSH tunnel).',
              style: TextStyle(fontSize: 10.5, color: AnticColors.textMuted),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: const ValueKey('remote-gpu-url-field'),
                    controller: _remoteUrlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Remote Worker URL',
                      hintText: 'https://your-gpu-18420.proxy.runpod.net',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const ValueKey('remote-gpu-key-field'),
                    controller: _remoteKeyCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'API Key (optional)',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            if (_remoteGpuMessage != null) ...[
              const SizedBox(height: 6),
              InlineMessage.info(_remoteGpuMessage!),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                AnticButton(
                  key: const ValueKey('remote-gpu-connect-btn'),
                  label: 'Test & Connect GPU',
                  icon: Icons.link_rounded,
                  busy: _connectingRemote,
                  onPressed: () async {
                    setState(() {
                      _connectingRemote = true;
                      _remoteGpuMessage = null;
                    });
                    try {
                      final h = await mgr.connectRemoteGpuWorker(
                        url: _remoteUrlCtrl.text,
                        apiKey: _remoteKeyCtrl.text,
                      );
                      if (mounted) {
                        setState(
                          () => _remoteGpuMessage =
                              'Connected (${h.device}, torch ${h.torchVersion}, diffusers ${h.diffusersVersion}).',
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        setState(
                          () => _remoteGpuMessage =
                              e.toString().replaceFirst('Exception: ', ''),
                        );
                      }
                    } finally {
                      if (mounted) setState(() => _connectingRemote = false);
                    }
                  },
                ),
                AnticButton(
                  label: 'Copy Worker Script',
                  icon: Icons.copy_rounded,
                  variant: AnticButtonVariant.outline,
                  onPressed: () async {
                    await Clipboard.setData(
                      const ClipboardData(text: kAnticDiffusersWorkerScript),
                    );
                    if (mounted) {
                      setState(
                        () => _remoteGpuMessage =
                            'Copied antic_diffusers_worker.py! On your rented GPU run: '
                            'pip install torch diffusers transformers accelerate pillow && '
                            'python antic_diffusers_worker.py --host 0.0.0.0 --port 18420 --api-key YOUR_KEY',
                      );
                    }
                  },
                ),
              ],
            ),
          ],

          // Expandable Developer Diagnostics
          if (_showDiagnostics) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Text(
              'Developer Diagnostics',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AnticColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Runtime: ${rt.runtimeId} v${rt.version}\n'
              'Backend: ${rt.backend.label}\n'
              'Install Path: ${rt.installPath.isEmpty ? "(not installed)" : rt.installPath}\n'
              'Wheel Cache: ${rt.wheelCachePath.isEmpty ? "(default)" : rt.wheelCachePath}\n'
              'Endpoint: ${rt.endpointUrl}\n'
              'Host: ${hw != null ? "${hw.osName} (${hw.cpuArch}, ${hw.cpuCores} cores, ${hw.totalRamGb.toStringAsFixed(0)} GB RAM, ${hw.availableDiskGb.toStringAsFixed(1)} GB free)" : "probing…"}',
              style: TextStyle(
                fontSize: 10.5,
                fontFamily: 'monospace',
                color: AnticColors.textMuted,
              ),
            ),
            if (rt.logs.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                constraints: const BoxConstraints(maxHeight: 120),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AnticColors.obsidian,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    rt.logs.reversed.take(30).toList().reversed.join('\n'),
                    style: TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      color: AnticColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Interactive Host Inference Runtime controller for Web & remote workspaces.
/// Queries `/api/v1/runtime/status` and executes install/start/stop/update/
/// repair/remote-GPU actions directly on the connected workspace host via
/// `/api/v1/runtime/action`.
class _RemoteHostRuntimePanel extends ConsumerStatefulWidget {
  const _RemoteHostRuntimePanel({
    required this.workspaceId,
    required this.remoteHostLabel,
  });

  final String? workspaceId;
  final String remoteHostLabel;

  @override
  ConsumerState<_RemoteHostRuntimePanel> createState() =>
      _RemoteHostRuntimePanelState();
}

class _RemoteHostRuntimePanelState
    extends ConsumerState<_RemoteHostRuntimePanel> {
  bool _loading = true;
  bool _busy = false;
  bool _showRemoteGpu = false;
  bool _showLogs = false;
  String? _error;
  Map<String, dynamic>? _data;
  final _remoteUrlCtrl = TextEditingController();
  final _remoteKeyCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(_refresh);
  }

  @override
  void dispose() {
    _remoteUrlCtrl.dispose();
    _remoteKeyCtrl.dispose();
    super.dispose();
  }

  Future<({String origin, String token})?> _resolveHost() async {
    final loc = widget.remoteHostLabel.trim();
    if (loc.isEmpty) return null;
    String origin;
    try {
      origin = parseServerAddress(loc).origin;
    } catch (_) {
      return null;
    }
    final ws = widget.workspaceId != null
        ? await ref
            .read(workspaceRepositoryProvider)
            .findById(widget.workspaceId!)
        : null;
    final token = await RemoteProxyResolver.resolveAuthToken(
      prefsStore: ref.read(appPrefsStoreProvider),
      workspace: ws,
      serverOrigin: origin,
    );
    return (origin: origin, token: token);
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _loading = _data == null;
      _error = null;
    });
    final host = await _resolveHost();
    if (host == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Invalid host address (${widget.remoteHostLabel}).';
        });
      }
      return;
    }
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 15),
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      final res = await dio.get<dynamic>(
        '${host.origin}/api/v1/runtime/status?_ts=${DateTime.now().millisecondsSinceEpoch}',
        options: Options(
          headers: {
            'Accept': 'application/json',
            if (host.token.isNotEmpty) 'Authorization': 'Bearer ${host.token}',
          },
        ),
      );
      if (!mounted) return;
      if (res.statusCode == 200 && res.data is Map) {
        setState(() {
          _data = Map<String, dynamic>.from(res.data as Map);
          _loading = false;
          _error = null;
        });
      } else {
        setState(() {
          _loading = false;
          _error = (res.data is Map ? (res.data as Map)['error']?.toString() : null) ??
              'Host returned HTTP ${res.statusCode}';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not query host runtime: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  Future<void> _runAction(
    String action, {
    Map<String, dynamic> extra = const {},
  }) async {
    final host = await _resolveHost();
    if (host == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(minutes: 10),
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      final res = await dio.post<dynamic>(
        '${host.origin}/api/v1/runtime/action',
        data: {'action': action, ...extra},
        options: Options(
          headers: {
            'Accept': 'application/json',
            if (host.token.isNotEmpty) 'Authorization': 'Bearer ${host.token}',
          },
        ),
      );
      if (!mounted) return;
      if (res.statusCode == 200 && res.data is Map) {
        setState(() {
          _data = Map<String, dynamic>.from(res.data as Map);
          _busy = false;
          _error = null;
        });
      } else {
        setState(() {
          _busy = false;
          _error = (res.data is Map ? (res.data as Map)['error']?.toString() : null) ??
              'Action "$action" failed (HTTP ${res.statusCode}).';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final statusWire = _data?['status']?.toString() ?? 'not_installed';
    final status = ManagedRuntimeStatus.fromWire(statusWire);
    final statusLabel = _data?['statusLabel']?.toString() ?? status.label;
    final canManage = _data?['canManage'] == true;
    final activeEndpoint = _data?['activeEndpointUrl']?.toString() ?? '';
    final remoteWorkerUrl = _data?['remoteWorkerUrl']?.toString() ?? '';
    final hostLastError = _data?['lastError']?.toString();
    final hw = _data?['hardware'] is Map
        ? Map<String, dynamic>.from(_data!['hardware'] as Map)
        : null;
    final pkgs = _data?['installedPackages'] is Map
        ? Map<String, dynamic>.from(_data!['installedPackages'] as Map)
        : const <String, dynamic>{};
    final logs = _data?['logs'] is List
        ? (_data!['logs'] as List).map((e) => e.toString()).toList()
        : const <String>[];

    final statusCol = switch (status) {
      ManagedRuntimeStatus.runningHealthy => AnticColors.emerald,
      ManagedRuntimeStatus.installedStopped => AnticColors.softEmerald,
      ManagedRuntimeStatus.installing ||
      ManagedRuntimeStatus.starting ||
      ManagedRuntimeStatus.updating ||
      ManagedRuntimeStatus.repairing => AnticColors.heritageGold,
      ManagedRuntimeStatus.degraded ||
      ManagedRuntimeStatus.error ||
      ManagedRuntimeStatus.unsupportedHardware => AnticColors.danger,
      _ => AnticColors.textMuted,
    };

    final gpus = hw?['gpus'] is List
        ? (hw!['gpus'] as List).whereType<Map>().toList()
        : const <Map>[];
    final hwSummary = hw == null
        ? null
        : [
            if ((hw['osName']?.toString() ?? '').isNotEmpty)
              hw['osName'].toString().toUpperCase(),
            if ((hw['cpuCores'] as num? ?? 0) > 0) '${hw['cpuCores']} CPU cores',
            if ((hw['totalRamMb'] as num? ?? 0) > 0)
              '${((hw['totalRamMb'] as num) / 1024).toStringAsFixed(0)} GB RAM',
            if (gpus.isNotEmpty)
              gpus
                  .map(
                    (g) =>
                        '${g['name'] ?? 'GPU'}${(g['vramMb'] as num? ?? 0) > 0 ? ' (${((g['vramMb'] as num) / 1024).toStringAsFixed(0)} GB)' : ''}',
                  )
                  .join(', '),
          ].join(' · ');

    return Container(
      key: const ValueKey('managed-runtime-panel'),
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.dns_outlined, size: 16, color: AnticColors.emerald),
                  const SizedBox(width: 6),
                  const Text(
                    'Host Inference Runtimes',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusCol.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AnticRadii.pill),
                      border: Border.all(
                        color: statusCol.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      _loading ? 'Checking…' : statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: statusCol,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Refresh host runtime status',
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    onPressed: _busy ? null : _refresh,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Runs on workspace host (${widget.remoteHostLabel}) — configurable directly from Web.',
            style: TextStyle(fontSize: 11.5, color: AnticColors.textSecondary),
          ),
          if (hwSummary != null && hwSummary.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Host Hardware: $hwSummary',
              style: TextStyle(
                fontSize: 11.5,
                color: AnticColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (activeEndpoint.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Active Runtime Endpoint: $activeEndpoint',
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: AnticColors.textMuted,
              ),
            ),
          ],
          if (pkgs.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Packages: ${pkgs.entries.map((e) => '${e.key} ${e.value}').join(' · ')}',
              style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
            ),
          ],
          if (_error != null || (hostLastError != null && hostLastError.isNotEmpty)) ...[
            const SizedBox(height: Gap.sm),
            InlineMessage.error(_error ?? hostLastError!),
          ],
          if (canManage) ...[
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!status.isInstalled)
                  AnticButton(
                    key: const ValueKey('remote-runtime-install'),
                    label: 'Install Runtime on Host',
                    icon: Icons.download_rounded,
                    busy: _busy,
                    onPressed: _busy ? null : () => _runAction('install'),
                  )
                else if (status != ManagedRuntimeStatus.runningHealthy)
                  AnticButton(
                    key: const ValueKey('remote-runtime-start'),
                    label: 'Start Runtime',
                    icon: Icons.play_arrow_rounded,
                    busy: _busy,
                    onPressed: _busy ? null : () => _runAction('start'),
                  )
                else
                  AnticButton(
                    key: const ValueKey('remote-runtime-stop'),
                    label: 'Stop Runtime',
                    icon: Icons.stop_rounded,
                    variant: AnticButtonVariant.outline,
                    busy: _busy,
                    onPressed: _busy ? null : () => _runAction('stop'),
                  ),
                if (status.isInstalled) ...[
                  AnticButton(
                    label: 'Update',
                    icon: Icons.system_update_alt_rounded,
                    variant: AnticButtonVariant.outline,
                    onPressed: _busy ? null : () => _runAction('update'),
                  ),
                  AnticButton(
                    label: 'Repair',
                    icon: Icons.build_outlined,
                    variant: AnticButtonVariant.outline,
                    onPressed: _busy ? null : () => _runAction('repair'),
                  ),
                ],
                AnticButton(
                  label: _showRemoteGpu ? 'Hide Remote GPU' : 'Remote GPU Worker',
                  icon: Icons.cloud_outlined,
                  variant: AnticButtonVariant.ghost,
                  onPressed: () =>
                      setState(() => _showRemoteGpu = !_showRemoteGpu),
                ),
                if (logs.isNotEmpty)
                  AnticButton(
                    label: _showLogs ? 'Hide Logs' : 'Host Logs',
                    icon: Icons.terminal_rounded,
                    variant: AnticButtonVariant.ghost,
                    onPressed: () => setState(() => _showLogs = !_showLogs),
                  ),
              ],
            ),
            if (_showRemoteGpu) ...[
              const SizedBox(height: Gap.sm),
              Container(
                padding: const EdgeInsets.all(Gap.sm),
                decoration: BoxDecoration(
                  color: AnticColors.obsidian.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (remoteWorkerUrl.isNotEmpty) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Connected Remote GPU: $remoteWorkerUrl',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.emerald,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _runAction('disconnect_remote'),
                            child: const Text('Disconnect'),
                          ),
                        ],
                      ),
                    ] else ...[
                      TextField(
                        controller: _remoteUrlCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Remote GPU Worker URL',
                          hintText: 'https://gpu-worker.yourdomain.com',
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _remoteKeyCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Worker API Key (optional)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: AnticButton(
                          label: 'Connect Remote GPU',
                          icon: Icons.link_rounded,
                          busy: _busy,
                          onPressed: _busy
                              ? null
                              : () => _runAction(
                                    'connect_remote',
                                    extra: {
                                      'url': _remoteUrlCtrl.text.trim(),
                                      'apiKey': _remoteKeyCtrl.text.trim(),
                                    },
                                  ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (_showLogs && logs.isNotEmpty) ...[
              const SizedBox(height: Gap.sm),
              Container(
                constraints: const BoxConstraints(maxHeight: 140),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AnticColors.obsidian,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    logs.join('\n'),
                    style: TextStyle(
                      fontSize: 10.5,
                      fontFamily: 'monospace',
                      color: AnticColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
