import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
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
import '../../../core/widgets/antic_toast.dart';
import '../../../core/widgets/provider_logo.dart';
import '../../../core/widgets/speech_provider_logo.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/runtime/host_runtime_suite.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/server_address.dart';
import '../../../domain/workspace/workspace.dart';

/// Shared deduplicated remote client & short-lived cache for host runtime
/// suite status/actions across [HostRuntimeSuiteSection] and single-card
/// speech model views (zero redundant network storms).
class HostRuntimeSuiteRemoteClient {
  const HostRuntimeSuiteRemoteClient._();

  static final Map<String, Future<HostRuntimeSuiteSnapshot?>> _inFlightByOrigin =
      {};
  static final Map<String, ({HostRuntimeSuiteSnapshot snap, int tsMs})>
  _cacheByOrigin = {};

  static HostRuntimeSuiteSnapshot? peekCached(String origin) =>
      _cacheByOrigin[origin]?.snap;

  static Future<({String origin, String token})?> resolveHost(
    WidgetRef ref, {
    String? workspaceId,
    String remoteHostLabel = '',
  }) async {
    final loc = remoteHostLabel.trim().isNotEmpty
        ? remoteHostLabel.trim()
        : (kIsWeb ? Uri.base.origin : '');
    if (loc.isEmpty) return null;
    String origin;
    try {
      origin = parseServerAddress(loc).origin;
    } catch (_) {
      return null;
    }
    Workspace? ws;
    if (workspaceId != null) {
      try {
        ws = await ref
            .read(workspaceRepositoryProvider)
            .findById(workspaceId);
      } catch (_) {}
    }
    final token = await RemoteProxyResolver.resolveAuthToken(
      prefsStore: ref.read(appPrefsStoreProvider),
      workspace: ws,
      serverOrigin: origin,
    );
    return (origin: origin, token: token);
  }

