import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
import '../../../application/server/remote_proxy_resolver.dart';
import '../../../application/server/workspace_sync_bus.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/antic_secret_field.dart';
import '../../../core/widgets/antic_toast.dart';
import '../../../domain/runtime/hardware_profile.dart';
import '../../../domain/runtime/managed_runtime.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/server_address.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../infrastructure/runtime/managed_runtime_worker_script.dart';
import 'host_runtime_suite_section.dart';

/// Unified, 100% DRY ANTIC Managed Inference Runtime management panel
/// placed in Host / Workspace Settings (never inside model acquisition).
///
/// Renders the exact same controls, version picker, hardware scale sliders,
/// remote GPU connector, and developer diagnostics on BOTH Local Desktop and
/// Web/Remote workspaces:
/// - Local Desktop: reads/mutates [managedRuntimeManagerProvider] directly.
/// - Web / Remote: reads `/api/v1/runtime/status`, executes every control via
///   `/api/v1/runtime/action`, and updates live over `runtime_changed`
///   WebSocket events without refreshing.
class ManagedRuntimeSection extends ConsumerStatefulWidget {
  const ManagedRuntimeSection({
    super.key,
    this.workspaceId,
    this.deployment = DeploymentType.local,
    this.remoteHostLabel = '',
    this.showLocalEngines = true,
  });

  final String? workspaceId;
  final bool showLocalEngines;
  final DeploymentType deployment;
  final String remoteHostLabel;

  @override
  ConsumerState<ManagedRuntimeSection> createState() =>
      _ManagedRuntimeSectionState();
}

enum _RuntimeDetailTab { versions, hardwareScale, remoteGpu, diagnostics }

class _ManagedRuntimeSectionState extends ConsumerState<ManagedRuntimeSection> {
  CancelToken? _installCancel;
  _RuntimeDetailTab? _activeTab;
  bool _connectingRemote = false;
  String? _remoteGpuMessage;
  final _remoteUrlCtrl = TextEditingController();
  final _remoteKeyCtrl = TextEditingController();
  String? _draftDiffusers;
  String? _draftTransformers;
  String? _draftTorch;

  // Remote host live state (used when _isRemote is true)
  ManagedRuntimeState? _remoteState;
  bool _remoteLoading = false;
  bool _remoteActionBusy = false;
  bool _remoteCanManage = true;
  String? _remoteFetchError;
  StreamSubscription<void>? _remoteRuntimeSub;
  Timer? _hardwareScaleDebounce;

  bool get _isRemote => kIsWeb || widget.deployment != DeploymentType.local;
  bool get _canMutate => !_isRemote || (_remoteState != null && _remoteCanManage);

  String get _effectiveHostLabel {
    final trimmed = widget.remoteHostLabel.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return kIsWeb ? Uri.base.origin : '';
  }

  @override
  void initState() {
    super.initState();
    if (_isRemote) {
      _remoteLoading = true;
      _subscribeRemote();
      Future.microtask(_refreshRemote);
    }
  }

