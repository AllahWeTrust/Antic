import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_types.dart';
import '../../domain/media/media_generation.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/playground/playground_tools.dart';
import '../../domain/runtime/host_runtime_suite.dart';
import '../../domain/runtime/managed_runtime.dart';
import '../../domain/speech/speech_routing.dart';
import '../../domain/usage/usage_entities.dart';
import '../../domain/workspace/deployment.dart';
import '../../infrastructure/agent/mcp_client_service.dart';
import '../../infrastructure/playground/playground_tool_executor.dart';
import '../../server/antic_http_server.dart';
import '../agent/agent_execution_layer.dart';
import '../agent/studio_controller.dart';
import '../app_prefs_provider.dart';
import '../chat/antic_platform_tools.dart';
import '../chat/chat_title_generator.dart';
import '../chat/slash_command_expander.dart';
import '../model/model_hub_controller.dart';
import '../providers.dart';
import '../speech/workspace_speech_controller.dart';
import '../workspace/opened_workspace.dart';
import '../workspace/workspace_list_controller.dart';
import '../workspace/workspace_service.dart';
import 'host_panel_sync_controller.dart';
import 'local_host_controller.dart';
import 'workspace_bundle_service.dart';
import 'workspace_sync_bus.dart';
import 'workspace_sync_service.dart';

class _IoLocalHostController extends LocalHostControllerBase {
  static const _tokenPrefKey = 'local_host_access_token_v1';
  static const _trayPrefKey = 'minimize_to_tray_on_close_v1';
  static const _portPrefKey = 'local_host_port_v1';
  static const _cfTokenPrefKey = 'cloudflare_tunnel_token_v1';
  static const _cfPublicUrlPrefKey = 'cloudflare_public_url_v1';
  static const _cfHostnamePrefKey = 'cloudflare_named_hostname_v1';
  static const _cfNamedTunnelName = 'antic-desktop';

  AnticServer? _server;
  Process? _tunnelProc;
  StreamSubscription<String>? _syncBusSub;
  StreamSubscription<LiveAgentStreamSnapshot>? _localStreamSub;
  StreamSubscription<void>? _hostPrefsSub;
  StreamSubscription<void>? _hostWorkspacesSub;
  StreamSubscription<ManagedRuntimeState>? _runtimeStreamSub;
  Timer? _runtimeBroadcastDebounce;
  final Map<String, Timer> _wsBroadcastDebounces = {};
  final Map<String, Future<Map<String, dynamic>>> _exportInFlight = {};
  final Map<String, ({DateTime at, Map<String, dynamic> data})> _exportCache = {};
  final Map<String, CancelToken> _hostAgentCancels = {};
  static const _uuid = Uuid();

  static const _syncedHostPrefKeys = [
    'profile_name',
    'theme_mode',
    'dark_palette_json',
    'light_palette_json',
  ];

  Future<Map<String, String>> _readHostPrefsMap() async {
    final store = ref.read(appPrefsStoreProvider);
    final out = <String, String>{};
    for (final k in _syncedHostPrefKeys) {
      final v = await store.read(k);
      if (v != null) out[k] = v;
    }
    return out;
  }

  @override
  LocalHostState build() {
    final supported = Platform.isWindows || Platform.isMacOS || Platform.isLinux;
    if (supported) {
      unawaited(_loadSavedPrefs());
      _syncBusSub = WorkspaceSyncBus.instance.stream.listen((wsId) {
        notifyWorkspaceChanged(wsId);
      });
      _localStreamSub =
          WorkspaceSyncBus.instance.localStreamDeltaStream.listen((snap) {
        _server?.broadcastWorkspaceStreamDelta(snap.workspaceId, snap.toJson());
      });
      _hostPrefsSub = WorkspaceSyncBus.instance.hostPrefsStream.listen((_) {
        if (_server == null) return;
        unawaited(() async {
          final prefs = await _readHostPrefsMap();
          _server?.broadcastHostPrefsChanged(prefs);
        }());
      });
      _hostWorkspacesSub =
          WorkspaceSyncBus.instance.hostWorkspacesStream.listen((_) {
        _server?.broadcastHostWorkspacesChanged();
      });
      _runtimeStreamSub =
          ref.read(managedRuntimeManagerProvider).stream.listen((_) {
        if (_server == null) return;
        _runtimeBroadcastDebounce?.cancel();
        _runtimeBroadcastDebounce = Timer(const Duration(milliseconds: 250), () {
          _server?.broadcastRuntimeChanged();
        });
      });
    }
    ref.onDispose(() {
      _runtimeBroadcastDebounce?.cancel();
      for (final t in _wsBroadcastDebounces.values) {
        t.cancel();
      }
      _wsBroadcastDebounces.clear();
      _exportInFlight.clear();
      _exportCache.clear();
      for (final tok in _hostAgentCancels.values) {
        tok.cancel('Host server shutting down');
      }
      _hostAgentCancels.clear();
      unawaited(_syncBusSub?.cancel());
      unawaited(_localStreamSub?.cancel());
      unawaited(_hostPrefsSub?.cancel());
      unawaited(_hostWorkspacesSub?.cancel());
      unawaited(_runtimeStreamSub?.cancel());
      unawaited(shutdownAll());
    });
    return LocalHostState(isSupported: supported);
  }

  Future<void> _loadSavedPrefs() async {
    final store = ref.read(appPrefsStoreProvider);
    var token = (await store.read(_tokenPrefKey))?.trim() ?? '';
    if (token.isEmpty) {
      token = 'antic_${AnticServer.generateToken(24)}';
      await store.write(_tokenPrefKey, token);
    }
    final trayRaw = await store.read(_trayPrefKey);
    final minimizeToTray = trayRaw == null ? true : trayRaw == 'true';
    final portRaw = int.tryParse((await store.read(_portPrefKey)) ?? '');
    final cfToken = (await store.read(_cfTokenPrefKey))?.trim() ?? '';
    final cfPublicUrl = (await store.read(_cfPublicUrlPrefKey))?.trim() ?? '';
    final cfHostname = (await store.read(_cfHostnamePrefKey))?.trim() ?? '';
    final certExists = await _cloudflaredCertFile().exists();
    if (!ref.mounted) return;
    state = state.copyWith(
      accessToken: token,
      minimizeToTrayOnClose: minimizeToTray,
      port: portRaw ?? 8420,
      customTunnelToken: cfToken,
      customPublicUrl: cfPublicUrl,
      customHostname: cfHostname,
      cloudflareLoggedIn: certExists,
    );
  }

  String get _userHomeDir =>
      Platform.environment['USERPROFILE'] ??
      Platform.environment['HOME'] ??
      Directory.current.path;

  File _cloudflaredCertFile() =>
      File(p.join(_userHomeDir, '.cloudflared', 'cert.pem'));

  Future<File> _anticTunnelConfigFile() async {
    final support = await getApplicationSupportDirectory();
    return File(p.join(support.path, 'cloudflared-antic.yml'));
  }

  Future<Directory> _serverDataDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'ANTIC', 'server-data'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> _webAssetsDir() async {
    // Use build/web if present alongside app, otherwise empty dir (API-only)
    final cwdWeb = Directory(p.join(Directory.current.path, 'dist', 'web'));
    if (await cwdWeb.exists()) return cwdWeb;
    final buildWeb = Directory(p.join(Directory.current.path, 'build', 'web'));
    if (await buildWeb.exists()) return buildWeb;
    return cwdWeb;
  }

