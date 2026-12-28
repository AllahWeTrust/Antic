import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/workspace.dart';
import '../../domain/workspace/workspace_query.dart';
import '../app_prefs_provider.dart';
import '../providers.dart';
import 'workspace_sync_bus.dart';

/// Host-level realtime sync manager strictly for the **exposed Host Web Panel**
/// (e.g. `https://antic.nex-wise.com` / Dokploy `antic-server`, where
/// `webAuthSessionProvider.serverBacked == true`).
///
/// External/static Web clients (e.g. `https://antic-three.vercel.app`) that
/// only connect to an individual workspace NEVER activate this controller so
/// host global settings (theme/palettes/profile) and other workspaces NEVER
/// leak to unrelated clients.
class HostPanelSyncController {
  HostPanelSyncController(this._ref);

  final Ref _ref;
  static const _apiBase = String.fromEnvironment('ANTIC_API_BASE_URL');
  static const _syncedKeys = [
    'profile_name',
    'theme_mode',
    'dark_palette_json',
    'light_palette_json',
  ];

  bool _active = false;
  WebSocketChannel? _socket;
  StreamSubscription<dynamic>? _socketSub;
  StreamSubscription<void>? _prefsOutSub;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  Timer? _prefsPushDebounce;
  bool _awaitingPong = false;

