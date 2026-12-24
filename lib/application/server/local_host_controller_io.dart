import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_types.dart';
import '../../domain/runtime/hardware_profile.dart';
import '../../domain/runtime/managed_runtime.dart';
import '../../domain/workspace/deployment.dart';
import '../../server/antic_http_server.dart';
import '../app_prefs_provider.dart';
import '../providers.dart';
import '../workspace/workspace_service.dart';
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
  StreamSubscription<void>? _hostPrefsSub;
  StreamSubscription<void>? _hostWorkspacesSub;
  StreamSubscription<ManagedRuntimeState>? _runtimeStreamSub;
  Timer? _runtimeBroadcastDebounce;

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
        _server?.broadcastWorkspaceChanged(wsId, reason: 'host_mutation');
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
      unawaited(_syncBusSub?.cancel());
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
        onExportWorkspaceSync: (wsId) async {
          final sync = WorkspaceSyncService(
            agentRepo: ref.read(agentRepositoryProvider),
            modelRepo: ref.read(modelRepositoryProvider),
            prefsStore: ref.read(appPrefsStoreProvider),
            speechRepo: ref.read(speechRepositoryProvider),
            workspaceRepo: ref.read(workspaceRepositoryProvider),
          );
          return sync.exportSnapshot(wsId);
        },
        onImportWorkspaceSync: (wsId, snapshot) async {
          final sync = WorkspaceSyncService(
            agentRepo: ref.read(agentRepositoryProvider),
            modelRepo: ref.read(modelRepositoryProvider),
            prefsStore: ref.read(appPrefsStoreProvider),
            speechRepo: ref.read(speechRepositoryProvider),
            workspaceRepo: ref.read(workspaceRepositoryProvider),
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
              final rawPrefs = params['preferences'];
              if (rawPrefs is Map) {
                await mgr.setVersionPreferences(
                  RuntimeVersionPreferences.fromJson(
                    Map<String, dynamic>.from(rawPrefs),
                  ),
                );
              }
              break;
            case 'upgrade_packages':
              final rawPrefs = params['preferences'];
              final prefs = rawPrefs is Map
                  ? RuntimeVersionPreferences.fromJson(
                      Map<String, dynamic>.from(rawPrefs),
                    )
                  : null;
              await mgr.upgradePackages(preferences: prefs);
              break;
            case 'set_hardware_scale':
              final rawScale = params['hardwareScale'];
              if (rawScale is Map) {
                await mgr.setHardwareScale(
                  HardwareScaleConfig.fromJson(
                    Map<String, dynamic>.from(rawScale),
                  ),
                );
              }
              break;
            case 'connect_remote':
              final url = params['url']?.toString().trim() ?? '';
              final apiKey = params['apiKey']?.toString().trim() ?? '';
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
        onWorkspaceStreamDelta: (wsId, payload) {
          final snap = LiveAgentStreamSnapshot.tryFromJson(payload);
          if (snap != null) {
            WorkspaceSyncBus.instance.notifyRemoteStreamDelta(snap);
          }
        },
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
    // 1. Check PATH first
    final checkCmd = Platform.isWindows ? 'where' : 'which';
    final check = await Process.run(checkCmd, ['cloudflared']);
    if (check.exitCode == 0) {
      final found = check.stdout.toString().trim().split(RegExp(r'\r?\n')).first;
      if (found.isNotEmpty && await File(found).exists()) return found;
    }

    // 2. Check ANTIC's managed bin directory; download automatically if missing
    final support = await getApplicationSupportDirectory();
    final binDir = Directory(p.join(support.path, 'bin'));
    if (!await binDir.exists()) await binDir.create(recursive: true);
    final exeName = Platform.isWindows ? 'cloudflared.exe' : 'cloudflared';
    final localBin = File(p.join(binDir.path, exeName));
    if (await localBin.exists()) return localBin.path;

    final String url;
    if (Platform.isWindows) {
      url =
          'https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe';
    } else if (Platform.isLinux) {
      url =
          'https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64';
    } else {
      throw Exception(
        'Install cloudflared via Homebrew (`brew install cloudflared`) to expose on macOS.',
      );
    }

    state = state.copyWith(
      tunnelStatus: 'Downloading cloudflared binary (~35 MB, one-time)…',
    );
    final dio = Dio();
    await dio.download(url, localBin.path);
    if (!Platform.isWindows) {
      await Process.run('chmod', ['+x', localBin.path]);
    }
    return localBin.path;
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
      final urlRegex = RegExp(r'https://[a-zA-Z0-9-]+\.trycloudflare\.com');
      final registeredRegex = RegExp(
        r'Registered tunnel connection',
        caseSensitive: false,
      );

      void scanLine(String line) {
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
        proc.exitCode.then((_) {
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

  Map<String, dynamic> _serializeRuntimeState(ManagedRuntimeState rt) => {
    'canManage': true,
    ...rt.toLiveWireJson(),
  };

  @override
  void notifyWorkspaceChanged(String workspaceId) {
    _server?.broadcastWorkspaceChanged(workspaceId);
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