  static Future<HostRuntimeSuiteSnapshot?> fetchStatus({
    required String origin,
    required String token,
    bool force = false,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cached = _cacheByOrigin[origin];
    if (!force && cached != null && (nowMs - cached.tsMs) < 3500) {
      return cached.snap;
    }

    Future<HostRuntimeSuiteSnapshot?> fetchOne() async {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 15),
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      final res = await dio.get<dynamic>(
        '$origin/api/v1/runtimes/status?_ts=${DateTime.now().millisecondsSinceEpoch}',
        options: Options(
          headers: {
            'Accept': 'application/json',
            if (token.isNotEmpty) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final parsed = HostRuntimeSuiteSnapshot.fromJson(
          Map<String, dynamic>.from(res.data as Map),
        );
        _cacheByOrigin[origin] = (
          snap: parsed,
          tsMs: DateTime.now().millisecondsSinceEpoch,
        );
        return parsed;
      }
      throw Exception(
        (res.data is Map ? (res.data as Map)['error']?.toString() : null) ??
            'HTTP ${res.statusCode}',
      );
    }

    final existing = _inFlightByOrigin[origin];
    final future = existing ?? fetchOne();
    if (existing == null) _inFlightByOrigin[origin] = future;
    try {
      return await future;
    } finally {
      if (existing == null) {
        unawaited(_inFlightByOrigin.remove(origin));
      }
    }
  }

  static Future<int> queryOtherWorkspaceCount({
    required String origin,
    required String token,
    required HostRuntimeKind kind,
    String? workspaceId,
  }) async {
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 10),
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      final res = await dio.get<dynamic>(
        '$origin/api/v1/runtimes/usage',
        queryParameters: {
          'component': kind.wireName,
          if (workspaceId != null && workspaceId.isNotEmpty)
            'workspaceId': workspaceId,
        },
        options: Options(
          headers: {
            'Accept': 'application/json',
            if (token.isNotEmpty) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (res.statusCode == 200 && res.data is Map) {
        return ((res.data as Map)['otherWorkspaceCount'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
    return 0;
  }

  static Future<HostRuntimeSuiteSnapshot> runAction({
    required String origin,
    required String token,
    required HostRuntimeKind kind,
    required String action,
    bool includeSystem = false,
    String? workspaceId,
  }) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(minutes: 20),
        validateStatus: (s) => s != null && s < 600,
      ),
    );
    final res = await dio.post<dynamic>(
      '$origin/api/v1/runtimes/action',
      data: {
        'component': kind.wireName,
        'action': action,
        if (includeSystem) 'includeSystem': true,
        if (workspaceId != null && workspaceId.isNotEmpty)
          'workspaceId': workspaceId,
      },
      options: Options(
        headers: {
          'Accept': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ),
    );
    if (res.statusCode == 200 && res.data is Map) {
      final snap = HostRuntimeSuiteSnapshot.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
      _cacheByOrigin[origin] = (
        snap: snap,
        tsMs: DateTime.now().millisecondsSinceEpoch,
      );
      return snap;
    }
    final err =
        (res.data is Map ? (res.data as Map)['error']?.toString() : null) ??
        'Action "$action" failed (HTTP ${res.statusCode}).';
    throw Exception(err);
  }
}

/// Unified, minimal, zero-external-setup Host Runtime Suite panel.
///
/// Manages global machine-wide companion inference engines directly inside
/// ANTIC on BOTH Local Desktop AND Web/Remote Server (VPS):
/// - Inference Engines: Ollama, ComfyUI
/// (Cloudflare Tunnel auto-installs inside Expose to Internet; FFmpeg is
/// provisioned on-demand; Local Speech Models live under Voice & Speech.)
class HostRuntimeSuiteSection extends ConsumerStatefulWidget {
  const HostRuntimeSuiteSection({
    super.key,
    this.workspaceId,
    this.deployment = DeploymentType.local,
    this.remoteHostLabel = '',
    this.kinds = const [
      HostRuntimeKind.ollama,
      HostRuntimeKind.comfyui,
    ],
    this.compact = false,
    this.onlyShowWhenInactive = false,
    this.initiallyExpanded = false,
    this.onComponentReady,
  });

  final String? workspaceId;
  final DeploymentType deployment;
  final String remoteHostLabel;
  final List<HostRuntimeKind> kinds;
  final bool compact;
  final bool onlyShowWhenInactive;
  final bool initiallyExpanded;
  final Future<void> Function(HostRuntimeComponentState state)? onComponentReady;

  @override
  ConsumerState<HostRuntimeSuiteSection> createState() =>
      _HostRuntimeSuiteSectionState();
}

class _HostRuntimeSuiteSectionState
    extends ConsumerState<HostRuntimeSuiteSection> {
  HostRuntimeSuiteSnapshot? _remoteSnapshot;
  bool _remoteLoading = false;
  final Set<HostRuntimeKind> _busyKinds = {};
  StreamSubscription<void>? _remoteSub;
  Timer? _remoteDebounce;
  late bool _expanded;

  bool get _isRemote => kIsWeb || widget.deployment != DeploymentType.local;

  @override
  void initState() {
    super.initState();
    _expanded = widget.compact || widget.initiallyExpanded;
    if (_isRemote) {
      final loc = widget.remoteHostLabel.trim().isNotEmpty
          ? widget.remoteHostLabel.trim()
          : (kIsWeb ? Uri.base.origin : '');
      if (loc.isNotEmpty) {
        try {
          _remoteSnapshot = HostRuntimeSuiteRemoteClient.peekCached(
            parseServerAddress(loc).origin,
          );
        } catch (_) {}
      }
      _remoteLoading = _remoteSnapshot == null;
      _subscribeRemote();
      Future.microtask(() => _refreshRemote(silent: true));
    }
  }

  @override
  void didUpdateWidget(covariant HostRuntimeSuiteSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceId != widget.workspaceId ||
        oldWidget.deployment != widget.deployment ||
        oldWidget.remoteHostLabel != widget.remoteHostLabel) {
      _remoteSub?.cancel();
      _remoteSub = null;
      _remoteSnapshot = null;
      if (_isRemote) {
        _remoteLoading = true;
        _subscribeRemote();
        Future.microtask(() => _refreshRemote(silent: true));
      }
    }
  }

  void _subscribeRemote() {
    _remoteSub?.cancel();
    _remoteSub = WorkspaceSyncBus.instance.remoteRuntimeChangedStream.listen((
      _,
    ) {
      if (!mounted || !_isRemote) return;
      _remoteDebounce?.cancel();
      _remoteDebounce = Timer(const Duration(milliseconds: 500), () {
        if (mounted && _isRemote) {
          _refreshRemote(silent: true, force: true);
        }
      });
    });
  }

  @override
  void dispose() {
    _remoteDebounce?.cancel();
    _remoteSub?.cancel();
    super.dispose();
  }

  Future<void> _refreshRemote({bool silent = false, bool force = false}) async {
    if (!mounted || !_isRemote) return;
    if (!silent) {
      setState(() {
        _remoteLoading = _remoteSnapshot == null;
      });
    }
    final host = await HostRuntimeSuiteRemoteClient.resolveHost(
      ref,
      workspaceId: widget.workspaceId,
      remoteHostLabel: widget.remoteHostLabel,
    );
    if (!mounted) return;
    if (host == null) {
      setState(() => _remoteLoading = false);
      if (!silent) {
        AnticToast.showError(
          context,
          'Host address unavailable.',
          title: 'Host Runtime',
        );
      }
      return;
    }

    try {
      final snap = await HostRuntimeSuiteRemoteClient.fetchStatus(
        origin: host.origin,
        token: host.token,
        force: force,
      );
      if (!mounted) return;
      setState(() {
        if (snap != null) _remoteSnapshot = snap;
        _remoteLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _remoteLoading = false);
      if (!silent) {
        AnticToast.showError(
          context,
          e.toString().replaceFirst('Exception: ', ''),
          title: 'Host Runtime',
        );
      }
    }
  }

  Future<void> _runAction(
    HostRuntimeKind kind,
    String action, {
    bool includeSystem = false,
  }) async {
    if (_busyKinds.contains(kind)) return;
    setState(() {
      _busyKinds.add(kind);
    });
    try {
      HostRuntimeComponentState? resultState;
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
          kind: kind,
          action: action,
          includeSystem: includeSystem,
          workspaceId: widget.workspaceId,
        );
        if (mounted) {
          setState(() => _remoteSnapshot = snap);
        }
        resultState = snap.component(kind);
      } else {
        final prov = ref.read(hostRuntimeProvisionerProvider);
        switch (action) {
          case 'install':
          case 'repair':
            resultState = await prov.install(kind);
            break;
          case 'start':
            resultState = await prov.start(kind);
            break;
          case 'stop':
            resultState = await prov.stop(kind);
            break;
          case 'uninstall':
            resultState = await prov.uninstall(
              kind,
              includeSystem: includeSystem,
            );
            break;
          default:
            resultState = await prov.refresh(kind);
        }
      }
      if (resultState.status.isActive && widget.onComponentReady != null) {
        await widget.onComponentReady!(resultState);
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        AnticToast.showError(context, msg, title: kind.label);
      }
    } finally {
      if (mounted) {
        setState(() => _busyKinds.remove(kind));
      }
    }
  }

  Future<void> _confirmUninstall(HostRuntimeComponentState item) async {
    final isSysOllama =
        item.kind == HostRuntimeKind.ollama && !item.managedByAntic;
    final ok = await confirmAnticDelete(
      context,
      title: 'Uninstall ${item.kind.label}?',
      message: isSysOllama
          ? 'Removes the system-installed Ollama binary. Your downloaded Ollama models (~/.ollama/models) will NOT be deleted, so you can reinstall Ollama directly from ANTIC at any time.'
          : 'Removes only ANTIC\'s managed ${item.kind.label} runtime files. Your downloaded models and workspace data will NOT be deleted.',
      confirmLabel: 'Uninstall',
    );
    if (!ok) return;
    await _runAction(
      item.kind,
      'uninstall',
      includeSystem: isSysOllama,
    );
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

  Widget _leadingVisualFor(HostRuntimeComponentState item) {
    final active = item.status.isActive;
    switch (item.kind) {
      case HostRuntimeKind.ollama:
        return const ProviderLogo(kind: ProviderKind.ollama, size: 17);
      case HostRuntimeKind.comfyui:
        return const ProviderLogo(kind: ProviderKind.comfyUi, size: 17);
      case HostRuntimeKind.speechStt:
        return const SpeechBrandLogo(brandId: 'openai', size: 17);
      case HostRuntimeKind.speechTts:
        return const SpeechBrandLogo(brandId: 'voxcpm', size: 17);
      case HostRuntimeKind.speechSeamless:
        return const SpeechBrandLogo(brandId: 'meta', size: 17);
      default:
        final icon = switch (item.kind) {
          HostRuntimeKind.diffusers => Icons.auto_awesome_rounded,
          HostRuntimeKind.ffmpeg => Icons.movie_creation_outlined,
          HostRuntimeKind.cloudflared => Icons.public_rounded,
          _ => Icons.hub_outlined,
        };
        return Icon(
          icon,
          size: 16,
          color: active ? AnticColors.emerald : AnticColors.textSecondary,
        );
    }
  }

  String _cleanSubtitle(HostRuntimeComponentState item) {
    if (item.status.isInstalled && item.detail.isNotEmpty) {
      return item.detail;
    }
    return item.kind.subtitle;
  }

  List<({String? header, List<HostRuntimeComponentState> items})> _groupItems(
    List<HostRuntimeComponentState> items,
  ) {
    if (widget.compact || items.length <= 2) {
      return [(header: null, items: items)];
    }
    final engines = <HostRuntimeComponentState>[];
    final speech = <HostRuntimeComponentState>[];
    final tools = <HostRuntimeComponentState>[];
    for (final it in items) {
      switch (it.kind) {
        case HostRuntimeKind.ollama ||
            HostRuntimeKind.comfyui ||
            HostRuntimeKind.diffusers:
          engines.add(it);
        case HostRuntimeKind.speechStt ||
            HostRuntimeKind.speechTts ||
            HostRuntimeKind.speechSeamless:
          speech.add(it);
        case HostRuntimeKind.ffmpeg || HostRuntimeKind.cloudflared:
          tools.add(it);
      }
    }
    return [
      if (engines.isNotEmpty) (header: 'INFERENCE ENGINES', items: engines),
      if (speech.isNotEmpty) (header: 'SPEECH RUNTIMES', items: speech),
      if (tools.isNotEmpty) (header: 'SYSTEM TOOLS', items: tools),
    ];
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final snap = _isRemote
        ? (_remoteSnapshot ??
            HostRuntimeSuiteSnapshot(
              components: {
                for (final k in HostRuntimeKind.values)
                  k: HostRuntimeComponentState(kind: k),
              },
            ))
        : (ref.watch(hostRuntimeSuiteProvider).asData?.value ??
            ref.read(hostRuntimeProvisionerProvider).snapshot);

    final items = [
      for (final k in widget.kinds) snap.component(k),
    ];

    if (widget.onlyShowWhenInactive &&
        !_remoteLoading &&
        items.every((c) => c.status.isActive)) {
      return const SizedBox.shrink();
    }

    return Container(
      key: ValueKey(
        widget.compact
            ? 'host-runtime-suite-compact-${widget.kinds.map((k) => k.wireName).join('-')}'
            : 'host-runtime-suite-panel',
      ),
      padding: EdgeInsets.all(widget.compact ? Gap.sm : Gap.md),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.compact) ...[
            InkWell(
              key: const ValueKey('runtime-suite-toggle-btn'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(
                      Icons.hub_outlined,
                      size: 16,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Local Inference Engines',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            _isRemote &&
                                    _remoteLoading &&
                                    _remoteSnapshot == null
                                ? 'Checking engine status…'
                                : items
                                    .map(
                                      (c) =>
                                          '${c.kind.label}: ${c.status.isActive ? 'Ready' : c.status.label}',
                                    )
                                    .join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AnticColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('runtime-suite-refresh-btn'),
                      tooltip: 'Refresh all host runtime statuses',
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 26,
                        minHeight: 26,
                      ),
                      onPressed: _remoteLoading
                          ? null
                          : () {
                              if (_isRemote) {
                                _refreshRemote(force: true);
                              } else {
                                ref
                                    .read(hostRuntimeProvisionerProvider)
                                    .refreshAll();
                              }
                            },
                    ),
                    Tooltip(
                      message: _expanded
                          ? 'Collapse runtime engines'
                          : 'Expand to install, start, stop, or remove engines',
                      child: Icon(
                        _expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_expanded) ...[
              const SizedBox(height: Gap.sm),
            ],
          ],
          if (_expanded) ...[
            for (var gIdx = 0; gIdx < _groupItems(items).length; gIdx++) ...[
              () {
                final group = _groupItems(items)[gIdx];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (gIdx > 0) const SizedBox(height: Gap.md),
                    if (group.header != null) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          group.header!,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.9,
                            color: AnticColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Gap.sm,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AnticColors.obsidian.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AnticColors.hairline.withValues(alpha: 0.8),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < group.items.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                color: AnticColors.hairline.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: _buildRow(group.items[i]),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              }(),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildRow(HostRuntimeComponentState item) {
    final busy = _busyKinds.contains(item.kind) || item.status.isBusy;
    final col = _statusColor(item.status);
    final showProgress =
        item.status == HostRuntimeStatus.installing &&
        item.progressStage.isNotEmpty;

    return Column(
      key: ValueKey('host-rt-row-${item.kind.wireName}'),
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
                _leadingVisualFor(item),
                const SizedBox(width: 7),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              item.kind.label,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (item.version.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              item.version,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontFamily: 'monospace',
                                color: AnticColors.textMuted,
                              ),
                            ),
                          ],
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: col.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(
                                AnticRadii.pill,
                              ),
                              border: Border.all(
                                color: col.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Text(
                              _isRemote && _remoteLoading && _remoteSnapshot == null
                                  ? 'Checking…'
                                  : item.status.label,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: col,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _cleanSubtitle(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AnticColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (_isRemote && _remoteLoading && _remoteSnapshot == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 1.8),
                    ),
                  )
                else if (!item.status.isInstalled)
                  AnticButton(
                    key: ValueKey('host-rt-install-${item.kind.wireName}'),
                    label: 'Install',
                    icon: Icons.download_rounded,
                    variant: AnticButtonVariant.outline,
                    busy: busy,
                    onPressed: busy
                        ? null
                        : () => _runAction(item.kind, 'install'),
                  )
                else ...[
                  if (item.kind.isService &&
                      item.status != HostRuntimeStatus.running)
                    AnticButton(
                      key: ValueKey('host-rt-start-${item.kind.wireName}'),
                      label: 'Start',
                      icon: Icons.play_arrow_rounded,
                      variant: AnticButtonVariant.outline,
                      busy: busy,
                      onPressed: busy
                          ? null
                          : () => _runAction(item.kind, 'start'),
                    ),
                  if (item.kind.isService &&
                      item.status == HostRuntimeStatus.running)
                    AnticButton(
                      key: ValueKey('host-rt-stop-${item.kind.wireName}'),
                      label: 'Stop',
                      icon: Icons.stop_rounded,
                      variant: AnticButtonVariant.outline,
                      busy: busy,
                      onPressed: busy
                          ? null
                          : () => _runAction(item.kind, 'stop'),
                    ),
                  if (item.managedByAntic ||
                      item.kind == HostRuntimeKind.ollama)
                    Tooltip(
                      message:
                          'Uninstall ${item.kind.label} runtime (downloaded models are preserved)',
                      child: AnticButton(
                        key: ValueKey(
                          'host-rt-uninstall-${item.kind.wireName}',
                        ),
                        label: 'Uninstall',
                        icon: Icons.delete_outline_rounded,
                        variant: AnticButtonVariant.ghost,
                        onPressed: busy ? null : () => _confirmUninstall(item),
                      ),
                    ),
                ],
              ],
            ),
          ],
        ),
        if (showProgress) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  item.progressStage,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AnticColors.heritageGold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(item.progressFraction * 100).round()}%',
                style: TextStyle(
                  fontSize: 10.5,
                  fontFamily: 'monospace',
                  color: AnticColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          LinearProgressIndicator(
            value: item.progressFraction > 0 ? item.progressFraction : null,
            minHeight: 4,
            borderRadius: BorderRadius.circular(4),
            color: AnticColors.emerald,
            backgroundColor: AnticColors.hairline,
          ),
        ],
        if (item.lastError != null && item.lastError!.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            item.lastError!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: AnticColors.danger),
          ),
        ],
      ],
    );
  }
}