  String get serverRoot {
    final base = _apiBase.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isNotEmpty) return base;
    return kIsWeb ? Uri.base.origin : '';
  }

  bool get isActive => _active;

  Dio _dio() => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 10),
      validateStatus: (s) => s != null && s < 600,
    ),
  );

  /// Activates bidirectional Host Web Panel sync (prefs + workspaces over
  /// `/api/v1/host/ws`). Safe to call repeatedly.
  Future<void> activate() async {
    if (!kIsWeb && _apiBase.trim().isEmpty) return;
    if (serverRoot.isEmpty) return;
    if (_active) {
      await pullAll();
      return;
    }
    _active = true;
    await pullAll();
    if (!_active) return;
    await _prefsOutSub?.cancel();
    _prefsOutSub = WorkspaceSyncBus.instance.hostPrefsStream.listen((_) {
      if (!_active) return;
      _prefsPushDebounce?.cancel();
      _prefsPushDebounce = Timer(const Duration(milliseconds: 180), () {
        if (_active) unawaited(_pushLocalPrefsToHost());
      });
    });
    unawaited(_connectHostWebSocket());
  }

  /// Deactivates and closes the host WebSocket (e.g. on Sign Out).
  Future<void> deactivate() async {
    _active = false;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _prefsPushDebounce?.cancel();
    await _prefsOutSub?.cancel();
    _prefsOutSub = null;
    await _socketSub?.cancel();
    _socketSub = null;
    try {
      await _socket?.sink.close();
    } catch (_) {}
    _socket = null;
  }

  Future<void> pullAll() async {
    await Future.wait([pullHostPrefs(), syncHostWorkspaces()]);
  }

  Future<void> pullHostPrefs() async {
    if (!_active || serverRoot.isEmpty) return;
    try {
      final res = await _dio().get<dynamic>(
        '$serverRoot/api/v1/host/prefs?_ts=${DateTime.now().millisecondsSinceEpoch}',
      );
      if (res.statusCode == 200 && res.data is Map) {
        final raw = (res.data as Map)['prefs'];
        if (raw is Map) {
          await _applyIncomingHostPrefs(raw);
        }
      }
    } catch (_) {}
  }

  Future<void> _applyIncomingHostPrefs(Map<dynamic, dynamic> raw) async {
    final store = _ref.read(appPrefsStoreProvider);
    var changed = false;
    await WorkspaceSyncBus.instance.runHostSuppressed(() async {
      for (final k in _syncedKeys) {
        final v = raw[k]?.toString();
        if (v == null) continue;
        final cur = await store.read(k);
        if (cur != v) {
          await store.write(k, v);
          changed = true;
        }
      }
    });
    if (changed) {
      WorkspaceSyncBus.instance.notifyRemoteHostPrefsApplied();
    }
  }

  Future<void> _pushLocalPrefsToHost() async {
    if (!_active || serverRoot.isEmpty) return;
    try {
      final store = _ref.read(appPrefsStoreProvider);
      final prefs = <String, String>{};
      for (final k in _syncedKeys) {
        final v = await store.read(k);
        if (v != null) prefs[k] = v;
      }
      if (prefs.isEmpty) return;
      await _dio().put<dynamic>(
        '$serverRoot/api/v1/host/prefs',
        data: {'prefs': prefs},
      );
    } catch (_) {}
  }

  /// Reconciles the local browser Drift workspace list with the Host server's
  /// authoritative workspace list (creates, edits, AND deletions).
  Future<void> syncHostWorkspaces() async {
    if (serverRoot.isEmpty) return;
    try {
      final res = await _dio().get<dynamic>(
        '$serverRoot/api/v1/workspaces?_ts=${DateTime.now().millisecondsSinceEpoch}',
      );
      if (res.statusCode != 200 || res.data is! Map) return;
      final list = (res.data as Map)['workspaces'];
      if (list is! List) return;
      final repo = _ref.read(workspaceRepositoryProvider);
      final origin = serverRoot;
      final now = DateTime.now().toUtc();
      final incomingIds = <String>{};

      await WorkspaceSyncBus.instance.runHostSuppressed(() async {
        for (final raw in list) {
          if (raw is! Map) continue;
          final id = raw['id']?.toString() ?? '';
          final name = raw['name']?.toString() ?? '';
          if (id.isEmpty || name.isEmpty) continue;
          incomingIds.add(id);
          final existing = await repo.findById(id);
          final createdAt =
              DateTime.tryParse(raw['createdAt']?.toString() ?? '') ?? now;
          await repo.save(
            Workspace(
              id: id,
              name: name,
              description: raw['description']?.toString(),
              deployment: DeploymentType.custom,
              location: origin,
              status: ConnectionStatus.ready,
              createdAt: existing?.createdAt ?? createdAt,
              lastUsedAt: existing?.lastUsedAt ?? now,
            ),
          );
        }
        // Reconcile deletions ONLY for workspaces belonging to this host origin
        // (preserve any other external workspaces the user manually connected).
        final existingPage = await repo.fetchPage(
          query: const WorkspaceQuery(),
          limit: 500,
        );
        for (final existing in existingPage.items) {
          if (incomingIds.contains(existing.id)) continue;
          String existingOrigin = '';
          try {
            existingOrigin = parseServerAddress(existing.location).origin;
          } catch (_) {}
          if (existingOrigin == origin) {
            await repo.delete(existing.id);
          }
        }
      });

      WorkspaceSyncBus.instance.notifyRemoteHostWorkspacesApplied();
    } catch (_) {}
  }

  /// Creates a new workspace directly on the Host server from the exposed Web Panel.
  Future<Workspace> createHostWorkspace({
    required String name,
    String? description,
  }) async {
    final res = await _dio().post<dynamic>(
      '$serverRoot/api/v1/workspaces',
      data: {
        'name': name.trim(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
      },
    );
    if ((res.statusCode == 200 || res.statusCode == 201) && res.data is Map) {
      final raw = (res.data as Map)['workspace'];
      if (raw is Map) {
        final id = raw['id']?.toString() ?? '';
        final wsName = raw['name']?.toString() ?? name.trim();
        final ws = Workspace(
          id: id,
          name: wsName,
          description: raw['description']?.toString(),
          deployment: DeploymentType.custom,
          location: serverRoot,
          status: ConnectionStatus.ready,
          createdAt:
              DateTime.tryParse(raw['createdAt']?.toString() ?? '') ??
              DateTime.now().toUtc(),
          lastUsedAt: DateTime.now().toUtc(),
        );
        await WorkspaceSyncBus.instance.runHostSuppressed(
          () => _ref.read(workspaceRepositoryProvider).save(ws),
        );
        WorkspaceSyncBus.instance.notifyRemoteHostWorkspacesApplied();
        return ws;
      }
    }
    final err = (res.data is Map ? (res.data as Map)['error']?.toString() : null) ??
        'Host rejected workspace creation (HTTP ${res.statusCode}).';
    throw Exception(err);
  }

  /// Updates an existing Host workspace's name/description from the exposed Web Panel.
  Future<Workspace> updateHostWorkspace({
    required Workspace existing,
    required String name,
    String? description,
  }) async {
    final res = await _dio().put<dynamic>(
      '$serverRoot/api/v1/workspaces/${Uri.encodeComponent(existing.id)}',
      data: {
        'name': name.trim(),
        'description': description?.trim().isEmpty == true
            ? null
            : description?.trim(),
      },
    );
    if (res.statusCode == 200 && res.data is Map) {
      final updated = existing.copyWith(
        name: name.trim(),
        description: description?.trim().isEmpty == true
            ? null
            : description?.trim(),
      );
      await WorkspaceSyncBus.instance.runHostSuppressed(
        () => _ref.read(workspaceRepositoryProvider).save(updated),
      );
      WorkspaceSyncBus.instance.notifyRemoteHostWorkspacesApplied();
      return updated;
    }
    final err = (res.data is Map ? (res.data as Map)['error']?.toString() : null) ??
        'Host rejected workspace update (HTTP ${res.statusCode}).';
    throw Exception(err);
  }

  /// Deletes an existing Host workspace from the exposed Web Panel.
  Future<void> deleteHostWorkspace(
    String id, {
    bool deleteLocalFiles = false,
  }) async {
    final res = await _dio().delete<dynamic>(
      '$serverRoot/api/v1/workspaces/${Uri.encodeComponent(id)}'
      '${deleteLocalFiles ? '?deleteFiles=true' : ''}',
    );
    if (res.statusCode == 200 || res.statusCode == 404) {
      await WorkspaceSyncBus.instance.runHostSuppressed(
        () => _ref.read(workspaceRepositoryProvider).delete(id),
      );
      WorkspaceSyncBus.instance.notifyRemoteHostWorkspacesApplied();
      return;
    }
    final err = (res.data is Map ? (res.data as Map)['error']?.toString() : null) ??
        'Host rejected workspace deletion (HTTP ${res.statusCode}).';
    throw Exception(err);
  }

  bool isHostOriginWorkspace(Workspace ws) {
    if (serverRoot.isEmpty) return false;
    try {
      return parseServerAddress(ws.location).origin == serverRoot;
    } catch (_) {
      return false;
    }
  }

  Future<void> _connectHostWebSocket() async {
    if (!_active || serverRoot.isEmpty) return;
    Uri httpOrigin;
    try {
      httpOrigin = parseServerAddress(serverRoot);
    } catch (_) {
      return;
    }
    final wsUri = Uri(
      scheme: httpOrigin.scheme == 'https' ? 'wss' : 'ws',
      host: httpOrigin.host,
      port: httpOrigin.hasPort ? httpOrigin.port : null,
      path: '/api/v1/host/ws',
    );
    _pingTimer?.cancel();
    await _socketSub?.cancel();
    try {
      await _socket?.sink.close();
    } catch (_) {}

    try {
      final channel = WebSocketChannel.connect(wsUri);
      _socket = channel;
      await channel.ready;
      if (!_active || _socket != channel) {
        try {
          await channel.sink.close();
        } catch (_) {}
        return;
      }
      _awaitingPong = false;
      _pingTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        if (!_active || _socket != channel) {
          _pingTimer?.cancel();
          return;
        }
        if (_awaitingPong) {
          _pingTimer?.cancel();
          try {
            unawaited(channel.sink.close());
          } catch (_) {}
          _scheduleReconnect();
          return;
        }
        _awaitingPong = true;
        try {
          channel.sink.add(jsonEncode({'type': 'ping'}));
        } catch (_) {
          _pingTimer?.cancel();
          _scheduleReconnect();
        }
      });
      _socketSub = channel.stream.listen(
        (raw) {
          if (!_active) return;
          try {
            final msg = jsonDecode(raw.toString());
            if (msg is! Map) return;
            final type = msg['type']?.toString() ?? '';
            if (type == 'pong') {
              _awaitingPong = false;
              return;
            }
            _awaitingPong = false;
            if (type == 'ready') {
              unawaited(pullAll());
            } else if (type == 'host_prefs_changed') {
              final prefs = msg['prefs'];
              if (prefs is Map) {
                unawaited(_applyIncomingHostPrefs(prefs));
              } else {
                unawaited(pullHostPrefs());
              }
            } else if (type == 'host_workspaces_changed') {
              unawaited(syncHostWorkspaces());
            } else if (type == 'runtime_changed') {
              WorkspaceSyncBus.instance.notifyRemoteRuntimeChanged();
            }
          } catch (_) {}
        },
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (!_active) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (_active) unawaited(_connectHostWebSocket());
    });
  }
}

final hostPanelSyncProvider = Provider<HostPanelSyncController>((ref) {
  final ctrl = HostPanelSyncController(ref);
  ref.onDispose(() {
    unawaited(ctrl.deactivate());
  });
  return ctrl;
});