  @override
  Future<void> startLocalServer({int? port}) async {
    if (!state.isSupported || state.serverRunning || state.serverStarting) {
      return;
    }
    final targetPort = port ?? state.port;
    state = state.copyWith(serverStarting: true, lastError: () => null);
    try {
      final store = ref.read(appPrefsStoreProvider);
      var token = state.accessToken;
      if (token.isEmpty) {
        token = 'antic_${AnticServer.generateToken(24)}';
        await store.write(_tokenPrefKey, token);
      }
      await store.write(_portPrefKey, '$targetPort');

      final dataDir = await _serverDataDir();
      final webDir = await _webAssetsDir();
      final docs = await getApplicationDocumentsDirectory();
      final env = AnticServer.loadEnv([
        p.join(docs.path, 'ANTIC', '.env'),
        p.join(Directory.current.path, '.env'),
      ]);
      Map<String, dynamic>? desktopOwner;
      try {
        final rawOwner = await store.read('antic_web_owner_auth_v1');
        if (rawOwner != null && rawOwner.trim().isNotEmpty) {
          final decoded = jsonDecode(rawOwner);
          if (decoded is Map<String, dynamic>) desktopOwner = decoded;
        }
      } catch (_) {}
      final srv = AnticServer(
        host: '0.0.0.0',
        port: targetPort,
        dataDir: dataDir,
        webDir: webDir,
        databaseUrl: (env['DATABASE_URL'] ?? '').trim(),
        accessToken: token,
        syncedOwnerRecord: desktopOwner,
        seedAdminName: (env['ANTIC_ADMIN_NAME'] ?? '').trim(),
        seedAdminEmail: (env['ANTIC_ADMIN_EMAIL'] ?? '').trim(),
        seedAdminPassword: (env['ANTIC_ADMIN_PASSWORD'] ?? '').trim(),
        ollamaHost: (env['OLLAMA_HOST'] ?? '').trim().isNotEmpty
            ? env['OLLAMA_HOST']!.trim()
            : 'http://127.0.0.1:11434',
        comfyUiHost: (env['COMFYUI_HOST'] ?? '').trim().isNotEmpty
            ? env['COMFYUI_HOST']!.trim()
            : 'http://127.0.0.1:8188',
        diffusersHost: (env['ANTIC_DIFFUSERS_HOST'] ?? '').trim().isNotEmpty
            ? env['ANTIC_DIFFUSERS_HOST']!.trim()
            : 'http://127.0.0.1:18420',
        corsOrigins: (env['ANTIC_CORS_ORIGINS'] ?? '')
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(growable: false),
        publicUrl: (env['ANTIC_PUBLIC_URL'] ?? '').trim(),
        googleClientId: (env['ANTIC_OAUTH_GOOGLE_CLIENT_ID'] ?? '').trim(),
        googleClientSecret:
            (env['ANTIC_OAUTH_GOOGLE_CLIENT_SECRET'] ?? '').trim(),
        githubClientId: (env['ANTIC_OAUTH_GITHUB_CLIENT_ID'] ?? '').trim(),
        githubClientSecret:
            (env['ANTIC_OAUTH_GITHUB_CLIENT_SECRET'] ?? '').trim(),
        oauthAllowedEmails: (env['ANTIC_OAUTH_ALLOWED_EMAILS'] ?? '')
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(growable: false),
        onListWorkspaces: () async {
          final page = await ref
              .read(workspaceServiceProvider)
              .fetchPage(limit: 200);
          return [
            for (final w in page.items)
              {
                'id': w.id,
                'name': w.name,
                'description': w.description,
                'deployment': w.deployment.name,
                'location': w.location,
                'createdAt': w.createdAt.toIso8601String(),
              },
          ];
        },
        onCreateWorkspace: ({required String name, String? description}) async {
          final ws = await WorkspaceSyncBus.instance.runHostSuppressed(
            () => ref.read(workspaceServiceProvider).create(
                  CreateWorkspaceRequest(
                    name: name,
                    deployment: DeploymentType.local,
                    description: description,
                  ),
                ),
          );
          WorkspaceSyncBus.instance.notifyRemoteHostWorkspacesApplied();
          return {
            'id': ws.id,
            'name': ws.name,
            'description': ws.description,
            'deployment': ws.deployment.name,
            'location': ws.location,
            'createdAt': ws.createdAt.toIso8601String(),
          };
        },
        onOpenWorkspaceFolder: (folderPath) async {
          final ws = await WorkspaceSyncBus.instance.runHostSuppressed(
            () => ref
                .read(workspaceServiceProvider)
                .openExistingLocalFolder(location: folderPath),
          );
          WorkspaceSyncBus.instance.notifyRemoteHostWorkspacesApplied();
          return {
            'id': ws.id,
            'name': ws.name,
            'description': ws.description,
            'deployment': ws.deployment.name,
            'location': ws.location,
            'createdAt': ws.createdAt.toIso8601String(),
          };
        },
        onImportWorkspaceBundle: ({
          required String name,
          String? description,
          required Map<String, dynamic> snapshot,
          Map<String, String> filesBase64 = const {},
        }) async {
          final ws = await WorkspaceSyncBus.instance.runHostSuppressed(
            () => ref.read(workspaceServiceProvider).create(
                  CreateWorkspaceRequest(
                    name: name,
                    deployment: DeploymentType.local,
                    description: description,
                  ),
                ),
          );
          final rewrittenFiles = <String, String>{};
          if (filesBase64.isNotEmpty && ws.location.trim().isNotEmpty) {
            final mediaDir = Directory(p.join(ws.location.trim(), 'media'));
            if (!await mediaDir.exists()) {
              await mediaDir.create(recursive: true);
            }
            for (final e in filesBase64.entries) {
              final safeName = e.key
                  .replaceAll('\\', '/')
                  .split('/')
                  .last
                  .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
              if (safeName.isEmpty) continue;
              try {
                final bytes = base64Decode(e.value);
                final dest = File(p.join(mediaDir.path, safeName));
                await dest.writeAsBytes(bytes, flush: true);
                rewrittenFiles[e.key] = dest.path;
              } catch (_) {}
            }
          }
          final rewritten = WorkspaceBundleHelper.rewriteSnapshotWorkspaceId(
            snapshot,
            ws.id,
            newWorkspaceName: ws.name,
            newWorkspaceDescription: ws.description,
            rewrittenFilePaths: rewrittenFiles,
          );
          final sync = WorkspaceSyncService(
            agentRepo: ref.read(agentRepositoryProvider),
            modelRepo: ref.read(modelRepositoryProvider),
            prefsStore: ref.read(appPrefsStoreProvider),
            speechRepo: ref.read(speechRepositoryProvider),
            workspaceRepo: ref.read(workspaceRepositoryProvider),
            usageRepo: ref.read(usageRepositoryProvider),
          );
          await sync.importSnapshot(ws.id, rewritten);
          WorkspaceSyncBus.instance.notifyRemoteHostWorkspacesApplied();
          return {
            'id': ws.id,
            'name': ws.name,
            'description': ws.description,
            'deployment': ws.deployment.name,
            'location': ws.location,
            'createdAt': ws.createdAt.toIso8601String(),
          };
        },
        onUpdateWorkspace: (
          id, {
          required String name,
          String? description,
        }) async {
          final existing =
              await ref.read(workspaceRepositoryProvider).findById(id);
          if (existing == null) return null;
          final updated = await WorkspaceSyncBus.instance.runHostSuppressed(
            () => ref.read(workspaceServiceProvider).update(
                  UpdateWorkspaceRequest(
                    id: id,
                    name: name,
                    description: description,
                  ),
                ),
          );
          WorkspaceSyncBus.instance.notifyRemoteHostWorkspacesApplied();
          return {
            'id': updated.id,
            'name': updated.name,
            'description': updated.description,
            'deployment': updated.deployment.name,
            'location': updated.location,
            'createdAt': updated.createdAt.toIso8601String(),
          };
        },
        onDeleteWorkspace: (id, {bool deleteLocalFiles = false}) async {
          final existing =
              await ref.read(workspaceRepositoryProvider).findById(id);
          if (existing == null) return false;
          await WorkspaceSyncBus.instance.runHostSuppressed(
            () => ref
                .read(workspaceServiceProvider)
                .delete(id, deleteLocalFiles: deleteLocalFiles),
          );
          WorkspaceSyncBus.instance.notifyRemoteHostWorkspacesApplied();
          return true;
        },
        onGetHostPrefs: _readHostPrefsMap,
        onSaveHostPrefs: (incoming) async {
          final appStore = ref.read(appPrefsStoreProvider);
          await WorkspaceSyncBus.instance.runHostSuppressed(() async {
            for (final e in incoming.entries) {
              if (_syncedHostPrefKeys.contains(e.key)) {
                await appStore.write(e.key, e.value);
              }
            }
          });
          WorkspaceSyncBus.instance.notifyRemoteHostPrefsApplied();
          return _readHostPrefsMap();
        },
        onGetWorkspaceAgents: (wsId) async {
          final repo = ref.read(agentRepositoryProvider);
          final agents = await repo.listByWorkspace(wsId);
          final rels = await repo.listRelationships(wsId);
          return {
            'agents': [
              for (final a in agents)
                {
                  'id': a.id,
                  'workspaceId': a.workspaceId,
                  'parentId': a.parentId,
                  'name': a.name,
                  'description': a.description,
                  'iconKey': a.iconKey,
                  'type': a.type.name,
                  'status': a.status.name,
                  'createdAt': a.createdAt.toIso8601String(),
                  'updatedAt': a.updatedAt.toIso8601String(),
                  'posX': a.posX,
                  'posY': a.posY,
                  'isSample': a.isSample,
                },
            ],
            'relationships': [
              for (final r in rels)
                {
                  'id': r.id,
                  'workspaceId': r.workspaceId,
                  'sourceAgentId': r.sourceAgentId,
                  'targetAgentId': r.targetAgentId,
                  'type': r.type.name,
                  'label': r.label,
                  'isSample': r.isSample,
                },
            ],
          };
        },
        onSaveWorkspaceAgents: (wsId, payload) async {
          final repo = ref.read(agentRepositoryProvider);
          final rawAgents = payload['agents'];
          if (rawAgents is List) {
            final now = DateTime.now().toUtc();
            for (final raw in rawAgents) {
              if (raw is! Map) continue;
              final id = raw['id']?.toString() ?? '';
              final name = raw['name']?.toString() ?? '';
              if (id.isEmpty || name.isEmpty) continue;
              await repo.saveAgent(
                AgentEntity(
                  id: id,
                  workspaceId: wsId,
                  parentId: raw['parentId']?.toString(),
                  name: name,
                  description: raw['description']?.toString(),
                  iconKey: raw['iconKey']?.toString() ?? 'sparkles',
                  type: AgentType.values.firstWhere(
                    (e) => e.name == raw['type'],
                    orElse: () => AgentType.specialized,
                  ),
                  status: AgentStatus.values.firstWhere(
                    (e) => e.name == raw['status'],
                    orElse: () => AgentStatus.idle,
                  ),
                  createdAt:
                      DateTime.tryParse(raw['createdAt']?.toString() ?? '') ??
                      now,
                  updatedAt:
                      DateTime.tryParse(raw['updatedAt']?.toString() ?? '') ??
                      now,
                  posX: (raw['posX'] as num?)?.toDouble(),
                  posY: (raw['posY'] as num?)?.toDouble(),
                  isSample: raw['isSample'] == true,
                ),
              );
            }
          }
          final rawRels = payload['relationships'];
          if (rawRels is List) {
            for (final raw in rawRels) {
              if (raw is! Map) continue;
              final id = raw['id']?.toString() ?? '';
              final src = raw['sourceAgentId']?.toString() ?? '';
              final tgt = raw['targetAgentId']?.toString() ?? '';
              if (id.isEmpty || src.isEmpty || tgt.isEmpty) continue;
              await repo.saveRelationship(
                AgentRelationship(
                  id: id,
                  workspaceId: wsId,
                  sourceAgentId: src,
                  targetAgentId: tgt,
                  type: RelationshipType.values.firstWhere(
                    (e) => e.name == raw['type'],
                    orElse: () => RelationshipType.delegation,
                  ),
                  label: raw['label']?.toString(),
                  isSample: raw['isSample'] == true,
                ),
              );
            }
          }
          WorkspaceSyncBus.instance.notifyRemoteApplied(wsId);
        },
        onExportWorkspaceSync: (wsId) {
          final cached = _exportCache[wsId];
          if (cached != null &&
              DateTime.now().difference(cached.at).inMilliseconds < 300) {
            return Future.value(cached.data);
          }
          final existing = _exportInFlight[wsId];
          if (existing != null) return existing;
          final fut = () async {
            final sync = WorkspaceSyncService(
              agentRepo: ref.read(agentRepositoryProvider),
              modelRepo: ref.read(modelRepositoryProvider),
              prefsStore: ref.read(appPrefsStoreProvider),
              speechRepo: ref.read(speechRepositoryProvider),
              workspaceRepo: ref.read(workspaceRepositoryProvider),
              usageRepo: ref.read(usageRepositoryProvider),
            );
            final data = await sync.exportSnapshot(wsId);
            _exportCache[wsId] = (at: DateTime.now(), data: data);
            return data;
          }();
          _exportInFlight[wsId] = fut;
          fut.whenComplete(() {
            if (_exportInFlight[wsId] == fut) {
              _exportInFlight.remove(wsId);
            }
          });
          return fut;
        },
        onImportWorkspaceSync: (wsId, snapshot) async {
          _exportCache.remove(wsId);
          final sync = WorkspaceSyncService(
            agentRepo: ref.read(agentRepositoryProvider),
            modelRepo: ref.read(modelRepositoryProvider),
            prefsStore: ref.read(appPrefsStoreProvider),
            speechRepo: ref.read(speechRepositoryProvider),
            workspaceRepo: ref.read(workspaceRepositoryProvider),
            usageRepo: ref.read(usageRepositoryProvider),
          );
          await sync.importSnapshot(wsId, snapshot);
        },
        onEnsureDiffusersRuntime: (wsId) async {
          final mgr = ref.read(managedRuntimeManagerProvider);
          if (!mgr.state.status.isInstalled) {
            await mgr.installOrReuse();
          }
          await mgr.start();
          String mediaDirPath = p.join(dataDir.path, 'media');
          if (wsId.isNotEmpty) {
            final ws = await ref
                .read(workspaceRepositoryProvider)
                .findById(wsId);
            if (ws != null &&
                ws.deployment == DeploymentType.local &&
                ws.location.trim().isNotEmpty) {
              mediaDirPath = p.join(ws.location.trim(), 'media');
            }
          }
          final dir = Directory(mediaDirPath);
          if (!await dir.exists()) await dir.create(recursive: true);
          return {
            'endpointUrl': mgr.state.activeEndpointUrl,
            'mediaDir': dir.path,
          };
        },
        onGetRuntimeStatus: () async {
          final mgr = ref.read(managedRuntimeManagerProvider);
          if (mgr.state.hardwareProfile == null) {
            await mgr.initialize();
          }
          return _serializeRuntimeState(mgr.state);
        },
        onRunRuntimeAction: (action, params) async {
          final mgr = ref.read(managedRuntimeManagerProvider);
          switch (action) {
            case 'install':
              await mgr.installOrReuse();
              if (mgr.state.status.isInstalled) {
                await mgr.start();
              }
              break;
            case 'start':
              await mgr.start();
              break;
            case 'stop':
              await mgr.stop();
              break;
            case 'update':
              await mgr.update();
              break;
            case 'repair':
              await mgr.repair();
              break;
            case 'uninstall':
              await mgr.uninstall();
              break;
            case 'refresh':
              await mgr.initialize();
              break;
            case 'check_updates':
              await mgr.checkForUpdates(applyIfAutoUpdate: false);
              break;
            case 'set_version_prefs':
              final rawPrefs = params['preferences'] is Map
                  ? Map<String, dynamic>.from(params['preferences'] as Map)
                  : (Map<String, dynamic>.from(params)..remove('action'));
              await mgr.setVersionPreferences(
                mgr.state.versionPreferences.mergeJson(rawPrefs),
              );
              break;
            case 'upgrade_packages':
              final rawPrefs = params['preferences'] is Map
                  ? Map<String, dynamic>.from(params['preferences'] as Map)
                  : (Map<String, dynamic>.from(params)..remove('action'));
              final prefs = rawPrefs.isNotEmpty
                  ? mgr.state.versionPreferences.mergeJson(rawPrefs)
                  : null;
              await mgr.upgradePackages(preferences: prefs);
              break;
            case 'set_hardware_scale':
              final rawScale = params['hardwareScale'] is Map
                  ? Map<String, dynamic>.from(params['hardwareScale'] as Map)
                  : (Map<String, dynamic>.from(params)..remove('action'));
              await mgr.setHardwareScale(
                mgr.state.hardwareScale.mergeJson(rawScale),
              );
              break;
            case 'connect_remote':
              final url = params['url']?.toString().trim() ?? '';
              final apiKey =
                  (params['apiKey'] ?? params['api_key'])?.toString().trim() ??
                      '';
              await mgr.connectRemoteGpuWorker(url: url, apiKey: apiKey);
              break;
            case 'disconnect_remote':
              await mgr.disconnectRemoteGpuWorker();
              break;
            default:
              throw Exception('Unsupported runtime action: "$action".');
          }
          _server?.broadcastRuntimeChanged();
          return _serializeRuntimeState(mgr.state);
        },
        onGetRuntimeSuite: () async {
          final prov = ref.read(hostRuntimeProvisionerProvider);
          final snap = await prov.refreshAll();
          return snap.toJson();
        },
        onRunRuntimeSuiteAction: (component, action, params) async {
          final prov = ref.read(hostRuntimeProvisionerProvider);
          if (action == 'refresh_all' ||
              (action == 'refresh' && component.isEmpty)) {
            final snap = await prov.refreshAll();
            return snap.toJson();
          }
          final kind = HostRuntimeKind.tryFromWire(component);
          if (kind == null) {
            throw Exception('Unknown runtime component: "$component".');
          }
          if (kind == HostRuntimeKind.diffusers) {
            final mgr = ref.read(managedRuntimeManagerProvider);
            switch (action) {
              case 'install':
              case 'repair':
                await mgr.installOrReuse(forceReinstall: action == 'repair');
                if (params['autoStart'] != false && mgr.state.status.isInstalled) {
                  await mgr.start();
                }
                break;
              case 'start':
                await mgr.start();
                break;
              case 'stop':
                await mgr.stop();
                break;
              case 'uninstall':
                await mgr.uninstall();
                break;
              case 'refresh':
                await mgr.initialize();
                break;
            }
            await prov.refresh(kind);
          } else {
            switch (action) {
              case 'install':
              case 'repair':
                await prov.install(
                  kind,
                  autoStart: params['autoStart'] != false,
                );
                break;
              case 'start':
                await prov.start(kind);
                break;
              case 'stop':
                await prov.stop(kind);
                break;
              case 'uninstall':
                final speechSpec = SpeechCatalog.recommendedLocalModels
                    .where((m) => m.runtimeComponentWire == kind.wireName)
                    .firstOrNull;
                if (speechSpec != null) {
                  final excludeWs = params['workspaceId']?.toString().trim();
                  final otherUsers = await ref
                      .read(speechRepositoryProvider)
                      .listWorkspaceIdsUsingKind(
                        speechSpec.providerKind,
                        excludeWorkspaceId: (excludeWs != null &&
                                excludeWs.isNotEmpty)
                            ? excludeWs
                            : null,
                      );
                  if (otherUsers.isNotEmpty) {
                    break;
                  }
                }
                await prov.uninstall(
                  kind,
                  includeSystem: params['includeSystem'] == true,
                );
                break;
              case 'refresh':
              case 'status':
                await prov.refresh(kind);
                break;
              default:
                throw Exception('Unsupported runtime suite action: "$action".');
            }
          }
          _server?.broadcastRuntimeChanged();
          return prov.snapshot.toJson();
        },
        onWorkspaceStreamDelta: (wsId, payload) {
          final snap = LiveAgentStreamSnapshot.tryFromJson(payload);
          if (snap != null) {
            WorkspaceSyncBus.instance.notifyRemoteStreamDelta(snap);
          }
        },
        onExecutePlaygroundTurn: (wsId, payload) =>
            _handleHostPlaygroundTurn(wsId, payload),
        onExecuteAgentTurn: (wsId, payload) =>
            _handleHostAgentTurn(wsId, payload),
        onCancelHostExecution: (wsId, payload) =>
            _handleCancelHostExecution(wsId, payload),
        onUsageApi: ({
          workspaceId,
          required method,
          required subPath,
          required query,
          body,
        }) =>
            _handleHostUsageApi(
              workspaceId: workspaceId,
              method: method,
              subPath: subPath,
              query: query,
              body: body,
            ),
      );
      await srv.start();
      _server = srv;
      if (!ref.mounted) return;
      state = state.copyWith(
        serverRunning: true,
        serverStarting: false,
        port: srv.boundPort,
        localUrl: 'http://127.0.0.1:${srv.boundPort}',
        accessToken: token,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        serverStarting: false,
        lastError: () => 'Failed to start local server: $e',
      );
    }
  }

