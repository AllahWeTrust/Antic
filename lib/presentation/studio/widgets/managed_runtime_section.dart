import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../domain/runtime/managed_runtime.dart';
import '../../../domain/workspace/deployment.dart';

/// Infrastructure-only ANTIC Managed Inference Runtime management panel
/// placed in Host / Workspace Settings (never inside model acquisition).
///
/// Respects deployment boundaries: manages local host runtimes for Local
/// workspaces, and clearly scopes Self-Hosted workspaces to their remote server.
class ManagedRuntimeSection extends ConsumerStatefulWidget {
  const ManagedRuntimeSection({
    super.key,
    this.deployment = DeploymentType.local,
    this.remoteHostLabel = '',
  });

  final DeploymentType deployment;
  final String remoteHostLabel;

  @override
  ConsumerState<ManagedRuntimeSection> createState() =>
      _ManagedRuntimeSectionState();
}

class _ManagedRuntimeSectionState extends ConsumerState<ManagedRuntimeSection> {
  CancelToken? _installCancel;
  bool _showDiagnostics = false;

  String _fmtGb(int bytes) =>
      '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';

  Color _statusColor(ManagedRuntimeStatus s) => switch (s) {
    ManagedRuntimeStatus.runningHealthy => AnticColors.emerald,
    ManagedRuntimeStatus.installedStopped => AnticColors.softEmerald,
    ManagedRuntimeStatus.installing ||
    ManagedRuntimeStatus.starting ||
    ManagedRuntimeStatus.repairing => AnticColors.heritageGold,
    ManagedRuntimeStatus.degraded ||
    ManagedRuntimeStatus.error ||
    ManagedRuntimeStatus.unsupportedHardware => AnticColors.danger,
    _ => AnticColors.textMuted,
  };

  Future<void> _installOrRepair({bool repair = false}) async {
    final mgr = ref.read(managedRuntimeManagerProvider);
    final cancel = CancelToken();
    setState(() => _installCancel = cancel);
    try {
      if (repair) {
        await mgr.repair(cancelToken: cancel);
      } else {
        await mgr.installOrReuse(cancelToken: cancel);
      }
      if (!cancel.isCancelled && mgr.state.status.isInstalled) {
        await mgr.start();
      }
    } catch (_) {
      // Error surfaced via ManagedRuntimeState.lastError.
    } finally {
      if (mounted) setState(() => _installCancel = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    if (widget.deployment != DeploymentType.local) {
      return Container(
        key: const ValueKey('managed-runtime-panel'),
        padding: const EdgeInsets.all(Gap.md),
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
                Icon(Icons.dns_outlined, size: 16, color: AnticColors.emerald),
                const SizedBox(width: 6),
                const Text(
                  'Self-Hosted Server Inference Runtimes',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Inference runtimes for this workspace execute on the workspace host '
              '${widget.remoteHostLabel.isNotEmpty ? "(${widget.remoteHostLabel})" : "server"}, '
              'not on this local client machine.',
              style: TextStyle(fontSize: 11.5, color: AnticColors.textSecondary),
            ),
          ],
        ),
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
          if (assess != null && assess.blockingIssues.isNotEmpty) ...[
            const SizedBox(height: 6),
            InlineMessage.error(assess.blockingIssues.join(' ')),
          ] else if (rt.lastError != null && rt.lastError!.isNotEmpty) ...[
            const SizedBox(height: 6),
            InlineMessage.error(rt.lastError!),
          ],
          if (rt.progress != null) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: rt.progress!.fraction,
              color: AnticColors.emerald,
              backgroundColor: AnticColors.surfaceRaised,
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    rt.progress!.detail.isNotEmpty
                        ? '${rt.progress!.stage} (${rt.progress!.detail})'
                        : rt.progress!.stage,
                    style: TextStyle(
                      fontSize: 11,
                      color: AnticColors.textSecondary,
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
                  label: 'Update',
                  icon: Icons.system_update_alt_rounded,
                  variant: AnticButtonVariant.outline,
                  onPressed: () => _installOrRepair(repair: true),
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