  @override
  void didUpdateWidget(covariant ManagedRuntimeSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceId != widget.workspaceId ||
        oldWidget.deployment != widget.deployment ||
        oldWidget.remoteHostLabel != widget.remoteHostLabel) {
      _remoteRuntimeSub?.cancel();
      _remoteRuntimeSub = null;
      _hardwareScaleDebounce?.cancel();
      _remoteState = null;
      _remoteFetchError = null;
      if (_isRemote) {
        _remoteLoading = true;
        _subscribeRemote();
        Future.microtask(_refreshRemote);
      }
    }
  }

  void _subscribeRemote() {
    _remoteRuntimeSub?.cancel();
    _remoteRuntimeSub = WorkspaceSyncBus.instance.remoteRuntimeChangedStream
        .listen((_) {
          if (mounted && _isRemote) {
            _refreshRemote(silent: true);
          }
        });
  }

  @override
  void dispose() {
    _remoteRuntimeSub?.cancel();
    _hardwareScaleDebounce?.cancel();
    _remoteUrlCtrl.dispose();
    _remoteKeyCtrl.dispose();
    super.dispose();
  }

  Future<({String origin, String token})?> _resolveHost() async {
    final loc = _effectiveHostLabel;
    if (loc.isEmpty) return null;
    String origin;
    try {
      origin = parseServerAddress(loc).origin;
    } catch (_) {
      return null;
    }
    Workspace? ws;
    if (widget.workspaceId != null) {
      try {
        ws = await ref
            .read(workspaceRepositoryProvider)
            .findById(widget.workspaceId!);
      } catch (_) {
        ws = null;
      }
    }
    if (!mounted) return null;
    final token = await RemoteProxyResolver.resolveAuthToken(
      prefsStore: ref.read(appPrefsStoreProvider),
      workspace: ws,
      serverOrigin: origin,
    );
    return (origin: origin, token: token);
  }

  Future<void> _refreshRemote({bool silent = false}) async {
    if (!mounted || !_isRemote) return;
    if (!silent) {
      setState(() {
        _remoteLoading = _remoteState == null;
        _remoteFetchError = null;
      });
    }
    final host = await _resolveHost();
    if (host == null) {
      if (mounted) {
        setState(() {
          _remoteLoading = false;
          _remoteFetchError =
              'Invalid host address (${_effectiveHostLabel.isEmpty ? "empty" : _effectiveHostLabel}).';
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
        final map = Map<String, dynamic>.from(res.data as Map);
        setState(() {
          _remoteState = ManagedRuntimeState.fromLiveWireJson(map);
          _remoteCanManage = map['canManage'] != false;
          _remoteLoading = false;
          _remoteFetchError = null;
        });
      } else {
        setState(() {
          _remoteLoading = false;
          _remoteFetchError =
              (res.data is Map ? (res.data as Map)['error']?.toString() : null) ??
              'Host returned HTTP ${res.statusCode}';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _remoteLoading = false;
        _remoteFetchError =
            'Could not query host runtime: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  Future<ManagedRuntimeState?> _runRemoteAction(
    String action, {
    Map<String, dynamic> extra = const {},
    bool showBusy = true,
    bool rethrowOnError = false,
  }) async {
    final host = await _resolveHost();
    if (host == null || !mounted) return null;
    if (showBusy) {
      setState(() {
        _remoteActionBusy = true;
        _remoteFetchError = null;
      });
    }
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
      if (!mounted) return null;
      if (res.statusCode == 200 && res.data is Map) {
        final map = Map<String, dynamic>.from(res.data as Map);
        final next = ManagedRuntimeState.fromLiveWireJson(map);
        setState(() {
          _remoteState = next;
          _remoteCanManage = map['canManage'] != false;
          _remoteActionBusy = false;
          _remoteFetchError = null;
        });
        return next;
      }
      final err =
          (res.data is Map ? (res.data as Map)['error']?.toString() : null) ??
          'Action "$action" failed (HTTP ${res.statusCode}).';
      if (rethrowOnError) {
        if (mounted) setState(() => _remoteActionBusy = false);
        throw Exception(err);
      }
      setState(() {
        _remoteActionBusy = false;
        _remoteFetchError = err;
      });
      return null;
    } catch (e) {
      if (rethrowOnError) {
        if (mounted) setState(() => _remoteActionBusy = false);
        rethrow;
      }
      if (mounted) {
        setState(() {
          _remoteActionBusy = false;
          _remoteFetchError = e.toString().replaceFirst('Exception: ', '');
        });
      }
      return null;
    }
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
    if (_isRemote) {
      await _runRemoteAction(
        update ? 'update' : (repair ? 'repair' : 'install'),
      );
      return;
    }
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

  Future<void> _startRuntime() async {
    if (_isRemote) {
      await _runRemoteAction('start');
      return;
    }
    await ref.read(managedRuntimeManagerProvider).start();
  }

  Future<void> _stopRuntime() async {
    if (_isRemote) {
      await _runRemoteAction('stop');
      return;
    }
    await ref.read(managedRuntimeManagerProvider).stop();
  }

  Future<void> _checkUpdates() async {
    if (_isRemote) {
      await _runRemoteAction('check_updates');
      return;
    }
    await ref
        .read(managedRuntimeManagerProvider)
        .checkForUpdates(applyIfAutoUpdate: false);
  }

  Future<void> _setVersionPrefs(RuntimeVersionPreferences prefs) async {
    if (_isRemote) {
      setState(() {
        _remoteState = (_remoteState ?? const ManagedRuntimeState()).copyWith(
          versionPreferences: prefs,
        );
      });
      await _runRemoteAction(
        'set_version_prefs',
        extra: {'preferences': prefs.toJson()},
        showBusy: false,
      );
      return;
    }
    await ref.read(managedRuntimeManagerProvider).setVersionPreferences(prefs);
  }

  void _setHardwareScale(HardwareScaleConfig scale) {
    if (_isRemote) {
      setState(() {
        _remoteState = (_remoteState ?? const ManagedRuntimeState()).copyWith(
          hardwareScale: scale,
        );
      });
      _hardwareScaleDebounce?.cancel();
      _hardwareScaleDebounce = Timer(const Duration(milliseconds: 220), () {
        if (!mounted) return;
        _runRemoteAction(
          'set_hardware_scale',
          extra: {'hardwareScale': scale.toJson()},
          showBusy: false,
        );
      });
      return;
    }
    ref.read(managedRuntimeManagerProvider).setHardwareScale(scale);
  }

  Future<void> _uninstallRuntime() async {
    final ok = await confirmAnticDelete(
      context,
      title: 'Uninstall Managed Runtime?',
      message:
          'Removes only ANTIC\'s isolated Python/Diffusers runtime. '
          'Your downloaded model weights and Ollama models will NOT be deleted.',
      confirmLabel: 'Uninstall',
    );
    if (!ok) return;
    if (_isRemote) {
      await _runRemoteAction('uninstall');
      return;
    }
    await ref.read(managedRuntimeManagerProvider).uninstall();
  }

  Future<void> _disconnectRemoteGpu() async {
    if (_isRemote) {
      final next = await _runRemoteAction('disconnect_remote');
      if (mounted && next != null) {
        setState(() => _remoteGpuMessage = 'Switched back to host runtime.');
      }
      return;
    }
    await ref.read(managedRuntimeManagerProvider).disconnectRemoteGpuWorker();
    if (mounted) {
      setState(() => _remoteGpuMessage = 'Switched back to local runtime.');
    }
  }

  Future<void> _connectRemoteGpu() async {
    setState(() {
      _connectingRemote = true;
      _remoteGpuMessage = null;
    });
    try {
      if (_isRemote) {
        final next = await _runRemoteAction(
          'connect_remote',
          extra: {
            'url': _remoteUrlCtrl.text.trim(),
            'apiKey': _remoteKeyCtrl.text.trim(),
          },
          showBusy: false,
          rethrowOnError: true,
        );
        if (mounted && next != null) {
          final h = next.lastHealth;
          setState(
            () => _remoteGpuMessage = h != null
                ? 'Connected (${h.device}, torch ${h.torchVersion}, diffusers ${h.diffusersVersion}).'
                : 'Connected to remote GPU worker.',
          );
        }
      } else {
        final h = await ref
            .read(managedRuntimeManagerProvider)
            .connectRemoteGpuWorker(
              url: _remoteUrlCtrl.text,
              apiKey: _remoteKeyCtrl.text,
            );
        if (mounted) {
          setState(
            () => _remoteGpuMessage =
                'Connected (${h.device}, torch ${h.torchVersion}, diffusers ${h.diffusersVersion}).',
          );
        }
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
  }

  Future<void> _applySelectedVersions(ManagedRuntimeState rt) async {
    final nextPrefs = rt.versionPreferences.copyWith(
      diffusersVersion: _draftDiffusers ?? rt.versionPreferences.diffusersVersion,
      transformersVersion:
          _draftTransformers ?? rt.versionPreferences.transformersVersion,
      torchVersion: _draftTorch ?? rt.versionPreferences.torchVersion,
    );
    if (_isRemote) {
      try {
        await _runRemoteAction(
          'upgrade_packages',
          extra: {'preferences': nextPrefs.toJson()},
        );
      } finally {
        if (mounted) {
          setState(() {
            _draftDiffusers = null;
            _draftTransformers = null;
            _draftTorch = null;
          });
        }
      }
      return;
    }
    final mgr = ref.read(managedRuntimeManagerProvider);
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
    if (!_isRemote) {
      ref.listen<AsyncValue<ManagedRuntimeState>>(managedRuntimeStateProvider, (
        prev,
        next,
      ) {
        final prevErr = prev?.asData?.value.lastError;
        final nextErr = next.asData?.value.lastError;
        if (nextErr != null &&
            nextErr.trim().isNotEmpty &&
            nextErr != prevErr &&
            mounted) {
          AnticToast.showError(
            context,
            nextErr,
            title: 'ANTIC Managed Runtime',
          );
        }
      });
    }
    final rt = _isRemote
        ? (_remoteState ?? const ManagedRuntimeState())
        : (ref.watch(managedRuntimeStateProvider).asData?.value ??
            ref.read(managedRuntimeManagerProvider).state);
    final hw = rt.hardwareProfile;
    final assess = rt.assessment;
    final statusCol = _statusColor(rt.status);
    final isBusy = rt.status.isBusy || _remoteActionBusy;
    final hostLabel = _effectiveHostLabel;
    final subtitleText = _isRemote
        ? (_remoteLoading && _remoteState == null
            ? 'Connecting to workspace host ($hostLabel)…'
            : (assess != null
                ? '${assess.summary} · Host ($hostLabel)'
                : 'Runs on workspace host ($hostLabel)'))
        : (assess != null
            ? '${assess.summary} · Shared across all local workspaces'
            : 'Detecting local GPU, VRAM, and driver compatibility…');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusCol.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AnticRadii.pill),
                      border: Border.all(
                        color: statusCol.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      _isRemote && _remoteLoading && _remoteState == null
                          ? 'Checking…'
                          : rt.status.label,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: statusCol,
                      ),
                    ),
                  ),
                  if (_isRemote) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Refresh host runtime status',
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 26,
                        minHeight: 26,
                      ),
                      onPressed: isBusy ? null : _refreshRemote,
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitleText,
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
                    onPressed: isBusy || !_canMutate
                        ? null
                        : () => _installOrRepair(update: true),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const ValueKey('managed-rt-auto-update-switch'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Auto-update runtime packages',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: AnticColors.textPrimary,
                ),
              ),
              subtitle: Text(
                'Keep runtime packages up to date.',
                style: TextStyle(
                  fontSize: 10.5,
                  color: AnticColors.textMuted,
                ),
              ),
              value: rt.versionPreferences.autoUpdate,
              onChanged: _canMutate
                  ? (v) => _setVersionPrefs(
                      rt.versionPreferences.copyWith(autoUpdate: v),
                    )
                  : null,
            ),
          ),
          if (_remoteFetchError != null) ...[
            const SizedBox(height: 6),
            InlineMessage.error(_remoteFetchError!),
          ] else if (assess != null && assess.blockingIssues.isNotEmpty) ...[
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
              if (_canMutate && !rt.status.isInstalled)
                AnticButton(
                  key: const ValueKey('managed-rt-install-btn'),
                  label: 'Install Runtime',
                  icon: Icons.download_rounded,
                  busy: isBusy && !rt.checkingUpdates,
                  onPressed: (!isBusy && assess?.canRunImageGeneration == true)
                      ? () => _installOrRepair(repair: false)
                      : null,
                ),
              if (_canMutate &&
                  rt.status == ManagedRuntimeStatus.installedStopped)
                AnticButton(
                  label: 'Start Runtime',
                  icon: Icons.play_arrow_rounded,
                  busy: _remoteActionBusy,
                  onPressed: isBusy ? null : _startRuntime,
                ),
              if (_canMutate &&
                  rt.status == ManagedRuntimeStatus.runningHealthy)
                AnticButton(
                  label: 'Stop Runtime',
                  icon: Icons.stop_rounded,
                  variant: AnticButtonVariant.outline,
                  busy: _remoteActionBusy,
                  onPressed: isBusy ? null : _stopRuntime,
                ),
              if (_canMutate && rt.status.isInstalled && !isBusy)
                AnticButton(
                  key: const ValueKey('managed-rt-update-btn'),
                  label: 'Update',
                  icon: Icons.system_update_alt_rounded,
                  variant: AnticButtonVariant.outline,
                  onPressed: () => _installOrRepair(update: true),
                ),
              if (_canMutate && !isBusy)
                AnticButton(
                  key: const ValueKey('managed-rt-check-updates-btn'),
                  label: rt.checkingUpdates ? 'Checking…' : 'Check Updates',
                  icon: Icons.refresh_rounded,
                  variant: AnticButtonVariant.ghost,
                  onPressed: rt.checkingUpdates ? null : _checkUpdates,
                ),
              if (_canMutate &&
                  (rt.status == ManagedRuntimeStatus.degraded ||
                      rt.status == ManagedRuntimeStatus.error ||
                      (rt.status.isInstalled && !isBusy)))
                AnticButton(
                  label: 'Repair',
                  icon: Icons.build_rounded,
                  variant: AnticButtonVariant.outline,
                  onPressed: isBusy ? null : () => _installOrRepair(repair: true),
                ),
              if (_canMutate && rt.status.isInstalled && !isBusy)
                AnticButton(
                  label: 'Uninstall',
                  icon: Icons.delete_outline_rounded,
                  variant: AnticButtonVariant.ghost,
                  onPressed: _uninstallRuntime,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AnticColors.obsidian.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(AnticRadii.control),
              border: Border.all(color: AnticColors.hairline),
            ),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                if (_canMutate)
                  _RuntimeSwitchPill(
                    key: const ValueKey('managed-rt-versions-btn'),
                    label: 'Versions',
                    icon: Icons.tune_rounded,
                    active: _activeTab == _RuntimeDetailTab.versions,
                    onTap: () {
                      final opening = _activeTab != _RuntimeDetailTab.versions;
                      setState(
                        () => _activeTab =
                            opening ? _RuntimeDetailTab.versions : null,
                      );
                      if (opening && rt.availableVersions.isEmpty) {
                        _checkUpdates();
                      }
                    },
                  ),
                if (_canMutate)
                  _RuntimeSwitchPill(
                    key: const ValueKey('managed-rt-hw-scale-btn'),
                    label: rt.hardwareScale.hasOverrides
                        ? 'Hardware Scale (Custom)'
                        : 'Hardware Scale',
                    icon: Icons.speed_rounded,
                    active: _activeTab == _RuntimeDetailTab.hardwareScale,
                    onTap: () => setState(
                      () => _activeTab =
                          _activeTab == _RuntimeDetailTab.hardwareScale
                              ? null
                              : _RuntimeDetailTab.hardwareScale,
                    ),
                  ),
                if (_canMutate)
                  _RuntimeSwitchPill(
                    key: const ValueKey('managed-rt-remote-gpu-btn'),
                    label: rt.isUsingRemoteWorker
                        ? 'Remote GPU (Connected)'
                        : 'Remote GPU',
                    icon: Icons.cloud_outlined,
                    active: _activeTab == _RuntimeDetailTab.remoteGpu,
                    onTap: () {
                      final opening = _activeTab != _RuntimeDetailTab.remoteGpu;
                      if (opening &&
                          _remoteUrlCtrl.text.isEmpty &&
                          rt.remoteWorkerUrl.isNotEmpty) {
                        _remoteUrlCtrl.text = rt.remoteWorkerUrl;
                        _remoteKeyCtrl.text = rt.remoteWorkerApiKey;
                      }
                      setState(
                        () => _activeTab =
                            opening ? _RuntimeDetailTab.remoteGpu : null,
                      );
                    },
                  ),
                _RuntimeSwitchPill(
                  key: const ValueKey('managed-rt-diagnostics-btn'),
                  label: 'Diagnostics',
                  icon: Icons.terminal_rounded,
                  active: _activeTab == _RuntimeDetailTab.diagnostics,
                  onTap: () => setState(
                    () => _activeTab =
                        _activeTab == _RuntimeDetailTab.diagnostics
                            ? null
                            : _RuntimeDetailTab.diagnostics,
                  ),
                ),
              ],
            ),
          ),

          // Expandable Runtime Package Version Picker
          if (_activeTab == _RuntimeDetailTab.versions) ...[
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
              enabled: !isBusy && _canMutate,
              onChanged: (v) => setState(() => _draftDiffusers = v),
            ),
            const SizedBox(height: 6),
            _buildVersionDropdown(
              label: 'Transformers',
              currentInstalled: rt.installedPackages['transformers'] ?? '',
              selectedValue: _draftTransformers ??
                  rt.versionPreferences.transformersVersion,
              available: rt.availableVersions['transformers'] ?? const [],
              enabled: !isBusy && _canMutate,
              onChanged: (v) => setState(() => _draftTransformers = v),
            ),
            const SizedBox(height: 6),
            _buildVersionDropdown(
              label: 'PyTorch',
              currentInstalled: rt.installedPackages['torch'] ?? '',
              selectedValue:
                  _draftTorch ?? rt.versionPreferences.torchVersion,
              available: rt.availableVersions['torch'] ?? const [],
              enabled: !isBusy && _canMutate,
              onChanged: (v) => setState(() => _draftTorch = v),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AnticButton(
                  label: 'Reset to Latest',
                  variant: AnticButtonVariant.ghost,
                  onPressed: isBusy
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
                  onPressed: isBusy
                      ? null
                      : () async {
                          if (rt.status.isInstalled) {
                            await _applySelectedVersions(rt);
                          } else {
                            await _setVersionPrefs(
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
          if (_activeTab == _RuntimeDetailTab.hardwareScale) ...[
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
                    onPressed: () => _setHardwareScale(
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
                            onChanged: (v) => _setHardwareScale(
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
                            onChanged: (v) => _setHardwareScale(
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
                            onChanged: (v) => _setHardwareScale(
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
          if (_activeTab == _RuntimeDetailTab.remoteGpu) ...[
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
                    onPressed: _disconnectRemoteGpu,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Keep your Workspace on the host while running Diffusers inference '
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
                  child: AnticSecretField(
                    fieldKey: const ValueKey('remote-gpu-key-field'),
                    controller: _remoteKeyCtrl,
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
                  onPressed: _connectRemoteGpu,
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
          if (_activeTab == _RuntimeDetailTab.diagnostics) ...[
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
              'Endpoint: ${rt.activeEndpointUrl}\n'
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
                  child: SelectionContainer.disabled(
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
              ),
            ],
          ],
        ],
      ),
    ),
        if (widget.showLocalEngines) ...[
          const SizedBox(height: Gap.md),
          HostRuntimeSuiteSection(
            workspaceId: widget.workspaceId,
            deployment: widget.deployment,
            remoteHostLabel: widget.remoteHostLabel,
            initiallyExpanded: true,
          ),
        ],
      ],
    );
  }
}

class _RuntimeSwitchPill extends StatelessWidget {
  const _RuntimeSwitchPill({
    super.key,
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AnticRadii.control - 2),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AnticRadii.control - 2),
          color: active
              ? AnticColors.emerald.withValues(alpha: 0.16)
              : Colors.transparent,
          border: Border.all(
            color: active ? AnticColors.emeraldLine : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13.5,
              color: active ? AnticColors.emerald : AnticColors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? AnticColors.textPrimary : AnticColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
