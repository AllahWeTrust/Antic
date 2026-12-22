import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_types.dart';
import '../../domain/workspace/deployment.dart';
import '../../server/antic_http_server.dart';
import '../agent/studio_controller.dart';
import '../app_prefs_provider.dart';
import '../model/model_hub_controller.dart';
import '../providers.dart';
import '../speech/workspace_speech_controller.dart';
import '../workspace/workspace_list_controller.dart';
import '../workspace/workspace_service.dart';
import 'local_host_controller.dart';
import 'workspace_sync_bus.dart';
import 'workspace_sync_service.dart';

class _IoLocalHostController extends LocalHostControllerBase {
  static const _tokenPrefKey = 'local_host_access_token_v1';
  static const _trayPrefKey = 'minimize_to_tray_on_close_v1';
  static const _portPrefKey = 'local_host_port_v1';

  AnticServer? _server;
  Process? _tunnelProc;
  StreamSubscription<String>? _syncBusSub;

  @override
  LocalHostState build() {
    final supported = Platform.isWindows || Platform.isMacOS || Platform.isLinux;
    if (supported) {
      unawaited(_loadSavedPrefs());
      _syncBusSub = WorkspaceSyncBus.instance.stream.listen((wsId) {
        _server?.broadcastWorkspaceChanged(wsId, reason: 'host_mutation');
      });
    }
    ref.onDispose(() {
      unawaited(_syncBusSub?.cancel());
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
    if (!ref.mounted) return;
    state = state.copyWith(
      accessToken: token,
      minimizeToTrayOnClose: minimizeToTray,
      port: portRaw ?? 8420,
    );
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
        comfyUiHost: (env['COMFYUI_HOST'] ?? '').trim(),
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
          final ws = await ref
              .read(workspaceServiceProvider)
              .create(
                CreateWorkspaceRequest(
                  name: name,
                  deployment: DeploymentType.local,
                  description: description,
                ),
              );
          ref.invalidate(workspaceListControllerProvider);
          return {
            'id': ws.id,
            'name': ws.name,
            'description': ws.description,
            'deployment': ws.deployment.name,
            'location': ws.location,
            'createdAt': ws.createdAt.toIso8601String(),
          };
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
          ref.invalidate(studioControllerProvider(wsId));
        },
        onExportWorkspaceSync: (wsId) async {
          final sync = WorkspaceSyncService(
            agentRepo: ref.read(agentRepositoryProvider),
            modelRepo: ref.read(modelRepositoryProvider),
            prefsStore: ref.read(appPrefsStoreProvider),
            speechRepo: ref.read(speechRepositoryProvider),
          );
          return sync.exportSnapshot(wsId);
        },
        onImportWorkspaceSync: (wsId, snapshot) async {
          final sync = WorkspaceSyncService(
            agentRepo: ref.read(agentRepositoryProvider),
            modelRepo: ref.read(modelRepositoryProvider),
            prefsStore: ref.read(appPrefsStoreProvider),
            speechRepo: ref.read(speechRepositoryProvider),
          );
          await sync.importSnapshot(wsId, snapshot);
          ref.invalidate(studioControllerProvider(wsId));
          ref.invalidate(modelHubControllerProvider(wsId));
          ref.invalidate(workspaceSpeechControllerProvider(wsId));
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
      final namedToken = (env['CLOUDFLARE_TUNNEL_TOKEN'] ?? '').trim();
      final configuredPublicUrl = (env['ANTIC_PUBLIC_URL'] ?? '').trim();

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
        if (namedToken.isNotEmpty) {
          if (registeredRegex.hasMatch(line) && !urlCompleter.isCompleted) {
            urlCompleter.complete(
              configuredPublicUrl.isNotEmpty
                  ? configuredPublicUrl
                  : 'Named Cloudflare Tunnel (connected)',
            );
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
        tunnelStatus: namedToken.isNotEmpty
            ? 'Exposed via permanent Cloudflare Named Tunnel'
            : 'Tunnel registered — verifying public DNS (may take ~1 min)…',
      );

      if (publicUrl.startsWith('https://')) {
        unawaited(_verifyTunnelDnsBackground(proc, publicUrl, namedToken.isNotEmpty));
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
  void notifyWorkspaceChanged(String workspaceId) {
    _server?.broadcastWorkspaceChanged(workspaceId);
  }

  @override
  Future<void> shutdownAll() async {
    await stopLocalServer();
  }
}

LocalHostControllerBase createLocalHostController() => _IoLocalHostController();