  @override
  Future<void> stopLocalServer() async {
    await stopCloudflareTunnel();
    final srv = _server;
    _server = null;
    await srv?.stop();
    if (!ref.mounted) return;
    state = state.copyWith(
      serverRunning: false,
      serverStarting: false,
      localUrl: '',
    );
  }

  Future<String> _ensureCloudflaredBinary() async {
    final prov = ref.read(hostRuntimeProvisionerProvider);
    final existing = await prov.resolvedBinaryPath(HostRuntimeKind.cloudflared);
    if (existing != null && existing.isNotEmpty) return existing;

    state = state.copyWith(
      tunnelStatus: 'Downloading cloudflared binary (~40 MB, one-time)…',
    );
    final installed = await prov.install(
      HostRuntimeKind.cloudflared,
      autoStart: false,
    );
    if (installed.binaryPath.isEmpty) {
      throw Exception('Failed to install cloudflared binary.');
    }
    return installed.binaryPath;
  }

  @override
  Future<void> startCloudflareTunnel() async {
    if (!state.isSupported || state.tunnelRunning || state.tunnelStarting) {
      return;
    }
    state = state.copyWith(
      tunnelStarting: true,
      tunnelStatus: 'Starting local ANTIC server…',
      lastError: () => null,
    );
    try {
      if (!state.serverRunning) {
        await startLocalServer();
        if (!state.serverRunning) {
          state = state.copyWith(tunnelStarting: false, tunnelStatus: '');
          return;
        }
      }

      final bin = await _ensureCloudflaredBinary();
      await _killStaleTunnelPid();
      state = state.copyWith(tunnelStatus: 'Opening Cloudflare HTTPS tunnel…');

      final env = AnticServer.loadEnv([
        '${Directory.current.path}${Platform.pathSeparator}.env',
      ]);
      final namedToken = state.customTunnelToken.trim().isNotEmpty
          ? state.customTunnelToken.trim()
          : (env['CLOUDFLARE_TUNNEL_TOKEN'] ?? '').trim();
      final configuredPublicUrl = state.customPublicUrl.trim().isNotEmpty
          ? state.customPublicUrl.trim()
          : (env['ANTIC_PUBLIC_URL'] ?? '').trim();
      final cfgFile = await _anticTunnelConfigFile();
      final useLocalNamedConfig = namedToken.isEmpty &&
          state.customHostname.trim().isNotEmpty &&
          await cfgFile.exists();
      // Ensure existing cloudflared-antic.yml configs include streaming-safe
      // originRequest timeouts (and auto-heal any legacy `$1` corruption) so
      // long LLM streams never drop mid-generation.
      if (useLocalNamedConfig) {
        try {
          final existingYml = await cfgFile.readAsString();
          var upgraded = existingYml;
          // Auto-heal any prior literal `$1` corruption on the service line.
          if (upgraded.contains(r'$1')) {
            upgraded = upgraded.replaceFirstMapped(
              RegExp(r'([ \t]*)\$1[ \t]*originRequest:'),
              (m) =>
                  '${m[1]}service: http://127.0.0.1:${state.port}\n'
                  '${m[1]}originRequest:',
            );
          }
          if (!upgraded.contains('originRequest:')) {
            upgraded = upgraded.replaceFirstMapped(
              RegExp(r'(service:\s*http://127\.0\.0\.1:\d+\r?\n)'),
              (m) =>
                  '${m[1]}    originRequest:\n'
                  '      connectTimeout: 30s\n'
                  '      keepAliveTimeout: 5m\n'
                  '      tcpKeepAlive: 30s\n'
                  '      noHappyEyeballs: true\n',
            );
          }
          if (upgraded != existingYml) {
            await cfgFile.writeAsString(upgraded);
          }
        } catch (_) {}
      }
      final isPermanent = namedToken.isNotEmpty || useLocalNamedConfig;

      final args = namedToken.isNotEmpty
          ? [
              'tunnel',
              '--protocol',
              'http2',
              '--no-autoupdate',
              'run',
              '--token',
              namedToken,
            ]
          : useLocalNamedConfig
          ? [
              'tunnel',
              '--protocol',
              'http2',
              '--no-autoupdate',
              '--config',
              cfgFile.path,
              'run',
              _cfNamedTunnelName,
            ]
          : [
              'tunnel',
              '--protocol',
              'http2',
              '--no-autoupdate',
              '--url',
              'http://127.0.0.1:${state.port}',
            ];

      final proc = await Process.start(bin, args, runInShell: false);
      _tunnelProc = proc;
      await _writeTunnelPid(proc.pid);

      final urlCompleter = Completer<String>();
      final registeredCompleter = Completer<void>();
      final recentStderr = <String>[];
      final urlRegex = RegExp(r'https://[a-zA-Z0-9-]+\.trycloudflare\.com');
      final registeredRegex = RegExp(
        r'Registered tunnel connection',
        caseSensitive: false,
      );

      void scanLine(String line) {
        final t = line.trim();
        if (t.isNotEmpty) {
          recentStderr.add(t);
          if (recentStderr.length > 8) recentStderr.removeAt(0);
        }
        if (registeredRegex.hasMatch(line) && !registeredCompleter.isCompleted) {
          registeredCompleter.complete();
        }
        if (isPermanent) {
          if (registeredRegex.hasMatch(line) && !urlCompleter.isCompleted) {
            final resolvedUrl = configuredPublicUrl.isNotEmpty
                ? configuredPublicUrl
                : (state.customHostname.trim().isNotEmpty
                      ? 'https://${state.customHostname.trim()}'
                      : 'Named Cloudflare Tunnel (connected)');
            urlCompleter.complete(resolvedUrl);
          }
          return;
        }
        final match = urlRegex.firstMatch(line);
        if (match != null && !urlCompleter.isCompleted) {
          urlCompleter.complete(match.group(0)!);
        }
      }

      proc.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(scanLine);
      proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(scanLine);

      unawaited(
        proc.exitCode.then((code) {
          if (!urlCompleter.isCompleted) {
            final detail = recentStderr.isEmpty
                ? 'cloudflared exited with code $code.'
                : recentStderr.last;
            urlCompleter.completeError(
              Exception('cloudflared exited early (code $code): $detail'),
            );
          }
          if (_tunnelProc == proc) _tunnelProc = null;
          if (ref.mounted) {
            state = state.copyWith(
              tunnelRunning: false,
              tunnelStarting: false,
              publicUrl: '',
              tunnelStatus: '',
            );
          }
        }),
      );

      final publicUrl = await urlCompleter.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () => throw TimeoutException(
          'Timed out waiting for Cloudflare Tunnel public URL.',
        ),
      );

      // Wait briefly for Cloudflare edge registration, without killing the tunnel
      // if local ISP DNS is slow to propagate (Windows negative-caches NXDOMAIN).
      if (!registeredCompleter.isCompleted) {
        if (ref.mounted) {
          state = state.copyWith(
            publicUrl: publicUrl,
            tunnelStatus: 'Registering Cloudflare edge connection…',
          );
        }
        try {
          await registeredCompleter.future.timeout(const Duration(seconds: 20));
        } catch (_) {}
      }

      if (!ref.mounted) return;
      state = state.copyWith(
        tunnelRunning: true,
        tunnelStarting: false,
        publicUrl: publicUrl,
        tunnelStatus: isPermanent
            ? 'Exposed via permanent Cloudflare Named Tunnel'
            : 'Tunnel registered — verifying public DNS (may take ~1 min)…',
      );

      if (publicUrl.startsWith('https://')) {
        unawaited(_verifyTunnelDnsBackground(proc, publicUrl, isPermanent));
      }
    } catch (e) {
      await stopCloudflareTunnel();
      if (!ref.mounted) return;
      state = state.copyWith(
        tunnelStarting: false,
        tunnelStatus: '',
        lastError: () => 'Tunnel failed: $e',
      );
    }
  }

  Future<File> _tunnelPidFile() async {
    final support = await getApplicationSupportDirectory();
    return File(p.join(support.path, 'cloudflared.pid'));
  }

  Future<void> _writeTunnelPid(int pid) async {
    try {
      final f = await _tunnelPidFile();
      await f.writeAsString('$pid');
    } catch (_) {}
  }

  Future<void> _killStaleTunnelPid() async {
    try {
      final f = await _tunnelPidFile();
      if (!await f.exists()) return;
      final pid = int.tryParse((await f.readAsString()).trim());
      if (pid != null && pid > 0) {
        Process.killPid(pid, ProcessSignal.sigterm);
        if (Platform.isWindows) {
          await Process.run('taskkill', ['/F', '/PID', '$pid']);
        }
      }
      await f.delete();
    } catch (_) {}
  }

  /// Verifies tunnel DNS via Cloudflare DNS-over-HTTPS (1.1.1.1) in the
  /// background so Windows' local DNS resolver does NOT negative-cache NXDOMAIN,
  /// and never kills a registered tunnel while DNS is propagating.
  Future<void> _verifyTunnelDnsBackground(
    Process proc,
    String publicUrl,
    bool isNamed,
  ) async {
    final host = Uri.tryParse(publicUrl)?.host ?? '';
    if (host.isEmpty) return;
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
      ),
    );
    final deadline = DateTime.now().add(const Duration(minutes: 6));
    while (DateTime.now().isBefore(deadline)) {
      if (_tunnelProc != proc || !ref.mounted) return;
      try {
        final doh = await dio.get<Map<String, dynamic>>(
          'https://1.1.1.1/dns-query',
          queryParameters: {'name': host, 'type': 'A'},
          options: Options(headers: {'Accept': 'application/dns-json'}),
        );
        final answers = doh.data?['Answer'];
        if (answers is List && answers.isNotEmpty) {
          if (_tunnelProc == proc && ref.mounted) {
            state = state.copyWith(
              tunnelStatus: isNamed
                  ? 'Exposed via permanent Cloudflare Named Tunnel (DNS live)'
                  : 'Exposed securely via Cloudflare HTTPS Tunnel (DNS live)',
            );
          }
          return;
        }
      } catch (_) {}
      await Future<void>.delayed(const Duration(seconds: 5));
    }
  }

  @override
  Future<void> stopCloudflareTunnel() async {
    final proc = _tunnelProc;
    _tunnelProc = null;
    if (proc != null) {
      proc.kill(ProcessSignal.sigterm);
      if (Platform.isWindows) {
        try {
          await Process.run('taskkill', ['/F', '/PID', '${proc.pid}']);
        } catch (_) {}
      }
    }
    await _killStaleTunnelPid();
    if (!ref.mounted) return;
    state = state.copyWith(
      tunnelRunning: false,
      tunnelStarting: false,
      publicUrl: '',
      tunnelStatus: '',
    );
  }

  @override
  Future<void> rotateAccessToken() async {
    final nextToken = 'antic_${AnticServer.generateToken(24)}';
    await ref.read(appPrefsStoreProvider).write(_tokenPrefKey, nextToken);
    final wasRunning = state.serverRunning;
    final wasTunnel = state.tunnelRunning;
    state = state.copyWith(accessToken: nextToken);
    if (wasRunning) {
      await stopLocalServer();
      await startLocalServer();
      if (wasTunnel) await startCloudflareTunnel();
    }
  }

  @override
  Future<void> setMinimizeToTray(bool enabled) async {
    await ref.read(appPrefsStoreProvider).write(_trayPrefKey, '$enabled');
    state = state.copyWith(minimizeToTrayOnClose: enabled);
  }

  @override
  Future<void> savePermanentTunnelConfig({
    required String tunnelToken,
    required String publicUrl,
  }) async {
    final cleanTok = tunnelToken.trim();
    var cleanUrl = publicUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (cleanUrl.isNotEmpty &&
        !cleanUrl.startsWith('http://') &&
        !cleanUrl.startsWith('https://')) {
      cleanUrl = 'https://$cleanUrl';
    }
    final store = ref.read(appPrefsStoreProvider);
    await store.write(_cfTokenPrefKey, cleanTok);
    await store.write(_cfPublicUrlPrefKey, cleanUrl);
    if (!ref.mounted) return;
    final wasTunnel = state.tunnelRunning;
    state = state.copyWith(
      customTunnelToken: cleanTok,
      customPublicUrl: cleanUrl,
      lastError: () => null,
    );
    if (wasTunnel) {
      await stopCloudflareTunnel();
      await startCloudflareTunnel();
    }
  }

  @override
  Future<void> clearPermanentTunnelConfig() async {
    final store = ref.read(appPrefsStoreProvider);
    await store.write(_cfTokenPrefKey, '');
    await store.write(_cfPublicUrlPrefKey, '');
    await store.write(_cfHostnamePrefKey, '');
    try {
      final cfg = await _anticTunnelConfigFile();
      if (await cfg.exists()) await cfg.delete();
    } catch (_) {}
    if (!ref.mounted) return;
    final wasTunnel = state.tunnelRunning;
    state = state.copyWith(
      customTunnelToken: '',
      customPublicUrl: '',
      customHostname: '',
      lastError: () => null,
    );
    if (wasTunnel) {
      await stopCloudflareTunnel();
    }
  }

  @override
  Future<void> loginCloudflareAccount() async {
    if (!state.isSupported || state.cloudflareSetupBusy) return;
    state = state.copyWith(
      cloudflareSetupBusy: true,
      tunnelStatus: 'Opening browser to authorize your Cloudflare account…',
      lastError: () => null,
    );
    try {
      final bin = await _ensureCloudflaredBinary();
      final res = await Process.run(
        bin,
        ['tunnel', '--no-autoupdate', 'login'],
        runInShell: false,
      );
      final ok = res.exitCode == 0 && await _cloudflaredCertFile().exists();
      if (!ref.mounted) return;
      if (ok) {
        state = state.copyWith(
          cloudflareLoggedIn: true,
          cloudflareSetupBusy: false,
          tunnelStatus:
              'Cloudflare account authorized. Enter your domain/subdomain below to create a permanent URL.',
        );
      } else {
        state = state.copyWith(
          cloudflareSetupBusy: false,
          tunnelStatus: '',
          lastError: () =>
              'Cloudflare authorization did not complete: ${res.stderr}'.trim(),
        );
      }
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        cloudflareSetupBusy: false,
        tunnelStatus: '',
        lastError: () => 'Cloudflare login failed: $e',
      );
    }
  }

  @override
  Future<void> setupNamedTunnelForHostname(String hostname) async {
    if (!state.isSupported || state.cloudflareSetupBusy) return;
    final cleanHost = hostname
        .trim()
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceFirst(RegExp(r'/.*$'), '');
    if (cleanHost.isEmpty || !cleanHost.contains('.')) {
      state = state.copyWith(
        lastError: () =>
            'Enter a valid subdomain (e.g. antic.yourdomain.com).',
      );
      return;
    }
    // Safety guard: never allow binding the bare apex domain (e.g. example.com)
    // so the user's main website DNS record can never be touched.
    if (cleanHost.split('.').where((s) => s.isNotEmpty).length < 3) {
      state = state.copyWith(
        lastError: () =>
            'Use a dedicated subdomain (e.g. antic.$cleanHost), not your root domain ($cleanHost), so your main site is never affected.',
      );
      return;
    }
    state = state.copyWith(
      cloudflareSetupBusy: true,
      tunnelStatus: 'Creating permanent Cloudflare Tunnel for $cleanHost…',
      lastError: () => null,
    );
    try {
      final bin = await _ensureCloudflaredBinary();
      if (!await _cloudflaredCertFile().exists()) {
        throw Exception('Authorize your Cloudflare account first.');
      }

      // 1. Create named tunnel (idempotent — ignore "already exists")
      final createRes = await Process.run(
        bin,
        ['tunnel', '--no-autoupdate', 'create', _cfNamedTunnelName],
        runInShell: false,
      );
      final createOut = '${createRes.stdout}\n${createRes.stderr}';
      if (createRes.exitCode != 0 &&
          !createOut.toLowerCase().contains('already exists')) {
        throw Exception('Could not create tunnel: ${createOut.trim()}');
      }

      // 2. Look up tunnel ID & credentials JSON in ~/.cloudflared
      final listRes = await Process.run(
        bin,
        ['tunnel', '--no-autoupdate', 'list', '--output', 'json'],
        runInShell: false,
      );
      String tunnelId = '';
      if (listRes.exitCode == 0) {
        final decoded = jsonDecode(listRes.stdout.toString());
        if (decoded is List) {
          for (final item in decoded.whereType<Map>()) {
            if (item['name']?.toString() == _cfNamedTunnelName) {
              tunnelId = item['id']?.toString() ?? '';
              break;
            }
          }
        }
      }
      if (tunnelId.isEmpty) {
        throw Exception('Could not locate tunnel ID for $_cfNamedTunnelName.');
      }

      // 3. Route DNS CNAME for cleanHost -> tunnel (never --overwrite-dns so
      //    existing live site DNS records are never clobbered).
      final dnsRes = await Process.run(
        bin,
        [
          'tunnel',
          '--no-autoupdate',
          'route',
          'dns',
          _cfNamedTunnelName,
          cleanHost,
        ],
        runInShell: false,
      );
      if (dnsRes.exitCode != 0) {
        throw Exception(
          'DNS routing failed for $cleanHost: ${dnsRes.stderr}'.trim(),
        );
      }

      // 4. Write ANTIC-managed cloudflared config file
      final credsPath = p.join(_userHomeDir, '.cloudflared', '$tunnelId.json');
      final cfgFile = await _anticTunnelConfigFile();
      await cfgFile.writeAsString(
        'tunnel: $tunnelId\n'
        'credentials-file: $credsPath\n'
        'ingress:\n'
        '  - hostname: $cleanHost\n'
        '    service: http://127.0.0.1:${state.port}\n'
        '    originRequest:\n'
        '      connectTimeout: 30s\n'
        '      keepAliveTimeout: 5m\n'
        '      tcpKeepAlive: 30s\n'
        '      noHappyEyeballs: true\n'
        '  - service: http_status:404\n',
      );

      final store = ref.read(appPrefsStoreProvider);
      final publicUrl = 'https://$cleanHost';
      await store.write(_cfHostnamePrefKey, cleanHost);
      await store.write(_cfPublicUrlPrefKey, publicUrl);
      await store.write(_cfTokenPrefKey, '');

      if (!ref.mounted) return;
      state = state.copyWith(
        cloudflareSetupBusy: false,
        customHostname: cleanHost,
        customPublicUrl: publicUrl,
        customTunnelToken: '',
        tunnelStatus: 'Permanent tunnel configured for $publicUrl — starting…',
      );

      if (state.tunnelRunning) {
        await stopCloudflareTunnel();
      }
      await startCloudflareTunnel();
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        cloudflareSetupBusy: false,
        tunnelStatus: '',
        lastError: () => 'Permanent tunnel setup failed: $e',
      );
    }
  }

  Future<Map<String, dynamic>> _handleHostPlaygroundTurn(
    String wsId,
    Map<String, dynamic> payload,
  ) async {
    final prompt = (payload['prompt']?.toString() ?? '').trim();
    final modelId = (payload['modelId']?.toString() ?? '').trim();
    if (prompt.isEmpty) {
      throw Exception('Field "prompt" is required.');
    }
    final hubCtrl = ref.read(modelHubControllerProvider(wsId).notifier);
    var hub = ref.read(modelHubControllerProvider(wsId));
    if (hub.models.isEmpty) {
      await hubCtrl.refresh();
      hub = ref.read(modelHubControllerProvider(wsId));
    }
    final model = modelId.isNotEmpty
        ? (hub.models.where((m) => m.id == modelId).firstOrNull ??
              hub.models.firstOrNull)
        : hub.models.firstOrNull;
    if (model == null) {
      throw Exception('No registered model found in workspace "$wsId".');
    }
    final modeRaw = (payload['mode']?.toString() ?? 'agentic').trim();
    final mode = (modeRaw == 'rawModel' || modeRaw == 'raw_model')
        ? PlaygroundMode.rawModel
        : PlaygroundMode.agentic;
    final systemPrompt = payload['systemPrompt']?.toString() ?? '';
    final temperature = (payload['temperature'] as num?)?.toDouble() ?? 0.6;
    final topP = (payload['topP'] as num?)?.toDouble() ?? 0.95;
    final maxTokens = (payload['maxTokens'] as num?)?.toInt() ?? 2048;
    final reasoningEffort = payload['reasoningEffort']?.toString() ?? '';
    final userName = payload['userName']?.toString();
    var convId = (payload['conversationId']?.toString() ?? '').trim();
    if (convId.isEmpty) {
      convId = await hubCtrl.createPlaygroundConversation(
        modelId: model.id,
        title: 'New Chat',
        systemPrompt: systemPrompt,
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        reasoningEffort: reasoningEffort,
        mode: mode,
      );
    }
    final ws = await ref.read(workspaceRepositoryProvider).findById(wsId);
    unawaited(
      hubCtrl.sendPlaygroundPrompt(
        model: model,
        prompt: prompt,
        systemPrompt: systemPrompt,
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        reasoningEffort: reasoningEffort,
        mode: mode,
        workspaceRootPath: ws?.location,
        userName: userName,
        workspaceName: ws?.name,
        conversationIdOverride: convId,
      ),
    );
    return {'conversationId': convId, 'mode': mode.name};
  }

  Future<Map<String, dynamic>> _handleHostAgentTurn(
    String wsId,
    Map<String, dynamic> payload,
  ) async {
    final agentId = (payload['agentId']?.toString() ?? '').trim();
    final prompt = (payload['prompt']?.toString() ?? '').trim();
    if (agentId.isEmpty || prompt.isEmpty) {
      throw Exception('Fields "agentId" and "prompt" are required.');
    }
    final agentRepo = ref.read(agentRepositoryProvider);
    final targetAgent = await agentRepo.findById(agentId);
    if (targetAgent == null) {
      throw Exception('Agent "$agentId" not found.');
    }
    var convId = (payload['conversationId']?.toString() ?? '').trim();
    if (convId.isEmpty) {
      convId = _uuid.v4();
      await agentRepo.saveConversation(
        AgentConversation(
          id: convId,
          agentId: targetAgent.id,
          title: 'New Chat',
          channel: ConversationChannel.human,
          updatedAt: DateTime.now(),
        ),
      );
    }
    await agentRepo.addMessage(
      AgentMessage(
        id: _uuid.v4(),
        conversationId: convId,
        role: 'user',
        content: prompt,
        createdAt: DateTime.now(),
      ),
    );
    final userName = (payload['userName']?.toString() ?? '').trim().isNotEmpty
        ? payload['userName'].toString().trim()
        : ref.read(appPrefsProvider).displayName;

    unawaited(
      _executeHostAgentTurnInBackground(
        wsId: wsId,
        targetAgent: targetAgent,
        convId: convId,
        prompt: prompt,
        userName: userName,
      ),
    );
    return {'conversationId': convId, 'agentId': targetAgent.id};
  }

  Future<void> _executeHostAgentTurnInBackground({
    required String wsId,
    required AgentEntity targetAgent,
    required String convId,
    required String prompt,
    required String userName,
  }) async {
    final agentRepo = ref.read(agentRepositoryProvider);
    final modelRepo = ref.read(modelRepositoryProvider);
    final speechRepo = ref.read(speechRepositoryProvider);
    final wsRepo = ref.read(workspaceRepositoryProvider);
    final prefsStore = ref.read(appPrefsStoreProvider);
    final triggerStore = ref.read(agentTriggerStoreProvider);
    final runtimeManager = ref.read(managedRuntimeManagerProvider);
    final gateway = ref.read(modelProviderGatewayProvider);
    final modelAcq = ref.read(modelAcquisitionServiceProvider);
    final retrievalService = ref.read(conversationRetrievalServiceProvider);
    final workspaceService = ref.read(workspaceServiceProvider);
    final hostPanelSync = ref.read(hostPanelSyncProvider);
    final speechCtrl = ref.read(
      workspaceSpeechControllerProvider(wsId).notifier,
    );
    final studioCtrl = ref.read(studioControllerProvider(wsId).notifier);
    final hubCtrl = ref.read(modelHubControllerProvider(wsId).notifier);

    _hostAgentCancels[convId]?.cancel('Superseded');
    final cancelToken = CancelToken();
    _hostAgentCancels[convId] = cancelToken;

    final startedAt = DateTime.now();
    final startedAtMs = startedAt.millisecondsSinceEpoch;
    var streamingReasoning = '';
    var streamingText = '';
    var liveTools = const <PlaygroundToolExecutionRecord>[];
    var lastRelayAt = DateTime.fromMillisecondsSinceEpoch(0);

    void relay({bool done = false, bool force = false}) {
      final now = DateTime.now();
      if (!done && !force && now.difference(lastRelayAt).inMilliseconds < 120) {
        return;
      }
      lastRelayAt = now;
      WorkspaceSyncBus.instance.emitLocalStreamDelta(
        LiveAgentStreamSnapshot(
          workspaceId: wsId,
          agentId: targetAgent.id,
          conversationId: convId,
          reasoning: streamingReasoning,
          text: streamingText,
          startedAtMs: startedAtMs,
          done: done,
          tools: liveTools.isEmpty
              ? null
              : [for (final r in liveTools) r.toJson()],
        ),
      );
    }

    relay(force: true);
    await agentRepo.writeStudioPref(
      wsId,
      'agent_active_conv_${targetAgent.id}',
      '$convId|$startedAtMs',
    );
    await agentRepo.saveAgent(targetAgent.copyWith(status: AgentStatus.active));

    PlaygroundToolExecutor? computerExecutor;
    var failed = false;
    var execStatus = ExecutionStatus.completed;
    String? execError;
    String? usedModelRef;
    final events = <String>['Host-executed remote browser chat prompt'];

    try {
      final res = await agentRepo.loadResources(targetAgent.id);
      if (!res.permissions.allowManualExecution) {
        execStatus = ExecutionStatus.blocked;
        throw Exception(
          'Execution blocked by Permissions: "Manual execution (Chat)" is disabled for ${targetAgent.name}.',
        );
      }
      final models = await modelRepo.listModels(wsId);
      final providers = await modelRepo.listProviders(wsId);
      final matchedModel = (res.brain.primaryModelId != null
              ? models
                  .where((m) => m.id == res.brain.primaryModelId)
                  .firstOrNull
              : null) ??
          models
              .where(
                (m) =>
                    m.modelIdentifier == res.brain.modelName ||
                    m.name == res.brain.modelName,
              )
              .firstOrNull;
      final provider = matchedModel?.providerConnectionId == null
          ? null
          : providers
              .where((p) => p.id == matchedModel!.providerConnectionId)
              .firstOrNull;
      if (matchedModel == null || provider == null) {
        execStatus = ExecutionStatus.failed;
        throw Exception(
          'No connected provider found for "${res.brain.modelName}".',
        );
      }
      usedModelRef = matchedModel.modelIdentifier;
      final effort = res.brain.reasoningMode.trim();
      final reasoningCfg = AnticReasoningConfig(
        enabled: effort.isNotEmpty && effort.toLowerCase() != 'off',
        effort: effort.isEmpty ? 'Medium' : effort,
      );
      final allAgents = await agentRepo.listByWorkspace(wsId);
      final children = allAgents
          .where((a) => a.parentId == targetAgent.id)
          .toList(growable: false);
      final mentionRefs = <AnticChatMentionRef>[
        for (final a in allAgents)
          AnticChatMentionRef(
            slug: AnticSlashCommandExpander.slugify(a.name),
            kind: 'Agent',
            label: a.name,
            summary:
                'id=${a.id}, type=${a.type.name}${a.description?.isNotEmpty == true ? ', ${a.description}' : ''}',
          ),
        for (final m in models)
          AnticChatMentionRef(
            slug: AnticSlashCommandExpander.slugify(m.name),
            kind: 'Model',
            label: m.name,
            summary: '${m.modelIdentifier} (${m.category.wireName})',
          ),
        for (final k in res.knowledgeFiles)
          AnticChatMentionRef(
            slug: AnticSlashCommandExpander.slugify(k.name),
            kind: 'Knowledge',
            label: k.name,
            summary: k.contentExcerpt.length > 400
                ? '${k.contentExcerpt.substring(0, 400)}…'
                : k.contentExcerpt,
          ),
        for (final mcp in res.mcpServers)
          AnticChatMentionRef(
            slug: AnticSlashCommandExpander.slugify(mcp.name),
            kind: 'MCP',
            label: mcp.name,
            summary: '${mcp.endpoint} (${mcp.transport}, enabled=${mcp.enabled})',
          ),
      ];
      final convMessages = await agentRepo.listMessages(convId);
      final interactionMessages = convMessages
          .where((m) => m.role != 'error')
          .map(
            (m) => m.role == 'assistant'
                ? AnticInteractionMessage.agent(m.content)
                : AnticInteractionMessage.human(
                    AnticSlashCommandExpander.expandForModel(
                      m.content,
                      skills: res.skills,
                      mentions: mentionRefs,
                    ),
                  ),
          )
          .toList(growable: false);

      final ws = await wsRepo.findById(wsId);
      final wsRoot = (ws?.location.trim().isNotEmpty == true)
          ? ws!.location.trim()
          : Directory.current.path;
      computerExecutor = PlaygroundToolExecutor(
        workspaceId: wsId,
        workspaceRootPath: wsRoot,
        retrievalService: retrievalService,
      );
      final mcpClient = McpClientService(Dio());
      final usageRepo = ref.read(usageRepositoryProvider);
      final usageSvc = ref.read(aiUsageServiceProvider);
      final platformBridge = AnticPlatformToolBridge(
        workspaceId: wsId,
        activeAgentId: targetAgent.id,
        agentRepo: agentRepo,
        modelRepo: modelRepo,
        speechRepo: speechRepo,
        workspaceRepo: wsRepo,
        prefsStore: prefsStore,
        triggerStore: triggerStore,
        runtimeManager: runtimeManager,
        runtimeProvisioner: ref.read(hostRuntimeProvisionerProvider),
        modelGateway: gateway,
        modelAcquisition: modelAcq,
        mcpClient: mcpClient,
        workspaceService: workspaceService,
        hostPanelSync: hostPanelSync,
        localHostController: this,
        speechController: speechCtrl,
        usageRepo: usageRepo,
        usageService: usageSvc,
        onGenerateMedia: ws == null
            ? null
            : ({
                required modelId,
                required prompt,
                negativePrompt,
                width,
                height,
                task = MediaGenerationTask.textToImage,
                steps,
                cfgScale,
                seed,
                batchSize,
                denoiseStrength,
                durationSeconds,
                fps,
                inputImagePath,
                backend,
                endpointUrl,
                checkpointName,
              }) {
                final targetM = models
                    .where((m) => m.id == modelId)
                    .firstOrNull;
                final resolvedEndpoint =
                    (endpointUrl != null && endpointUrl.trim().isNotEmpty)
                        ? endpointUrl.trim()
                        : (targetM?.providerConnectionId != null
                              ? (providers
                                        .where(
                                          (p) =>
                                              p.id ==
                                              targetM!.providerConnectionId,
                                        )
                                        .firstOrNull
                                        ?.endpointUrl ??
                                    'http://127.0.0.1:18420')
                              : 'http://127.0.0.1:18420');
                return hubCtrl.generateMedia(
                  workspace: ws,
                  modelId: modelId,
                  request: MediaGenerationRequest(
                    endpointUrl: resolvedEndpoint,
                    checkpointName:
                        (checkpointName != null &&
                            checkpointName.trim().isNotEmpty)
                        ? checkpointName.trim()
                        : (targetM?.localPath.isNotEmpty == true
                              ? targetM!.localPath
                              : (targetM?.modelIdentifier ?? modelId)),
                    prompt: prompt,
                    negativePrompt: negativePrompt ?? '',
                    task: task,
                    backend:
                        backend ??
                        MediaGenerationBackendKind.anticManagedDiffusers,
                    width: width ?? 1024,
                    height: height ?? 1024,
                    steps: steps ?? 20,
                    cfgScale: cfgScale ?? 7.0,
                    seed: seed,
                    batchSize: batchSize ?? 1,
                    denoiseStrength: denoiseStrength ?? 0.75,
                    durationSeconds: durationSeconds ?? 2,
                    fps: fps ?? 8,
                    inputImagePath: inputImagePath,
                  ),
                );
              },
        onMutated: (area, {agentId}) {
          if (area == 'agents' || area == 'agent_resources') {
            if (ref.mounted) {
              unawaited(studioCtrl.reloadLocal());
              if (agentId != null) ref.invalidate(agentResourcesProvider(agentId));
              ref.invalidate(agentResourcesProvider(targetAgent.id));
            }
          } else if (area == 'models' || area == 'playground_policy') {
            if (ref.mounted) unawaited(hubCtrl.refresh());
            WorkspaceSyncBus.instance.notifyRemoteApplied(wsId);
          } else if (area == 'speech') {
            WorkspaceSyncBus.instance.notifyRemoteApplied(wsId);
          } else if (area == 'usage') {
            if (ref.mounted) {
              ref.read(usageRefreshTickProvider.notifier).bump();
            }
            WorkspaceSyncBus.instance.notifyRemoteApplied(wsId);
          } else if (area == 'app_prefs') {
            WorkspaceSyncBus.instance.emitHostPrefsChanged();
            WorkspaceSyncBus.instance.notifyRemoteHostPrefsApplied();
          } else if (area == 'workspace') {
            if (ref.mounted) {
              ref.invalidate(openedWorkspaceProvider(wsId));
              ref.invalidate(workspaceListControllerProvider);
            }
            WorkspaceSyncBus.instance.emitHostWorkspacesChanged();
          }
        },
      );
      final execLayer = AgentExecutionLayer(
        gateway: gateway,
        toolExecutor: BuiltinAgentToolExecutor(agentRepo),
        repo: agentRepo,
      );
      final convTitle = res.conversations
              .where((c) => c.id == convId)
              .firstOrNull
              ?.title ??
          '${targetAgent.name} Chat';
      final turn = await execLayer.runTurn(
        agent: targetAgent,
        model: matchedModel,
        provider: provider,
        resources: res,
        initialMessages: interactionMessages,
        reasoning: reasoningCfg,
        stream: true,
        mcpClient: mcpClient,
        cancelToken: cancelToken,
        platformBridge: platformBridge,
        computerExecutor: computerExecutor,
        workspaceRootPath: wsRoot,
        userName: userName,
        workspaceName: ws?.name ?? '',
        childAgents: children,
        workspaceAgents: allAgents,
        usageService: usageSvc,
        taskId: convId,
        taskTitle: convTitle,
        taskCategory: 'agent_chat',
        availableModels: models,
        availableProviders: providers,
        onStreamEvent: (ev) {
          if (cancelToken.isCancelled || ev.text.isEmpty) return;
          if (ev.type == AnticStreamEventType.reasoningDelta) {
            streamingReasoning += ev.text;
            relay();
          } else if (ev.type == AnticStreamEventType.textDelta) {
            streamingText += ev.text;
            relay();
          }
        },
        onToolTimelineUpdate: (records) {
          if (cancelToken.isCancelled) return;
          liveTools = records;
          streamingText = '';
          relay(force: true);
        },
        onDelegateToChild: ({required toAgentId, required prompt}) =>
            studioCtrl.delegatePrompt(
              fromAgentId: targetAgent.id,
              toAgentId: toAgentId,
              prompt: prompt,
            ),
      );
      events.addAll(turn.timelineEvents);

      final rawReply = turn.finalResponse.text;
      final reasoning = turn.finalResponse.reasoningText.trim();
      final reply = reasoning.isNotEmpty && !rawReply.contains('<think>')
          ? '<think>$reasoning</think>\n$rawReply'
          : rawReply;
      final msgId = _uuid.v4();
      await agentRepo.addMessage(
        AgentMessage(
          id: msgId,
          conversationId: convId,
          role: 'assistant',
          content: reply.isNotEmpty
              ? reply
              : 'Completed ${turn.toolRecords.length} operation(s).',
          createdAt: DateTime.now(),
        ),
      );
      if (turn.recordedUsageIds.isNotEmpty) {
        await usageSvc.linkRecordsToMessage(
          recordIds: turn.recordedUsageIds,
          messageId: msgId,
          taskTitle: convTitle,
        );
        if (ref.mounted) ref.read(usageRefreshTickProvider.notifier).bump();
      }
      if (turn.toolRecords.isNotEmpty) {
        final raw = await agentRepo.readStudioPref(
          wsId,
          'agent_turn_activity_$convId',
        );
        final map = <String, dynamic>{};
        if (raw != null && raw.trim().isNotEmpty) {
          try {
            final dec = jsonDecode(raw);
            if (dec is Map) map.addAll(Map<String, dynamic>.from(dec));
          } catch (_) {}
        }
        map[msgId] = [for (final r in turn.toolRecords) r.toJson()];
        await agentRepo.writeStudioPref(
          wsId,
          'agent_turn_activity_$convId',
          jsonEncode(map),
        );
      }

      // Generate title once if still default.
      final freshRes = await agentRepo.loadResources(targetAgent.id);
      final curConv =
          freshRes.conversations.where((c) => c.id == convId).firstOrNull;
      if (curConv != null &&
          ChatTitleGenerator.isDefaultTitle(curConv.title) &&
          prompt.length >= 3 &&
          reply.isNotEmpty) {
        final recent = await agentRepo.listMessages(convId);
        unawaited(() async {
          final generated = await ChatTitleGenerator.generate(
            gateway: gateway,
            provider: provider,
            model: matchedModel,
            recentMessages: [
              for (final m in recent) (role: m.role, content: m.content),
            ],
          );
          if (generated != null && generated.trim().isNotEmpty) {
            await agentRepo.saveConversation(
              AgentConversation(
                id: curConv.id,
                agentId: curConv.agentId,
                title: generated.trim(),
                channel: curConv.channel,
                updatedAt: DateTime.now(),
              ),
            );
          }
        }());
      }
    } catch (e) {
      final partial = [
        if (streamingReasoning.trim().isNotEmpty)
          '<think>${streamingReasoning.trim()}</think>',
        if (streamingText.trim().isNotEmpty) streamingText.trim(),
      ].join('\n');
      if (partial.isNotEmpty) {
        await agentRepo.addMessage(
          AgentMessage(
            id: _uuid.v4(),
            conversationId: convId,
            role: 'assistant',
            content: partial,
            createdAt: DateTime.now(),
          ),
        );
      }
      if (!cancelToken.isCancelled) {
        failed = true;
        execStatus = ExecutionStatus.failed;
        execError = e.toString().replaceFirst('Exception: ', '');
        await agentRepo.addMessage(
          AgentMessage(
            id: _uuid.v4(),
            conversationId: convId,
            role: 'error',
            content: execError,
            createdAt: DateTime.now().add(const Duration(milliseconds: 1)),
          ),
        );
      }
    } finally {
      computerExecutor?.disposeAllProcesses();
      if (_hostAgentCancels[convId] == cancelToken) {
        _hostAgentCancels.remove(convId);
      }
      relay(done: true);
      final finishedAt = DateTime.now();
      try {
        await agentRepo.saveExecutionLog(
          AgentExecutionLog(
            id: _uuid.v4(),
            agentId: targetAgent.id,
            workspaceId: wsId,
            executionType: ExecutionType.humanChat,
            status: execStatus,
            summary: prompt.length > 64 ? '${prompt.substring(0, 64)}…' : prompt,
            startedAt: startedAt,
            completedAt: finishedAt,
            durationMs: finishedAt.difference(startedAt).inMilliseconds,
            modelRef: usedModelRef,
            errorDetail: execError,
            eventsJson: jsonEncode(events),
          ),
        );
      } catch (_) {}
      await agentRepo.writeStudioPref(
        wsId,
        'agent_active_conv_${targetAgent.id}',
        '',
      );
      final fresh = await agentRepo.findById(targetAgent.id);
      if (fresh != null) {
        await agentRepo.saveAgent(
          fresh.copyWith(status: failed ? AgentStatus.error : AgentStatus.idle),
        );
      }
      if (ref.mounted) {
        ref.invalidate(agentResourcesProvider(targetAgent.id));
        unawaited(studioCtrl.reloadLocal());
      }
    }
  }

  Future<({int statusCode, Map<String, dynamic> body})> _handleHostUsageApi({
    String? workspaceId,
    required String method,
    required String subPath,
    required Map<String, String> query,
    Map<String, dynamic>? body,
  }) async {
    final usageSvc = ref.read(aiUsageServiceProvider);
    final usageRepo = ref.read(usageRepositoryProvider);

    final preset = UsageDatePreset.fromWire(query['preset']);
    final customFrom = DateTime.tryParse(query['from'] ?? '');
    final customTo = DateTime.tryParse(query['to'] ?? '');
    final range = (preset == UsageDatePreset.custom &&
            customFrom != null &&
            customTo != null)
        ? UsageDateRange(
            start: customFrom,
            end: customTo,
            preset: UsageDatePreset.custom,
          )
        : UsageDateRange.forPreset(preset);

    if (subPath == 'pricing' && method == 'GET') {
      final rates = await usageSvc.ensureAndListPricingRates();
      return (
        statusCode: HttpStatus.ok,
        body: {'rates': rates.map((r) => r.toJson()).toList()},
      );
    }
    if (subPath == 'pricing' && method == 'POST') {
      if (body == null) {
        return (statusCode: HttpStatus.badRequest, body: {'error': 'JSON body required.'});
      }
      final now = DateTime.now().toUtc();
      final rate = ModelPricingRate.fromJson({
        'id': _uuid.v4(),
        'effectiveFrom': now.toIso8601String(),
        'updatedAt': now.toIso8601String(),
        ...body,
      });
      await usageRepo.savePricingRate(rate);
      if (ref.mounted) ref.read(usageRefreshTickProvider.notifier).bump();
      return (statusCode: HttpStatus.ok, body: {'rate': rate.toJson()});
    }
    if (subPath == 'summary' && method == 'GET') {
      final summary = await usageSvc.summarizeGlobal(
        workspaceId: workspaceId,
        range: range,
      );
      return (statusCode: HttpStatus.ok, body: summary.toJson());
    }
    if (subPath == 'records' && method == 'GET') {
      final limit = int.tryParse(query['limit'] ?? '') ?? 200;
      final records = await usageRepo.listUsageRecords(
        workspaceId: workspaceId,
        taskId: query['taskId'],
        messageId: query['messageId'],
        modelId: query['modelId'],
        agentId: query['agentId'],
        from: customFrom,
        to: customTo,
        limit: limit,
      );
      return (
        statusCode: HttpStatus.ok,
        body: {'records': records.map((r) => r.toJson()).toList()},
      );
    }
    if (subPath.startsWith('models/') && method == 'GET') {
      final modelId = Uri.decodeComponent(subPath.substring('models/'.length)).trim();
      final models = workspaceId != null
          ? await ref.read(modelRepositoryProvider).listModels(workspaceId)
          : const <WorkspaceModel>[];
      final mName = models.where((m) => m.id == modelId).firstOrNull?.name ?? modelId;
      final summary = await usageSvc.summarizeModel(
        workspaceId: workspaceId ?? '',
        modelId: modelId,
        modelName: mName,
        range: range,
      );
      return (statusCode: HttpStatus.ok, body: summary.toJson());
    }
    if (subPath == 'budgets' && method == 'GET') {
      final rules = await usageRepo.listBudgetRules(workspaceId: workspaceId);
      return (
        statusCode: HttpStatus.ok,
        body: {'budgets': rules.map((r) => r.toJson()).toList()},
      );
    }
    if (subPath == 'budgets' && method == 'POST') {
      if (body == null) {
        return (statusCode: HttpStatus.badRequest, body: {'error': 'JSON body required.'});
      }
      final now = DateTime.now().toUtc();
      final rule = UsageBudgetRule.fromJson({
        'id': _uuid.v4(),
        'workspaceId': workspaceId ?? '*',
        'createdAt': now.toIso8601String(),
        'updatedAt': now.toIso8601String(),
        ...body,
      });
      await usageRepo.saveBudgetRule(rule);
      if (ref.mounted) ref.read(usageRefreshTickProvider.notifier).bump();
      return (statusCode: HttpStatus.ok, body: {'budget': rule.toJson()});
    }
    if (subPath.startsWith('budgets/') && method == 'DELETE') {
      final id = Uri.decodeComponent(subPath.substring('budgets/'.length)).trim();
      if (id.isEmpty) {
        return (statusCode: HttpStatus.badRequest, body: {'error': 'Budget rule ID required.'});
      }
      await usageRepo.deleteBudgetRule(id);
      if (ref.mounted) ref.read(usageRefreshTickProvider.notifier).bump();
      return (statusCode: HttpStatus.ok, body: {'deleted': id});
    }
    return (
      statusCode: HttpStatus.notFound,
      body: {'error': 'Unknown usage route: $subPath'},
    );
  }

  Future<bool> _handleCancelHostExecution(
    String wsId,
    Map<String, dynamic> payload,
  ) async {
    final kind = (payload['kind']?.toString() ?? '').trim().toLowerCase();
    final convId = (payload['conversationId']?.toString() ?? '').trim();
    if (convId.isEmpty) return false;
    if (kind == 'playground') {
      ref
          .read(modelHubControllerProvider(wsId).notifier)
          .cancelPlaygroundStream(convId);
      return true;
    }
    final tok = _hostAgentCancels[convId];
    if (tok != null) {
      tok.cancel('Stopped from connected browser');
      return true;
    }
    return false;
  }

  Map<String, dynamic> _serializeRuntimeState(ManagedRuntimeState rt) => {
    'canManage': true,
    ...rt.toLiveWireJson(),
  };

  @override
  void notifyWorkspaceChanged(String workspaceId) {
    if (workspaceId == '*') {
      final cachedIds = _exportCache.keys.toList(growable: false);
      _exportCache.clear();
      if (_server == null) return;
      for (final id in cachedIds) {
        notifyWorkspaceChanged(id);
      }
      return;
    }
    _exportCache.remove(workspaceId);
    if (_server == null || workspaceId.isEmpty) return;
    _wsBroadcastDebounces[workspaceId]?.cancel();
    _wsBroadcastDebounces[workspaceId] = Timer(
      const Duration(milliseconds: 150),
      () {
        _wsBroadcastDebounces.remove(workspaceId);
        _server?.broadcastWorkspaceChanged(
          workspaceId,
          reason: 'host_mutation',
        );
      },
    );
  }

  @override
  void broadcastStreamDelta(String workspaceId, Map<String, dynamic> payload) {
    _server?.broadcastWorkspaceStreamDelta(workspaceId, payload);
  }

  @override
  Future<void> shutdownAll() async {
    await stopLocalServer();
  }
}

LocalHostControllerBase createLocalHostController() => _IoLocalHostController();
