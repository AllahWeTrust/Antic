import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../application/server/workspace_bundle_service.dart';
import '../domain/runtime/hardware_profile.dart';
import '../domain/runtime/host_runtime_suite.dart';
import '../infrastructure/runtime/hardware_detector.dart';
import '../infrastructure/runtime/host_runtime_provisioner.dart';
import 'antic_server_store.dart';

/// Pure-Dart headless ANTIC server (zero Flutter dependencies; AOT-compilable
/// via `dart compile exe bin/antic_server.dart -o antic-server`).
///
/// Uses [AnticServerStore] (passe-partout SQL):
/// - Defaults to **SQLite (WAL mode)** in `<dataDir>/antic_server.sqlite`
/// - Automatically switches to **PostgreSQL** when `DATABASE_URL=postgres://...`
///   is provided in the environment — zero code changes required.
/// - All users, hashed sessions, Personal Access Tokens, and workspaces are
///   stored in transactional SQL tables (zero flat JSON files).
class AnticServer {
  AnticServer({
    required this.host,
    required this.port,
    required this.dataDir,
    required this.webDir,
    this.databaseUrl = '',
    this.accessToken = '',
    this.allowUnauthenticated = false,
    this.seedAdminName = '',
    this.seedAdminEmail = '',
    this.seedAdminPassword = '',
    this.ollamaHost = '',
    this.comfyUiHost = '',
    this.diffusersHost = '',
    this.maxFailedLoginAttempts = 5,
    this.lockoutDuration = const Duration(minutes: 15),
    this.corsOrigins = const [],
    this.publicUrl = '',
    this.googleClientId = '',
    this.googleClientSecret = '',
    this.githubClientId = '',
    this.githubClientSecret = '',
    this.oauthAllowedEmails = const [],
    this.syncedOwnerRecord,
    this.requireEnvAdminOnFirstBoot = false,
    this.storeOverride,
    this.onListWorkspaces,
    this.onCreateWorkspace,
    this.onOpenWorkspaceFolder,
    this.onImportWorkspaceBundle,
    this.onUpdateWorkspace,
    this.onDeleteWorkspace,
    this.onGetHostPrefs,
    this.onSaveHostPrefs,
    this.onGetWorkspaceAgents,
    this.onSaveWorkspaceAgents,
    this.onExportWorkspaceSync,
    this.onImportWorkspaceSync,
    this.onEnsureDiffusersRuntime,
    this.onGetRuntimeStatus,
    this.onRunRuntimeAction,
    this.onGetRuntimeSuite,
    this.onRunRuntimeSuiteAction,
    this.onWorkspaceStreamDelta,
    this.onExecutePlaygroundTurn,
    this.onExecuteAgentTurn,
    this.onCancelHostExecution,
    this.onUsageApi,
  });

  final String host;
  final int port;
  final Directory dataDir;
  final Directory webDir;
  final String databaseUrl;
  final String accessToken;
  final bool allowUnauthenticated;
  final String seedAdminName;
  final String seedAdminEmail;
  final String seedAdminPassword;
  final String ollamaHost;
  final String comfyUiHost;
  final String diffusersHost;
  final int maxFailedLoginAttempts;
  final Duration lockoutDuration;
  final List<String> corsOrigins;
  final String publicUrl;
  final String googleClientId;
  final String googleClientSecret;
  final String githubClientId;
  final String githubClientSecret;
  final List<String> oauthAllowedEmails;
  final Map<String, dynamic>? syncedOwnerRecord;
  final bool requireEnvAdminOnFirstBoot;
  final AnticServerStore? storeOverride;
  final Future<List<Map<String, dynamic>>> Function()? onListWorkspaces;
  final Future<Map<String, dynamic>> Function({
    required String name,
    String? description,
  })? onCreateWorkspace;
  final Future<Map<String, dynamic>> Function(String folderPath)?
      onOpenWorkspaceFolder;
  final Future<Map<String, dynamic>> Function({
    required String name,
    String? description,
    required Map<String, dynamic> snapshot,
    Map<String, String> filesBase64,
  })? onImportWorkspaceBundle;
  final Future<Map<String, dynamic>?> Function(
    String id, {
    required String name,
    String? description,
  })? onUpdateWorkspace;
  final Future<bool> Function(String id, {bool deleteLocalFiles})?
      onDeleteWorkspace;
  final Future<Map<String, String>> Function()? onGetHostPrefs;
  final Future<Map<String, String>> Function(Map<String, String> prefs)?
      onSaveHostPrefs;
  final Future<Map<String, dynamic>> Function(String workspaceId)?
      onGetWorkspaceAgents;
  final Future<void> Function(
    String workspaceId,
    Map<String, dynamic> payload,
  )? onSaveWorkspaceAgents;
  final Future<Map<String, dynamic>> Function(String workspaceId)?
      onExportWorkspaceSync;
  final Future<void> Function(
    String workspaceId,
    Map<String, dynamic> snapshot,
  )? onImportWorkspaceSync;
  final Future<Map<String, dynamic>> Function(String workspaceId)?
      onEnsureDiffusersRuntime;
  final Future<Map<String, dynamic>> Function()? onGetRuntimeStatus;
  final Future<Map<String, dynamic>> Function(
    String action,
    Map<String, dynamic> params,
  )? onRunRuntimeAction;
  final Future<Map<String, dynamic>> Function()? onGetRuntimeSuite;
  final Future<Map<String, dynamic>> Function(
    String component,
    String action,
    Map<String, dynamic> params,
  )? onRunRuntimeSuiteAction;
  final void Function(String workspaceId, Map<String, dynamic> payload)?
      onWorkspaceStreamDelta;
  final Future<Map<String, dynamic>> Function(
    String workspaceId,
    Map<String, dynamic> payload,
  )? onExecutePlaygroundTurn;
  final Future<Map<String, dynamic>> Function(
    String workspaceId,
    Map<String, dynamic> payload,
  )? onExecuteAgentTurn;
  final Future<bool> Function(
    String workspaceId,
    Map<String, dynamic> payload,
  )? onCancelHostExecution;
  final Future<({int statusCode, Map<String, dynamic> body})> Function({
    String? workspaceId,
    required String method,
    required String subPath,
    required Map<String, String> query,
    Map<String, dynamic>? body,
  })? onUsageApi;

  String _dynamicDiffusersHost = '';
  String _dynamicOllamaHost = '';
  String _dynamicComfyUiHost = '';
  String _dynamicWhisperHost = '';
  String _dynamicPiperHost = '';
  String _dynamicSeamlessHost = '';

  HostRuntimeProvisioner? _headlessProvisioner;
  HardwareProfile? _cachedHeadlessHardware;
  String _lastRuntimeSuiteFingerprint = '';
  int _lastRuntimeBroadcastMs = 0;

  static String _suiteFingerprint(HostRuntimeSuiteSnapshot snap) {
    final buf = StringBuffer();
    for (final k in HostRuntimeKind.values) {
      final c = snap.component(k);
      buf.write(
        '${k.wireName}:${c.status.wireName}:${c.managedByAntic}:${c.version}:${c.progressStage}:${(c.progressFraction * 20).round()}:${c.lastError ?? ''}|',
      );
    }
    return buf.toString();
  }

  HostRuntimeProvisioner _ensureHeadlessProvisioner() {
    return _headlessProvisioner ??= HostRuntimeProvisioner(
      resolveBaseDirectory: () async =>
          '${dataDir.path}${Platform.pathSeparator}runtimes_root',
      onChanged: (snap) {
        _syncDynamicHostsFromSuite(snap);
        final fp = _suiteFingerprint(snap);
        if (fp == _lastRuntimeSuiteFingerprint) return;
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final isBusy = snap.components.values.any((c) => c.status.isBusy);
        if (isBusy && nowMs - _lastRuntimeBroadcastMs < 700) return;
        _lastRuntimeSuiteFingerprint = fp;
        _lastRuntimeBroadcastMs = nowMs;
        broadcastRuntimeChanged();
      },
    );
  }

  void _syncDynamicHostsFromSuite(HostRuntimeSuiteSnapshot snap) {
    final ol = snap.component(HostRuntimeKind.ollama);
    if (ol.status == HostRuntimeStatus.running && ol.endpointUrl.isNotEmpty) {
      _dynamicOllamaHost = ol.endpointUrl;
    }
    final comfy = snap.component(HostRuntimeKind.comfyui);
    if (comfy.status == HostRuntimeStatus.running &&
        comfy.endpointUrl.isNotEmpty) {
      _dynamicComfyUiHost = comfy.endpointUrl;
    }
    final diff = snap.component(HostRuntimeKind.diffusers);
    if (diff.status == HostRuntimeStatus.running &&
        diff.endpointUrl.isNotEmpty) {
      _dynamicDiffusersHost = diff.endpointUrl;
    }
    final stt = snap.component(HostRuntimeKind.speechStt);
    if (stt.status == HostRuntimeStatus.running && stt.endpointUrl.isNotEmpty) {
      _dynamicWhisperHost = stt.endpointUrl.replaceAll(RegExp(r'/v1$'), '');
    }
    final tts = snap.component(HostRuntimeKind.speechTts);
    if (tts.status == HostRuntimeStatus.running && tts.endpointUrl.isNotEmpty) {
      _dynamicPiperHost = tts.endpointUrl;
    }
    final seamless = snap.component(HostRuntimeKind.speechSeamless);
    if (seamless.status == HostRuntimeStatus.running &&
        seamless.endpointUrl.isNotEmpty) {
      _dynamicSeamlessHost = seamless.endpointUrl;
    }
  }

  String get _effectiveOllamaHost =>
      _dynamicOllamaHost.isNotEmpty ? _dynamicOllamaHost : ollamaHost;
  String get _effectiveComfyUiHost =>
      _dynamicComfyUiHost.isNotEmpty ? _dynamicComfyUiHost : comfyUiHost;

  static Future<String> _encodeJsonOffThread(Object? value) =>
      Isolate.run(() => jsonEncode(value));
  static Future<Map<String, dynamic>> _decodeJsonMapOffThread(String raw) =>
      Isolate.run(() => jsonDecode(raw) as Map<String, dynamic>);
  static Future<String> _wrapSnapshotJsonOffThread(String rawFile) =>
      Isolate.run(() {
        final decoded = jsonDecode(rawFile) as Map;
        return jsonEncode({
          'service': 'antic',
          'apiVersion': 1,
          ...decoded,
        });
      });

  final Map<String, Future<void>> _snapshotFileQueues = {};

  Future<T> _serializedSnapshotIo<T>(String wsId, Future<T> Function() op) {
    final prev = _snapshotFileQueues[wsId] ?? Future<void>.value();
    final completer = Completer<T>();
    final next = prev.catchError((_) {}).then((_) async {
      try {
        completer.complete(await op());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    _snapshotFileQueues[wsId] = next;
    unawaited(
      next.whenComplete(() {
        if (identical(_snapshotFileQueues[wsId], next)) {
          _snapshotFileQueues.remove(wsId);
        }
      }),
    );
    return completer.future;
  }

  AnticServerStore? _store;
  HttpServer? _server;
  final DateTime _startedAt = DateTime.now().toUtc();
  final HttpClient _proxyClient = HttpClient()
    ..autoUncompress = false
    ..connectionTimeout = const Duration(seconds: 30)
    ..idleTimeout = const Duration(minutes: 10)
    ..maxConnectionsPerHost = 16;
  final Map<String, ({int attempts, DateTime? lockedUntil})> _loginFailures = {};
  final Map<String, ({String provider, DateTime expiresAt})> _oauthStates = {};
  final Map<String, ({String kind, DateTime expiresAt, String rpId, String origin})>
      _webAuthnChallenges = {};
  final Map<String, Set<WebSocket>> _workspaceSockets = {};
  final Set<WebSocket> _hostSockets = {};

  /// Broadcasts global host settings (profile name, theme mode, palettes) to
  /// all connected same-origin Host Web Panel clients (`/api/v1/host/ws`).
  void broadcastHostPrefsChanged(
    Map<String, String> prefs, {
    WebSocket? exclude,
  }) {
    if (_hostSockets.isEmpty) return;
    final msg = jsonEncode({
      'type': 'host_prefs_changed',
      'prefs': prefs,
      'ts': DateTime.now().toUtc().toIso8601String(),
    });
    final dead = <WebSocket>[];
    for (final ws in _hostSockets) {
      if (ws == exclude) continue;
      try {
        ws.add(msg);
      } catch (_) {
        dead.add(ws);
      }
    }
    for (final d in dead) {
      _hostSockets.remove(d);
    }
  }

  /// Broadcasts host runtime state changes (Start/Stop/Auto-update/Hardware
  /// Scale/Install) to all connected Web & remote workspace clients.
  void broadcastRuntimeChanged() {
    final msg = jsonEncode({
      'type': 'runtime_changed',
      'ts': DateTime.now().toUtc().toIso8601String(),
    });
    final deadHost = <WebSocket>[];
    for (final ws in _hostSockets) {
      try {
        ws.add(msg);
      } catch (_) {
        deadHost.add(ws);
      }
    }
    for (final d in deadHost) {
      _hostSockets.remove(d);
    }
    for (final sockets in _workspaceSockets.values) {
      final dead = <WebSocket>[];
      for (final ws in sockets) {
        try {
          ws.add(msg);
        } catch (_) {
          dead.add(ws);
        }
      }
      for (final d in dead) {
        sockets.remove(d);
      }
    }
  }

  /// Broadcasts workspace list changes (create / edit / delete) to all
  /// connected same-origin Host Web Panel clients (`/api/v1/host/ws`).
  void broadcastHostWorkspacesChanged({WebSocket? exclude}) {
    if (_hostSockets.isEmpty) return;
    final msg = jsonEncode({
      'type': 'host_workspaces_changed',
      'ts': DateTime.now().toUtc().toIso8601String(),
    });
    final dead = <WebSocket>[];
    for (final ws in _hostSockets) {
      if (ws == exclude) continue;
      try {
        ws.add(msg);
      } catch (_) {
        dead.add(ws);
      }
    }
    for (final d in dead) {
      _hostSockets.remove(d);
    }
  }

  /// Broadcasts a real-time change notification over WebSocket to all remote
  /// clients subscribed to [workspaceId] so they pull fresh state immediately.
  void broadcastWorkspaceChanged(String workspaceId, {String reason = 'updated'}) {
    final sockets = _workspaceSockets[workspaceId];
    if (sockets == null || sockets.isEmpty) return;
    final msg = jsonEncode({
      'type': 'workspace_changed',
      'workspaceId': workspaceId,
      'reason': reason,
      'ts': DateTime.now().toUtc().toIso8601String(),
    });
    final dead = <WebSocket>[];
    for (final ws in sockets) {
      try {
        ws.add(msg);
      } catch (_) {
        dead.add(ws);
      }
    }
    for (final d in dead) {
      sockets.remove(d);
    }
  }

  /// Broadcasts an ephemeral live streaming delta (thinking/text tokens +
  /// start timestamp) over WebSocket to all subscribed clients on [workspaceId].
  void broadcastWorkspaceStreamDelta(
    String workspaceId,
    Map<String, dynamic> payload, {
    WebSocket? exclude,
  }) {
    final sockets = _workspaceSockets[workspaceId];
    if (sockets == null || sockets.isEmpty) return;
    final msg = jsonEncode({
      'type': 'agent_stream_delta',
      ...payload,
      'workspaceId': workspaceId,
    });
    final dead = <WebSocket>[];
    for (final ws in sockets) {
      if (ws == exclude) continue;
      try {
        ws.add(msg);
      } catch (_) {
        dead.add(ws);
      }
    }
    for (final d in dead) {
      sockets.remove(d);
    }
  }

  List<String> get configuredOAuthProviders => [
    if (googleClientId.trim().isNotEmpty && googleClientSecret.trim().isNotEmpty)
      'google',
    if (githubClientId.trim().isNotEmpty && githubClientSecret.trim().isNotEmpty)
      'github',
  ];

  int get boundPort => _server?.port ?? port;
  String get databaseEngine => _store?.engineName ?? 'uninitialized';

  static String generateToken([int byteLength = 24]) {
    final rng = Random.secure();
    final bytes = List<int>.generate(byteLength, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Loads key=value pairs from `.env` files (if present) merged with
  /// [Platform.environment] (OS environment variables take precedence).
  static Map<String, String> loadEnv([List<String> dotEnvPaths = const []]) {
    final merged = <String, String>{};
    for (final path in dotEnvPaths) {
      final f = File(path);
      if (!f.existsSync()) continue;
      for (final rawLine in f.readAsLinesSync()) {
        final line = rawLine.trim();
        if (line.isEmpty || line.startsWith('#')) continue;
        final eq = line.indexOf('=');
        if (eq <= 0) continue;
        final key = line.substring(0, eq).trim();
        var val = line.substring(eq + 1).trim();
        if ((val.startsWith('"') && val.endsWith('"')) ||
            (val.startsWith("'") && val.endsWith("'"))) {
          val = val.substring(1, val.length - 1);
        }
        if (key.isNotEmpty && val.isNotEmpty) {
          merged[key] = val;
        }
      }
    }
    for (final e in Platform.environment.entries) {
      if (e.value.trim().isNotEmpty) {
        merged[e.key] = e.value;
      }
    }
    return merged;
  }

  static String sha256Hex(String input) =>
      sha256.convert(utf8.encode(input)).toString();

  /// Iterated HMAC-SHA256 password hash (salted, 20,000 rounds, pure Dart).
  static String hashPassword(String password, String salt) {
    final key = utf8.encode(password);
    var digest = Hmac(sha256, key).convert(utf8.encode(salt)).bytes;
    for (var i = 0; i < 20000; i++) {
      digest = Hmac(sha256, key).convert(digest).bytes;
    }
    return base64UrlEncode(digest);
  }

  /// Offloads 20,000-round password hashing off the UI/server isolate so
  /// embedded Desktop host logins never stall Flutter frame rendering.
  static Future<String> hashPasswordAsync(String password, String salt) =>
      Isolate.run(() => hashPassword(password, salt));

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// CLI helper: resets the admin password directly in SQLite or PostgreSQL
  /// and revokes all active sessions.
  static Future<bool> resetPasswordInDatabase({
    required Directory dataDir,
    required String newPassword,
    String databaseUrl = '',
  }) async {
    if (newPassword.length < 8) {
      throw ArgumentError('Password must be at least 8 characters.');
    }
    final store = await AnticServerStore.open(
      dataDir: dataDir,
      databaseUrl: databaseUrl,
    );
    try {
      final admin = await store.getAdminUser();
      if (admin == null) return false;
      final salt = generateToken(16);
      await store.upsertAdminUser(
        name: admin['name']?.toString() ?? 'Admin',
        email: admin['email']?.toString() ?? '',
        salt: salt,
        passwordHash: hashPassword(newPassword, salt),
      );
      await store.deleteAllSessions();
      return true;
    } finally {
      await store.close();
    }
  }

  Future<bool> get isSetupRequired async =>
      !allowUnauthenticated && (await _store!.getAdminUser()) == null;

  Future<void> start() async {
    await dataDir.create(recursive: true);
    await Directory('${dataDir.path}${Platform.pathSeparator}workspaces')
        .create(recursive: true);
    _store = storeOverride ??
        await AnticServerStore.open(
          dataDir: dataDir,
          databaseUrl: databaseUrl,
        );

    // Sync owner credentials from host Desktop app if provided (ensures
    // identical login between ANTIC Desktop and its embedded Local Server).
    final synced = syncedOwnerRecord;
    if (synced != null &&
        (synced['email']?.toString() ?? '').isNotEmpty &&
        (synced['salt']?.toString() ?? '').isNotEmpty &&
        (synced['passwordHash']?.toString() ?? '').isNotEmpty) {
      await _store!.upsertAdminUser(
        name: (synced['name']?.toString() ?? '').trim().isNotEmpty
            ? synced['name'].toString().trim()
            : 'Admin',
        email: synced['email'].toString().trim(),
        salt: synced['salt'].toString(),
        passwordHash: synced['passwordHash'].toString(),
        mustChangePassword: false,
      );
    }

    // Hybrid Mode A: Seed initial admin from env vars if no owner exists yet.
    // Marks mustChangePassword=true so first login forces credential rotation
    // into the database; subsequent boots use the DB credentials directly.
    if (seedAdminEmail.trim().isNotEmpty &&
        seedAdminPassword.trim().isNotEmpty &&
        await _store!.getAdminUser() == null) {
      if (seedAdminPassword.trim().length < 8) {
        if (storeOverride == null) {
          await _store?.close();
        }
        _store = null;
        throw StateError(
          'ANTIC_ADMIN_PASSWORD must be at least 8 characters on first deploy.',
        );
      }
      final salt = generateToken(16);
      await _store!.upsertAdminUser(
        name: seedAdminName.trim().isNotEmpty ? seedAdminName.trim() : 'Admin',
        email: seedAdminEmail.trim(),
        salt: salt,
        passwordHash: hashPassword(seedAdminPassword.trim(), salt),
        mustChangePassword: true,
      );
    }

    // Security guard: on headless/Docker/VPS deploys, refuse to open any port
    // if no admin account exists in DB and no bootstrap env credentials were
    // supplied, preventing anyone from hijacking an unauthenticated setup page.
    if (requireEnvAdminOnFirstBoot &&
        !allowUnauthenticated &&
        await _store!.getAdminUser() == null) {
      if (storeOverride == null) {
        await _store?.close();
      }
      _store = null;
      throw StateError(
        'Refusing to start ANTIC Server without admin credentials.\n'
        'Set ANTIC_ADMIN_EMAIL and ANTIC_ADMIN_PASSWORD (min 8 chars) in .env '
        'or your deployment Environment Variables before first deploy.',
      );
    }

    _server = await HttpServer.bind(host, port, shared: true);
    // Disable Dart's default 120s idleTimeout so long-lived LLM NDJSON/SSE
    // streams and WebSocket connections are never closed prematurely.
    _server!.idleTimeout = null;
    unawaited(_serveLoop(_server!));
  }

  Future<void> stop() async {
    final allSockets = [
      for (final set in _workspaceSockets.values) ...set,
      ..._hostSockets,
    ];
    _workspaceSockets.clear();
    _hostSockets.clear();
    for (final ws in allSockets) {
      try {
        await ws.close();
      } catch (_) {}
    }
    await _headlessProvisioner?.dispose();
    _headlessProvisioner = null;
    await _server?.close(force: true);
    _server = null;
    _proxyClient.close(force: true);
    if (storeOverride == null) {
      await _store?.close();
    }
    _store = null;
  }

  Future<void> _serveLoop(HttpServer server) async {
    await for (final req in server) {
      unawaited(_handleRequest(req));
    }
  }

  void _applyCors(HttpRequest req, HttpResponse res) {
    final reqOrigin = req.headers.value('origin')?.trim() ?? '';
    if (corsOrigins.isEmpty) {
      res.headers.set('Access-Control-Allow-Origin', '*');
    } else if (reqOrigin.isNotEmpty &&
        corsOrigins.any((o) => o == '*' || o == reqOrigin)) {
      res.headers.set('Access-Control-Allow-Origin', reqOrigin);
      res.headers.set('Access-Control-Allow-Credentials', 'true');
      res.headers.set('Vary', 'Origin');
    }
    res.headers.set(
      'Access-Control-Allow-Methods',
      'GET, POST, PUT, PATCH, DELETE, OPTIONS',
    );
    res.headers.set(
      'Access-Control-Allow-Headers',
      'Accept, Authorization, Cache-Control, Content-Type, Range, X-Antic-Token',
    );
    res.headers.set(
      'Access-Control-Expose-Headers',
      'Accept-Ranges, Content-Length, Content-Range',
    );
  }

  String _clientIp(HttpRequest req) {
    final peer = req.connectionInfo?.remoteAddress.address ?? 'unknown';
    final isTrustedProxy =
        peer == '127.0.0.1' ||
        peer == '::1' ||
        peer.startsWith('10.') ||
        peer.startsWith('192.168.') ||
        peer.startsWith('172.');
    if (isTrustedProxy) {
      final fwd = req.headers.value('x-forwarded-for')?.trim() ?? '';
      if (fwd.isNotEmpty) return fwd.split(',').first.trim();
    }
    return peer;
  }

  bool _isHttpsRequest(HttpRequest req) {
    final proto = req.headers.value('x-forwarded-proto')?.toLowerCase() ?? '';
    return proto == 'https' || req.requestedUri.scheme == 'https';
  }

  String? _extractRawToken(HttpRequest req) {
    for (final c in req.cookies) {
      if (c.name == 'antic_session' && c.value.isNotEmpty) return c.value;
    }
    final headerToken = req.headers.value('x-antic-token')?.trim() ?? '';
    if (headerToken.isNotEmpty) return headerToken;
    final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
    if (auth.startsWith('Bearer ')) {
      final t = auth.substring(7).trim();
      if (t.isNotEmpty) return t;
    }
    return null;
  }

  Future<Map<String, dynamic>?> _activeSessionFor(HttpRequest req) async {
    final raw = _extractRawToken(req);
    if (raw == null) return null;
    return _store!.findValidSessionByHash(sha256Hex(raw));
  }

  Future<bool> _isAuthorized(HttpRequest req) async {
    if (allowUnauthenticated) return true;
    final raw = _extractRawToken(req);
    if (raw == null) return false;

    final hash = sha256Hex(raw);
    if (await _store!.findValidSessionByHash(hash) != null) return true;

    if (await _store!.findApiTokenByHash(hash) != null) {
      unawaited(_store!.touchApiToken(hash));
      return true;
    }

    if (accessToken.isNotEmpty && _constantTimeEquals(raw, accessToken)) {
      return true;
    }
    return false;
  }

  Future<String> _createSession({
    required HttpRequest req,
    required String email,
    required String name,
  }) async {
    final rawToken = generateToken(32);
    final hash = sha256Hex(rawToken);
    final now = DateTime.now().toUtc();
    await _store!.insertSession({
      'id': 'sess-${generateToken(8)}',
      'tokenHash': hash,
      'email': email,
      'name': name,
      'ip': _clientIp(req),
      'userAgent': req.headers.value(HttpHeaders.userAgentHeader) ?? '',
      'createdAt': now.toIso8601String(),
      'expiresAt': now.add(const Duration(days: 7)).toIso8601String(),
    });
    return rawToken;
  }

  void _setSessionCookie(HttpRequest req, HttpResponse res, String rawToken) {
    final secure = _isHttpsRequest(req);
    final maxAge = const Duration(days: 7).inSeconds;
    res.headers.add(
      HttpHeaders.setCookieHeader,
      'antic_session=$rawToken; Path=/; HttpOnly; SameSite=Lax; Max-Age=$maxAge'
      '${secure ? '; Secure' : ''}',
    );
  }

  void _clearSessionCookie(HttpRequest req, HttpResponse res) {
    final secure = _isHttpsRequest(req);
    res.headers.add(
      HttpHeaders.setCookieHeader,
      'antic_session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0'
      '${secure ? '; Secure' : ''}',
    );
  }

  Future<void> _sendJsonEncoded(
    HttpResponse res,
    int statusCode,
    String encodedJson,
  ) async {
    res.statusCode = statusCode;
    res.headers.contentType = ContentType.json;
    res.headers.set(
      HttpHeaders.cacheControlHeader,
      'no-store, no-cache, must-revalidate',
    );
    res.write(encodedJson);
    await res.close();
  }

  Future<void> _sendJson(
    HttpResponse res,
    int statusCode,
    Object payload,
  ) async {
    res.statusCode = statusCode;
    res.headers.contentType = ContentType.json;
    res.headers.set(
      HttpHeaders.cacheControlHeader,
      'no-store, no-cache, must-revalidate',
    );
    res.headers.set(HttpHeaders.pragmaHeader, 'no-cache');
    res.write(jsonEncode(payload));
    await res.close();
  }

  Future<void> _handleRequest(HttpRequest req) async {
    final res = req.response;
    final isWsUpgrade = WebSocketTransformer.isUpgradeRequest(req);
    if (!isWsUpgrade) {
      _applyCors(req, res);
    }

    if (req.method == 'OPTIONS') {
      res.statusCode = HttpStatus.noContent;
      await res.close();
      return;
    }

    final path = req.uri.path;

    try {
      // 1. Unauthenticated healthcheck for Docker / Dokploy / Traefik / Caddy
      if (path == '/api/v1/health' && req.method == 'GET') {
        final admin = await _store!.getAdminUser();
        await _sendJson(res, HttpStatus.ok, {
          'status': 'ok',
          'service': 'antic-server',
          'version': '0.1.0',
          'os': Platform.operatingSystem,
          'databaseEngine': _store!.engineName,
          'uptimeSeconds':
              DateTime.now().toUtc().difference(_startedAt).inSeconds,
          'setupRequired': !allowUnauthenticated && admin == null,
          'webUiAvailable': await File(
            '${webDir.path}${Platform.pathSeparator}index.html',
          ).exists(),
          'ollamaConfigured': _effectiveOllamaHost.isNotEmpty,
          'comfyUiConfigured': _effectiveComfyUiHost.isNotEmpty,
        });
        return;
      }

      // 2. Public Auth endpoints
      if (path == '/api/v1/auth/status' && req.method == 'GET') {
        final admin = await _store!.getAdminUser();
        final sess = await _activeSessionFor(req);
        final passkeys = await _store!.listPasskeys();
        await _sendJson(res, HttpStatus.ok, {
          'setupRequired': !allowUnauthenticated && admin == null,
          'authenticated': await _isAuthorized(req),
          'mustChangePassword':
              !allowUnauthenticated && admin?['mustChangePassword'] == true,
          'databaseEngine': _store!.engineName,
          'oauthProviders': configuredOAuthProviders,
          'hasPasskeys': passkeys.isNotEmpty,
          if (sess != null)
            'user': {'name': sess['name'], 'email': sess['email']},
        });
        return;
      }

      // 2b. OAuth 2.0 (Google & GitHub)
      if ((path == '/api/v1/auth/oauth/google' ||
              path == '/api/v1/auth/oauth/github') &&
          req.method == 'GET') {
        await _handleOAuthStart(req, res, path.split('/').last);
        return;
      }

      if ((path == '/api/v1/auth/oauth/google/callback' ||
              path == '/api/v1/auth/oauth/github/callback') &&
          req.method == 'GET') {
        final provider = path.contains('/google/') ? 'google' : 'github';
        await _handleOAuthCallback(req, res, provider);
        return;
      }

      // 2c. Passkey (WebAuthn / FIDO2) public login endpoints
      if (path == '/api/v1/auth/passkey/login/options' && req.method == 'POST') {
        await _handlePasskeyLoginOptions(req, res);
        return;
      }

      if (path == '/api/v1/auth/passkey/login/verify' && req.method == 'POST') {
        await _handlePasskeyLoginVerify(req, res);
        return;
      }

      if (path == '/api/v1/auth/setup' && req.method == 'POST') {
        if (await _store!.getAdminUser() != null) {
          await _sendJson(res, HttpStatus.conflict, {
            'error': 'Admin account is already configured. Please sign in.',
          });
          return;
        }
        final rawBody = await utf8.decoder.bind(req).join();
        final body = jsonDecode(rawBody) as Map<String, dynamic>;
        final name = (body['name']?.toString() ?? '').trim();
        final email = (body['email']?.toString() ?? '').trim().toLowerCase();
        final password = body['password']?.toString() ?? '';
        if (name.isEmpty || !email.contains('@') || password.length < 8) {
          await _sendJson(res, HttpStatus.badRequest, {
            'error':
                'Provide a valid name, email address, and password (at least 8 characters).',
          });
          return;
        }
        final salt = generateToken(16);
        final pwHash = await hashPasswordAsync(password, salt);
        await _store!.upsertAdminUser(
          name: name,
          email: email,
          salt: salt,
          passwordHash: pwHash,
        );
        final rawToken = await _createSession(
          req: req,
          email: email,
          name: name,
        );
        _setSessionCookie(req, res, rawToken);
        await _sendJson(res, HttpStatus.created, {
          'authenticated': true,
          'token': rawToken,
          'user': {'name': name, 'email': email},
        });
        return;
      }

      if (path == '/api/v1/auth/login' && req.method == 'POST') {
        final ip = _clientIp(req);
        final now = DateTime.now().toUtc();
        if (_loginFailures.length > 256) {
          _loginFailures.removeWhere(
            (_, t) =>
                (t.lockedUntil == null || !t.lockedUntil!.isAfter(now)) &&
                t.attempts < 5,
          );
        }
        final tracker = _loginFailures[ip];
        if (tracker != null &&
            tracker.lockedUntil != null &&
            tracker.lockedUntil!.isAfter(now)) {
          final retrySec = tracker.lockedUntil!.difference(now).inSeconds;
          res.headers.set('Retry-After', '$retrySec');
          await _sendJson(res, HttpStatus.tooManyRequests, {
            'error':
                'Too many failed login attempts. Try again in ${(retrySec / 60).ceil()} minute(s).',
            'retryAfterSeconds': retrySec,
          });
          return;
        }

        final admin = await _store!.getAdminUser();
        if (admin == null) {
          await _sendJson(res, HttpStatus.preconditionRequired, {
            'error': 'Server setup required before signing in.',
            'setupRequired': true,
          });
          return;
        }
        final rawBody = await utf8.decoder.bind(req).join();
        final body = jsonDecode(rawBody) as Map<String, dynamic>;
        final email = (body['email']?.toString() ?? '').trim().toLowerCase();
        final password = body['password']?.toString() ?? '';
        final expectedEmail = admin['email']?.toString() ?? '';
        final salt = admin['salt']?.toString() ?? '';
        final expectedHash = admin['passwordHash']?.toString() ?? '';
        final candidateHash = await hashPasswordAsync(password, salt);

        if (!_constantTimeEquals(email, expectedEmail) ||
            !_constantTimeEquals(candidateHash, expectedHash)) {
          final prev = (tracker?.lockedUntil != null &&
                  !tracker!.lockedUntil!.isAfter(now))
              ? 0
              : (tracker?.attempts ?? 0);
          final nextAttempts = prev + 1;
          final lockedUntil = nextAttempts >= maxFailedLoginAttempts
              ? now.add(lockoutDuration)
              : null;
          _loginFailures[ip] = (
            attempts: nextAttempts,
            lockedUntil: lockedUntil,
          );
          await _sendJson(res, HttpStatus.unauthorized, {
            'error': 'Invalid email or password.',
            'remainingAttempts': (maxFailedLoginAttempts - nextAttempts)
                .clamp(0, maxFailedLoginAttempts),
          });
          return;
        }

        _loginFailures.remove(ip);
        final name = admin['name']?.toString() ?? 'Admin';
        final rawToken = await _createSession(
          req: req,
          email: expectedEmail,
          name: name,
        );
        _setSessionCookie(req, res, rawToken);
        await _sendJson(res, HttpStatus.ok, {
          'authenticated': true,
          'mustChangePassword': admin['mustChangePassword'] == true,
          'token': rawToken,
          'user': {'name': name, 'email': expectedEmail},
        });
        return;
      }

      if (path == '/api/v1/auth/logout' && req.method == 'POST') {
        final raw = _extractRawToken(req);
        if (raw != null) {
          await _store!.deleteSessionByHash(sha256Hex(raw));
        }
        _clearSessionCookie(req, res);
        await _sendJson(res, HttpStatus.ok, {'authenticated': false});
        return;
      }

      // 2d. Real-time Host Web Panel WebSocket (`/api/v1/host/ws`)
      if (path == '/api/v1/host/ws') {
        await _handleHostWebSocket(req);
        return;
      }

      // 2e. Real-time Workspace Sync WebSocket (`/api/v1/workspaces/<id>/ws`)
      if (path.startsWith('/api/v1/workspaces/') && path.endsWith('/ws')) {
        final wsId = Uri.decodeComponent(
          path.substring(
            '/api/v1/workspaces/'.length,
            path.length - '/ws'.length,
          ),
        );
        await _handleWorkspaceWebSocket(req, wsId);
        return;
      }

      // 3. Protected API endpoints
      if (path.startsWith('/api/')) {
        if (!await _isAuthorized(req)) {
          final setupNeeded = await isSetupRequired;
          await _sendJson(res, HttpStatus.unauthorized, {
            'error': setupNeeded
                ? 'First-run setup required. Open the web panel to create the admin account.'
                : 'Unauthorized',
            'setupRequired': setupNeeded,
          });
          return;
        }

        // Enforce first-login password rotation server-side on non-auth APIs
        // (static API tokens / headless automation bypass interactive rotation).
        if (!path.startsWith('/api/v1/auth/')) {
          final session = await _activeSessionFor(req);
          if (session != null) {
            final admin = await _store!.getAdminUser();
            if (admin != null && admin['mustChangePassword'] == true) {
              await _sendJson(res, HttpStatus.forbidden, {
                'error':
                    'Password rotation required before accessing API endpoints.',
                'mustChangePassword': true,
              });
              return;
            }
          }
        }

        if (path == '/api/v1/auth/change-password' && req.method == 'POST') {
          final admin = await _store!.getAdminUser();
          if (admin == null) {
            await _sendJson(res, HttpStatus.preconditionRequired, {
              'error': 'No admin account configured.',
            });
            return;
          }
          final rawBody = await utf8.decoder.bind(req).join();
          final body = jsonDecode(rawBody) as Map<String, dynamic>;
          final currentPw = body['currentPassword']?.toString() ?? '';
          final newPw = body['newPassword']?.toString() ?? '';
          if (newPw.length < 8) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'New password must be at least 8 characters.',
            });
            return;
          }
          final curHash = await hashPasswordAsync(
            currentPw,
            admin['salt']?.toString() ?? '',
          );
          if (!_constantTimeEquals(
            curHash,
            admin['passwordHash']?.toString() ?? '',
          )) {
            await _sendJson(res, HttpStatus.unauthorized, {
              'error': 'Current password is incorrect.',
            });
            return;
          }
          final newName = (body['newName']?.toString() ?? '').trim();
          final newEmail = (body['newEmail']?.toString() ?? '')
              .trim()
              .toLowerCase();
          final finalName = newName.isNotEmpty
              ? newName
              : (admin['name']?.toString() ?? 'Admin');
          final finalEmail = newEmail.contains('@')
              ? newEmail
              : (admin['email']?.toString() ?? '');
          final newSalt = generateToken(16);
          final newHash = await hashPasswordAsync(newPw, newSalt);
          await _store!.upsertAdminUser(
            name: finalName,
            email: finalEmail,
            salt: newSalt,
            passwordHash: newHash,
            mustChangePassword: false,
          );
          final currentRaw = _extractRawToken(req);
          await _store!.deleteSessionsExceptHash(
            currentRaw != null ? sha256Hex(currentRaw) : null,
          );
          await _sendJson(res, HttpStatus.ok, {
            'changed': true,
            'mustChangePassword': false,
            'user': {'name': finalName, 'email': finalEmail},
          });
          return;
        }

        if (path == '/api/v1/auth/sessions' && req.method == 'GET') {
          final sessions = await _store!.listValidSessions();
          await _sendJson(res, HttpStatus.ok, {'sessions': sessions});
          return;
        }

        if (path == '/api/v1/auth/logout-all' && req.method == 'POST') {
          await _store!.deleteAllSessions();
          _clearSessionCookie(req, res);
          await _sendJson(res, HttpStatus.ok, {'revokedAll': true});
          return;
        }

        if (path == '/api/v1/auth/passkeys' && req.method == 'GET') {
          final list = await _store!.listPasskeys();
          await _sendJson(res, HttpStatus.ok, {'passkeys': list});
          return;
        }

        if (path == '/api/v1/auth/passkey/register/options' &&
            req.method == 'POST') {
          await _handlePasskeyRegisterOptions(req, res);
          return;
        }

        if (path == '/api/v1/auth/passkey/register/verify' &&
            req.method == 'POST') {
          await _handlePasskeyRegisterVerify(req, res);
          return;
        }

        if (path.startsWith('/api/v1/auth/passkeys/') &&
            req.method == 'DELETE') {
          final id = Uri.decodeComponent(
            path.substring('/api/v1/auth/passkeys/'.length).trim(),
          );
          final ok = await _store!.deletePasskeyById(id);
          if (!ok) {
            await _sendJson(res, HttpStatus.notFound, {
              'error': 'Passkey "$id" not found.',
            });
            return;
          }
          await _sendJson(res, HttpStatus.ok, {'revoked': id});
          return;
        }

        if (path == '/api/v1/auth/tokens' && req.method == 'GET') {
          final tokens = await _store!.listApiTokens();
          await _sendJson(res, HttpStatus.ok, {
            'accessToken': accessToken,
            'tokens': tokens,
          });
          return;
        }

        if (path == '/api/v1/auth/tokens' && req.method == 'POST') {
          final rawBody = await utf8.decoder.bind(req).join();
          final body = rawBody.trim().isEmpty
              ? <String, dynamic>{}
              : (jsonDecode(rawBody) as Map<String, dynamic>);
          final name = (body['name']?.toString() ?? '').trim();
          if (name.isEmpty) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Field "name" is required.',
            });
            return;
          }
          final rawPat = 'antic_${generateToken(28)}';
          final id = 'tok-${generateToken(8)}';
          final createdAt = DateTime.now().toUtc().toIso8601String();
          await _store!.insertApiToken({
            'id': id,
            'name': name,
            'prefix': rawPat.substring(0, 12),
            'tokenHash': sha256Hex(rawPat),
            'createdAt': createdAt,
            'lastUsedAt': null,
          });
          await _sendJson(res, HttpStatus.created, {
            'id': id,
            'name': name,
            'prefix': rawPat.substring(0, 12),
            'token': rawPat,
            'createdAt': createdAt,
          });
          return;
        }

        if (path.startsWith('/api/v1/auth/tokens/') && req.method == 'DELETE') {
          final targetId = path.substring('/api/v1/auth/tokens/'.length).trim();
          final deleted = await _store!.deleteApiTokenById(targetId);
          if (!deleted) {
            await _sendJson(res, HttpStatus.notFound, {
              'error': 'Token "$targetId" not found.',
            });
            return;
          }
          await _sendJson(res, HttpStatus.ok, {'revoked': targetId});
          return;
        }

        if (path == '/api/v1/server/info' && req.method == 'GET') {
          final workspaces = onListWorkspaces != null
              ? await onListWorkspaces!()
              : await _store!.listWorkspaces();
          await _sendJson(res, HttpStatus.ok, {
            'service': 'antic-server',
            'version': '0.1.0',
            'os': Platform.operatingSystem,
            'osVersion': Platform.operatingSystemVersion,
            'processors': Platform.numberOfProcessors,
            'databaseEngine': _store!.engineName,
            'dataDir': dataDir.path,
            'workspaceCount': workspaces.length,
            'ollamaHost': _effectiveOllamaHost.isNotEmpty ? '/api/v1/proxy/ollama' : '',
            'comfyUiHost': _effectiveComfyUiHost.isNotEmpty ? '/api/v1/proxy/comfyui' : '',
            'hostExecution':
                onExecutePlaygroundTurn != null || onExecuteAgentTurn != null,
          });
          return;
        }

        if (path == '/api/v1/provisioning/status' && req.method == 'GET') {
          await _sendJson(res, HttpStatus.ok, {
            'service': 'antic',
            'apiVersion': 1,
            'provisioningAuthorized': true,
          });
          return;
        }

        if (path.startsWith('/api/v1/workspaces/') &&
            (path.endsWith('/execute-playground') ||
                path.endsWith('/execute-agent') ||
                path.endsWith('/execute-cancel')) &&
            req.method == 'POST') {
          final isPlayground = path.endsWith('/execute-playground');
          final isAgent = path.endsWith('/execute-agent');
          final suffix = isPlayground
              ? '/execute-playground'
              : (isAgent ? '/execute-agent' : '/execute-cancel');
          final wsId = Uri.decodeComponent(
            path.substring(
              '/api/v1/workspaces/'.length,
              path.length - suffix.length,
            ),
          ).trim();
          if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(wsId)) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Invalid workspace ID.',
            });
            return;
          }
          final rawBody = await utf8.decoder.bind(req).join();
          final body = rawBody.trim().isEmpty
              ? <String, dynamic>{}
              : (jsonDecode(rawBody) as Map<String, dynamic>);
          if (isPlayground) {
            if (onExecutePlaygroundTurn == null) {
              await _sendJson(res, HttpStatus.notImplemented, {
                'error': 'Host-side playground execution is not active on this server.',
              });
              return;
            }
            final result = await onExecutePlaygroundTurn!(wsId, body);
            await _sendJson(res, HttpStatus.accepted, {
              'service': 'antic',
              'apiVersion': 1,
              'accepted': true,
              ...result,
            });
            return;
          }
          if (isAgent) {
            if (onExecuteAgentTurn == null) {
              await _sendJson(res, HttpStatus.notImplemented, {
                'error': 'Host-side agent execution is not active on this server.',
              });
              return;
            }
            final result = await onExecuteAgentTurn!(wsId, body);
            await _sendJson(res, HttpStatus.accepted, {
              'service': 'antic',
              'apiVersion': 1,
              'accepted': true,
              ...result,
            });
            return;
          }
          final cancelled = onCancelHostExecution != null
              ? await onCancelHostExecution!(wsId, body)
              : false;
          await _sendJson(res, HttpStatus.ok, {
            'service': 'antic',
            'apiVersion': 1,
            'cancelled': cancelled,
          });
          return;
        }

        // Global pricing rates endpoint (`/api/v1/usage/pricing`)
        if (path == '/api/v1/usage/pricing' &&
            (req.method == 'GET' || req.method == 'POST')) {
          Map<String, dynamic>? body;
          if (req.method == 'POST') {
            final rawBody = await utf8.decoder.bind(req).join();
            body = rawBody.trim().isEmpty
                ? <String, dynamic>{}
                : (jsonDecode(rawBody) as Map<String, dynamic>);
          }
          if (onUsageApi != null) {
            final result = await onUsageApi!(
              workspaceId: null,
              method: req.method,
              subPath: 'pricing',
              query: req.uri.queryParameters,
              body: body,
            );
            await _sendJson(res, result.statusCode, {
              'service': 'antic',
              'apiVersion': 1,
              ...result.body,
            });
            return;
          }
          await _handleHeadlessUsageApi(
            res: res,
            wsId: null,
            method: req.method,
            subPath: 'pricing',
            query: req.uri.queryParameters,
            body: body,
          );
          return;
        }

        // Workspace AI Usage endpoints (`/api/v1/workspaces/<wsId>/usage/...`)
        if (path.startsWith('/api/v1/workspaces/')) {
          final rest = path.substring('/api/v1/workspaces/'.length);
          final slashIdx = rest.indexOf('/');
          if (slashIdx > 0) {
            final wsId = Uri.decodeComponent(rest.substring(0, slashIdx)).trim();
            final sub = rest.substring(slashIdx + 1);
            if (sub.startsWith('usage/')) {
              if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(wsId)) {
                await _sendJson(res, HttpStatus.badRequest, {
                  'error': 'Invalid workspace ID.',
                });
                return;
              }
              Map<String, dynamic>? body;
              if (req.method == 'POST' ||
                  req.method == 'PUT' ||
                  req.method == 'PATCH') {
                final rawBody = await utf8.decoder.bind(req).join();
                body = rawBody.trim().isEmpty
                    ? <String, dynamic>{}
                    : (jsonDecode(rawBody) as Map<String, dynamic>);
              }
              final subPath = sub.substring('usage/'.length);
              if (onUsageApi != null) {
                final result = await onUsageApi!(
                  workspaceId: wsId,
                  method: req.method,
                  subPath: subPath,
                  query: req.uri.queryParameters,
                  body: body,
                );
                if (req.method != 'GET' &&
                    result.statusCode >= 200 &&
                    result.statusCode < 300) {
                  broadcastWorkspaceChanged(wsId, reason: 'usage_api');
                }
                await _sendJson(res, result.statusCode, {
                  'service': 'antic',
                  'apiVersion': 1,
                  ...result.body,
                });
                return;
              }
              await _handleHeadlessUsageApi(
                res: res,
                wsId: wsId,
                method: req.method,
                subPath: subPath,
                query: req.uri.queryParameters,
                body: body,
              );
              return;
            }
          }
        }

        if (path.startsWith('/api/v1/workspaces/') && path.endsWith('/sync')) {
          final wsId = Uri.decodeComponent(
            path.substring(
              '/api/v1/workspaces/'.length,
              path.length - '/sync'.length,
            ),
          ).trim();
          if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(wsId)) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Invalid workspace ID.',
            });
            return;
          }
          final snapshotFile = File(
            '${dataDir.path}${Platform.pathSeparator}workspaces${Platform.pathSeparator}$wsId${Platform.pathSeparator}snapshot.json',
          );
          if (req.method == 'GET') {
            if (onExportWorkspaceSync != null) {
              final data = await onExportWorkspaceSync!(wsId);
              final envelope = <String, dynamic>{
                'service': 'antic',
                'apiVersion': 1,
                ...data,
              };
              final encoded = await _encodeJsonOffThread(envelope);
              await _sendJsonEncoded(res, HttpStatus.ok, encoded);
              return;
            }
            if (await snapshotFile.exists()) {
              final rawFile = await _serializedSnapshotIo(
                wsId,
                () => snapshotFile.readAsString(),
              );
              final encoded = rawFile.length > 65536
                  ? await _wrapSnapshotJsonOffThread(rawFile)
                  : jsonEncode({
                      'service': 'antic',
                      'apiVersion': 1,
                      ...(jsonDecode(rawFile) as Map),
                    });
              await _sendJsonEncoded(res, HttpStatus.ok, encoded);
              return;
            }
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'apiVersion': 1,
              'workspaceId': wsId,
              'agents': const <Object>[],
              'relationships': const <Object>[],
              'agentResources': const <String, Object>{},
              'providers': const <Object>[],
              'models': const <Object>[],
              'playgroundConversations': const <Object>[],
              'studioPrefs': const <String, Object>{},
            });
            return;
          }
          if (req.method == 'PUT' || req.method == 'POST') {
            final rawBody = await utf8.decoder.bind(req).join();
            final body = rawBody.trim().isEmpty
                ? <String, dynamic>{}
                : (rawBody.length > 65536
                      ? await _decodeJsonMapOffThread(rawBody)
                      : (jsonDecode(rawBody) as Map<String, dynamic>));
            if (onImportWorkspaceSync != null) {
              await onImportWorkspaceSync!(wsId, body);
            } else {
              final serialized = rawBody.length > 65536
                  ? await _encodeJsonOffThread(body)
                  : jsonEncode(body);
              await _serializedSnapshotIo(wsId, () async {
                await snapshotFile.parent.create(recursive: true);
                final tmpFile = File(
                  '${snapshotFile.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
                );
                await tmpFile.writeAsString(serialized, flush: true);
                try {
                  await tmpFile.rename(snapshotFile.path);
                } catch (_) {
                  await snapshotFile.writeAsString(serialized, flush: true);
                  try {
                    if (await tmpFile.exists()) await tmpFile.delete();
                  } catch (_) {}
                }
              });
            }
            broadcastWorkspaceChanged(wsId, reason: 'sync_put');
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'apiVersion': 1,
              'synced': true,
            });
            return;
          }
        }

        if (path.startsWith('/api/v1/workspaces/') && path.endsWith('/agents')) {
          final wsId = Uri.decodeComponent(
            path.substring(
              '/api/v1/workspaces/'.length,
              path.length - '/agents'.length,
            ),
          ).trim();
          if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(wsId)) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Invalid workspace ID.',
            });
            return;
          }
          final agentsFile = File(
            '${dataDir.path}${Platform.pathSeparator}workspaces${Platform.pathSeparator}$wsId${Platform.pathSeparator}agents.json',
          );
          if (req.method == 'GET') {
            if (onGetWorkspaceAgents != null) {
              final data = await onGetWorkspaceAgents!(wsId);
              await _sendJson(res, HttpStatus.ok, {
                'service': 'antic',
                'apiVersion': 1,
                ...data,
              });
            } else if (await agentsFile.exists()) {
              final decoded =
                  jsonDecode(await agentsFile.readAsString()) as Map;
              await _sendJson(res, HttpStatus.ok, {
                'service': 'antic',
                'apiVersion': 1,
                ...decoded,
              });
            } else {
              await _sendJson(res, HttpStatus.ok, {
                'service': 'antic',
                'apiVersion': 1,
                'agents': const <Object>[],
                'relationships': const <Object>[],
              });
            }
            return;
          }
          if (req.method == 'PUT' || req.method == 'POST') {
            final rawBody = await utf8.decoder.bind(req).join();
            final body = rawBody.trim().isEmpty
                ? <String, dynamic>{}
                : (jsonDecode(rawBody) as Map<String, dynamic>);
            if (onSaveWorkspaceAgents != null) {
              await onSaveWorkspaceAgents!(wsId, body);
            } else {
              await agentsFile.parent.create(recursive: true);
              await agentsFile.writeAsString(jsonEncode(body));
            }
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'apiVersion': 1,
              'saved': true,
            });
            return;
          }
        }

        if (path == '/api/v1/host/tools/execute' && req.method == 'POST') {
          await _handleHostToolExecute(req, res);
          return;
        }

        if (path == '/api/v1/fs/dirs' && req.method == 'GET') {
          final rawPath = (req.uri.queryParameters['path'] ?? '').trim();
          final targetDir = Directory(
            rawPath.isEmpty ? dataDir.path : rawPath,
          );
          if (!await targetDir.exists()) {
            await _sendJson(res, HttpStatus.notFound, {
              'error': 'Directory does not exist: ${targetDir.path}',
            });
            return;
          }
          final subdirs = <Map<String, dynamic>>[];
          try {
            await for (final ent in targetDir.list(followLinks: false)) {
              if (ent is Directory) {
                final name = ent.path.split(RegExp(r'[/\\]')).last;
                if (name.startsWith('.')) continue;
                subdirs.add({'name': name, 'path': ent.path});
              }
            }
          } catch (e) {
            await _sendJson(res, HttpStatus.forbidden, {
              'error': 'Cannot list directory: $e',
            });
            return;
          }
          subdirs.sort(
            (a, b) => a['name'].toString().toLowerCase().compareTo(
              b['name'].toString().toLowerCase(),
            ),
          );
          final parent = targetDir.parent.path == targetDir.path
              ? null
              : targetDir.parent.path;
          await _sendJson(res, HttpStatus.ok, {
            'service': 'antic',
            'apiVersion': 1,
            'currentPath': targetDir.path,
            'parentPath': parent,
            'directories': subdirs,
          });
          return;
        }

        if (path == '/api/v1/fs/file' && req.method == 'GET') {
          final rawPath = (req.uri.queryParameters['path'] ?? '').trim();
          if (rawPath.isEmpty) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Missing path query parameter.',
            });
            return;
          }
          final lower = rawPath.toLowerCase();
          final ext = lower.contains('.') ? lower.split('.').last : '';
          final mime = switch (ext) {
            // Images
            'png' => 'image/png',
            'jpg' || 'jpeg' => 'image/jpeg',
            'webp' => 'image/webp',
            'gif' => 'image/gif',
            'svg' => 'image/svg+xml',
            'bmp' => 'image/bmp',
            'avif' => 'image/avif',
            // Video
            'mp4' || 'm4v' => 'video/mp4',
            'webm' => 'video/webm',
            'mov' => 'video/quicktime',
            'mkv' => 'video/x-matroska',
            'avi' => 'video/x-msvideo',
            // Audio
            'wav' => 'audio/wav',
            'mp3' => 'audio/mpeg',
            'ogg' || 'opus' => 'audio/ogg',
            'flac' => 'audio/flac',
            'm4a' || 'aac' => 'audio/mp4',
            // Safe document / chat attachments
            'pdf' => 'application/pdf',
            'txt' => 'text/plain; charset=utf-8',
            'md' => 'text/markdown; charset=utf-8',
            'csv' => 'text/csv; charset=utf-8',
            'json' => 'application/json; charset=utf-8',
            'xml' => 'application/xml; charset=utf-8',
            'yaml' || 'yml' => 'text/yaml; charset=utf-8',
            'docx' =>
              'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            'xlsx' =>
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'pptx' =>
              'application/vnd.openxmlformats-officedocument.presentationml.presentation',
            'zip' => 'application/zip',
            'tar' => 'application/x-tar',
            'gz' => 'application/gzip',
            _ => null,
          };
          if (mime == null) {
            await _sendJson(res, HttpStatus.forbidden, {
              'error': 'File type is not allowed for remote media/attachment streaming.',
            });
            return;
          }
          final file = File(rawPath);
          if (!await file.exists()) {
            await _sendJson(res, HttpStatus.notFound, {
              'error': 'File not found.',
            });
            return;
          }
          final totalLen = await file.length();
          final rangeHeader = req.headers.value(HttpHeaders.rangeHeader)?.trim();
          res.headers.set(HttpHeaders.contentTypeHeader, mime);
          res.headers.set('Accept-Ranges', 'bytes');
          res.headers.set(HttpHeaders.cacheControlHeader, 'private, max-age=3600');
          if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
            final spec = rangeHeader.substring('bytes='.length).split(',').first.trim();
            final parts = spec.split('-');
            final start = parts.isNotEmpty && parts[0].isNotEmpty
                ? int.tryParse(parts[0]) ?? 0
                : 0;
            final end = parts.length > 1 && parts[1].isNotEmpty
                ? (int.tryParse(parts[1]) ?? (totalLen - 1))
                : (totalLen - 1);
            if (start < 0 || start >= totalLen || end < start) {
              res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
              res.headers.set('Content-Range', 'bytes */$totalLen');
              await res.close();
              return;
            }
            final clampedEnd = end >= totalLen ? totalLen - 1 : end;
            res.statusCode = HttpStatus.partialContent;
            res.headers.set('Content-Range', 'bytes $start-$clampedEnd/$totalLen');
            res.headers.contentLength = clampedEnd - start + 1;
            await file.openRead(start, clampedEnd + 1).pipe(res);
            return;
          }
          res.statusCode = HttpStatus.ok;
          res.headers.contentLength = totalLen;
          await file.openRead().pipe(res);
          return;
        }

        if (path == '/api/v1/workspaces/from-folder' && req.method == 'POST') {
          final rawBody = await utf8.decoder.bind(req).join();
          final body = rawBody.trim().isEmpty
              ? <String, dynamic>{}
              : (jsonDecode(rawBody) as Map<String, dynamic>);
          final folderPath = (body['path']?.toString() ?? '').trim();
          if (folderPath.isEmpty || !await Directory(folderPath).exists()) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Provide an existing folder path on the server.',
            });
            return;
          }
          if (onOpenWorkspaceFolder != null) {
            final opened = await onOpenWorkspaceFolder!(folderPath);
            broadcastHostWorkspacesChanged();
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'apiVersion': 1,
              'workspace': opened,
            });
            return;
          }
          String normPath(String raw) {
            final cleaned = raw.trim().replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
            return Platform.isWindows ? cleaned.toLowerCase() : cleaned;
          }
          final targetNorm = normPath(folderPath);
          final existingList = await _store!.listWorkspaces();
          // 1. Reuse existing workspace if folder already registered.
          for (final w in existingList) {
            if (normPath(w['location']?.toString() ?? '') == targetNorm) {
              await _sendJson(res, HttpStatus.ok, {
                'service': 'antic',
                'apiVersion': 1,
                'workspace': w,
              });
              return;
            }
          }
          // 2. Check `.antic-workspace.json` inside folder to preserve original ID/name.
          String? manifestId;
          String? manifestName;
          String? manifestDesc;
          final manifestFile = File(
            '$folderPath${Platform.pathSeparator}.antic-workspace.json',
          );
          if (await manifestFile.exists()) {
            try {
              final decoded = jsonDecode(await manifestFile.readAsString());
              if (decoded is Map) {
                final idVal = decoded['id']?.toString().trim() ?? '';
                final nameVal = decoded['name']?.toString().trim() ?? '';
                if (idVal.isNotEmpty) manifestId = idVal;
                if (nameVal.isNotEmpty) manifestName = nameVal;
                manifestDesc = decoded['description']?.toString().trim();
              }
            } catch (_) {}
          }
          if (manifestId != null) {
            for (final w in existingList) {
              if (w['id']?.toString() == manifestId) {
                await _sendJson(res, HttpStatus.ok, {
                  'service': 'antic',
                  'apiVersion': 1,
                  'workspace': w,
                });
                return;
              }
            }
          }
          final folderName = folderPath
              .replaceAll(RegExp(r'[/\\]+$'), '')
              .split(RegExp(r'[/\\]'))
              .last;
          final slug = folderName
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
              .replaceAll(RegExp(r'^-|-$'), '');
          final id = manifestId ??
              'ws-${slug.isEmpty ? 'folder' : slug}-${DateTime.now().millisecondsSinceEpoch}';
          final entry = {
            'id': id,
            'name': manifestName ?? (folderName.isEmpty ? 'Workspace' : folderName),
            if (manifestDesc != null && manifestDesc.isNotEmpty)
              'description': manifestDesc,
            'deployment': 'self_hosted',
            'location': folderPath,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          };
          await _store!.insertWorkspace(entry);
          broadcastHostWorkspacesChanged();
          await _sendJson(res, HttpStatus.created, {
            'service': 'antic',
            'apiVersion': 1,
            'workspace': entry,
          });
          return;
        }

        if (path == '/api/v1/workspaces/import' && req.method == 'POST') {
          final rawBody = await utf8.decoder.bind(req).join();
          if (rawBody.trim().isEmpty) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Provide a workspace bundle JSON payload.',
            });
            return;
          }
          late final ParsedWorkspaceBundle parsed;
          try {
            parsed = WorkspaceBundleHelper.parseBundle(rawBody);
          } catch (e) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': e.toString().replaceFirst('FormatException: ', ''),
            });
            return;
          }
          final decoded = jsonDecode(rawBody) as Map<String, dynamic>;
          final overrideName = (decoded['name']?.toString() ?? '').trim();
          final overrideDesc = decoded['description']?.toString().trim();
          final finalName = overrideName.isNotEmpty ? overrideName : parsed.name;
          final finalDesc = (overrideDesc != null && overrideDesc.isNotEmpty)
              ? overrideDesc
              : parsed.description;

          if (onImportWorkspaceBundle != null) {
            final imported = await onImportWorkspaceBundle!(
              name: finalName,
              description: finalDesc,
              snapshot: parsed.snapshot,
              filesBase64: parsed.filesBase64,
            );
            broadcastHostWorkspacesChanged();
            await _sendJson(res, HttpStatus.created, {
              'service': 'antic',
              'apiVersion': 1,
              'workspace': imported,
            });
            return;
          }

          final slug = finalName
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
              .replaceAll(RegExp(r'^-|-$'), '');
          final id =
              'ws-${slug.isEmpty ? 'imported' : slug}-${DateTime.now().millisecondsSinceEpoch}';
          final wsPath =
              '${dataDir.path}${Platform.pathSeparator}workspaces${Platform.pathSeparator}$id';
          final mediaDir = Directory('$wsPath${Platform.pathSeparator}media');
          await Directory('$wsPath${Platform.pathSeparator}models')
              .create(recursive: true);
          await mediaDir.create(recursive: true);

          final rewrittenFiles = <String, String>{};
          for (final e in parsed.filesBase64.entries) {
            final safeName = e.key
                .replaceAll('\\', '/')
                .split('/')
                .last
                .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
            if (safeName.isEmpty) continue;
            try {
              final bytes = base64Decode(e.value);
              final dest = File('${mediaDir.path}${Platform.pathSeparator}$safeName');
              await dest.writeAsBytes(bytes, flush: true);
              rewrittenFiles[e.key] = dest.path;
            } catch (_) {}
          }

          final rewrittenSnap = WorkspaceBundleHelper.rewriteSnapshotWorkspaceId(
            parsed.snapshot,
            id,
            newWorkspaceName: finalName,
            newWorkspaceDescription: finalDesc,
            rewrittenFilePaths: rewrittenFiles,
          );
          final snapshotFile = File('$wsPath${Platform.pathSeparator}snapshot.json');
          await snapshotFile.writeAsString(jsonEncode(rewrittenSnap));

          final entry = {
            'id': id,
            'name': finalName,
            if (finalDesc != null && finalDesc.isNotEmpty) 'description': finalDesc,
            'deployment': 'self_hosted',
            'location': wsPath,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          };
          await _store!.insertWorkspace(entry);
          broadcastHostWorkspacesChanged();
          await _sendJson(res, HttpStatus.created, {
            'service': 'antic',
            'apiVersion': 1,
            'workspace': entry,
          });
          return;
        }

        // Global Host App Settings (`/api/v1/host/prefs`) — used strictly by
        // the exposed Host Web Panel (never by external single-workspace clients).
        if (path == '/api/v1/host/prefs') {
          if (req.method == 'GET') {
            final prefs = onGetHostPrefs != null
                ? await onGetHostPrefs!()
                : await _store!.getHostPrefs();
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'apiVersion': 1,
              'prefs': prefs,
            });
            return;
          }
          if (req.method == 'PUT' || req.method == 'POST') {
            final rawBody = await utf8.decoder.bind(req).join();
            final body = rawBody.trim().isEmpty
                ? const <String, dynamic>{}
                : (jsonDecode(rawBody) as Map<String, dynamic>);
            final rawPrefs = body['prefs'] is Map ? (body['prefs'] as Map) : body;
            const allowedKeys = {
              'profile_name',
              'theme_mode',
              'dark_palette_json',
              'light_palette_json',
            };
            final clean = <String, String>{};
            for (final e in rawPrefs.entries) {
              final k = e.key.toString();
              if (allowedKeys.contains(k) && e.value != null) {
                clean[k] = e.value.toString();
              }
            }
            final saved = onSaveHostPrefs != null
                ? await onSaveHostPrefs!(clean)
                : await () async {
                    await _store!.saveHostPrefs(clean);
                    return _store!.getHostPrefs();
                  }();
            broadcastHostPrefsChanged(saved);
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'apiVersion': 1,
              'prefs': saved,
            });
            return;
          }
        }

        if (path == '/api/v1/workspaces' && req.method == 'GET') {
          if (onListWorkspaces != null) {
            final workspaces = await onListWorkspaces!();
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'apiVersion': 1,
              'workspaces': workspaces,
            });
            return;
          }
          final workspaces = await _store!.listWorkspaces();
          if (workspaces.isEmpty) {
            final fallback = {
              'id': 'ws-default',
              'name': 'Local ANTIC Workspace',
              'description': 'Hosted on ${Platform.localHostname}',
              'deployment': 'self_hosted',
              'location': dataDir.path,
              'createdAt': DateTime.now().toUtc().toIso8601String(),
            };
            await _store!.insertWorkspace(fallback);
            workspaces.add(fallback);
          }
          await _sendJson(res, HttpStatus.ok, {
            'service': 'antic',
            'apiVersion': 1,
            'workspaces': workspaces,
          });
          return;
        }

        if (path == '/api/v1/workspaces' && req.method == 'POST') {
          final rawBody = await utf8.decoder.bind(req).join();
          final body = rawBody.trim().isEmpty
              ? <String, dynamic>{}
              : (jsonDecode(rawBody) as Map<String, dynamic>);
          final name = (body['name']?.toString() ?? '').trim();
          if (name.isEmpty) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Field "name" is required.',
            });
            return;
          }
          if (onCreateWorkspace != null) {
            final created = await onCreateWorkspace!(
              name: name,
              description: body['description']?.toString(),
            );
            broadcastHostWorkspacesChanged();
            await _sendJson(res, HttpStatus.created, {
              'service': 'antic',
              'apiVersion': 1,
              'workspace': created,
            });
            return;
          }
          final slug = name
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
              .replaceAll(RegExp(r'^-|-$'), '');
          final id =
              'ws-${slug.isEmpty ? 'workspace' : slug}-${DateTime.now().millisecondsSinceEpoch}';
          final wsPath =
              '${dataDir.path}${Platform.pathSeparator}workspaces${Platform.pathSeparator}$id';
          await Directory('$wsPath${Platform.pathSeparator}models')
              .create(recursive: true);
          await Directory('$wsPath${Platform.pathSeparator}media')
              .create(recursive: true);

          final entry = {
            'id': id,
            'name': name,
            'description': body['description']?.toString(),
            'deployment': 'self_hosted',
            'location': wsPath,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          };
          await _store!.insertWorkspace(entry);
          broadcastHostWorkspacesChanged();
          await _sendJson(res, HttpStatus.created, {
            'service': 'antic',
            'apiVersion': 1,
            'workspace': entry,
          });
          return;
        }

        // Update / Delete a host workspace (`/api/v1/workspaces/<id>`)
        if (path.startsWith('/api/v1/workspaces/') &&
            !path.substring('/api/v1/workspaces/'.length).contains('/')) {
          final wsId = Uri.decodeComponent(
            path.substring('/api/v1/workspaces/'.length),
          ).trim();
          if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(wsId)) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Invalid workspace ID.',
            });
            return;
          }
          if (req.method == 'PUT' || req.method == 'PATCH') {
            final rawBody = await utf8.decoder.bind(req).join();
            final body = rawBody.trim().isEmpty
                ? <String, dynamic>{}
                : (jsonDecode(rawBody) as Map<String, dynamic>);
            final name = (body['name']?.toString() ?? '').trim();
            if (name.isEmpty) {
              await _sendJson(res, HttpStatus.badRequest, {
                'error': 'Field "name" is required.',
              });
              return;
            }
            final desc = body['description']?.toString();
            if (onUpdateWorkspace != null) {
              final updated = await onUpdateWorkspace!(
                wsId,
                name: name,
                description: desc,
              );
              if (updated == null) {
                await _sendJson(res, HttpStatus.notFound, {
                  'error': 'Workspace "$wsId" not found.',
                });
                return;
              }
              broadcastHostWorkspacesChanged();
              broadcastWorkspaceChanged(wsId, reason: 'workspace_updated');
              await _sendJson(res, HttpStatus.ok, {
                'service': 'antic',
                'apiVersion': 1,
                'workspace': updated,
              });
              return;
            }
            final ok = await _store!.updateWorkspace(
              wsId,
              name: name,
              description: desc,
            );
            if (!ok) {
              await _sendJson(res, HttpStatus.notFound, {
                'error': 'Workspace "$wsId" not found.',
              });
              return;
            }
            broadcastHostWorkspacesChanged();
            broadcastWorkspaceChanged(wsId, reason: 'workspace_updated');
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'apiVersion': 1,
              'workspace': {'id': wsId, 'name': name, 'description': desc},
            });
            return;
          }
          if (req.method == 'DELETE') {
            final deleteFiles =
                req.uri.queryParameters['deleteFiles'] == 'true';
            final ok = onDeleteWorkspace != null
                ? await onDeleteWorkspace!(wsId, deleteLocalFiles: deleteFiles)
                : await _store!.deleteWorkspace(wsId);
            if (!ok) {
              await _sendJson(res, HttpStatus.notFound, {
                'error': 'Workspace "$wsId" not found.',
              });
              return;
            }
            broadcastHostWorkspacesChanged();
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'apiVersion': 1,
              'deleted': wsId,
            });
            return;
          }
        }

        if (path.startsWith('/api/v1/proxy/ollama')) {
          await _proxyRequest(
            req,
            upstreamBase: _effectiveOllamaHost,
            stripPrefix: '/api/v1/proxy/ollama',
            serviceName: 'Ollama',
          );
          return;
        }

        if (path.startsWith('/api/v1/proxy/comfyui')) {
          await _proxyRequest(
            req,
            upstreamBase: _effectiveComfyUiHost,
            stripPrefix: '/api/v1/proxy/comfyui',
            serviceName: 'ComfyUI',
          );
          return;
        }

        if (path.startsWith('/api/v1/proxy/whisper')) {
          await _proxyRequest(
            req,
            upstreamBase: _dynamicWhisperHost.isNotEmpty
                ? _dynamicWhisperHost
                : HostRuntimeKind.speechStt.defaultEndpoint,
            stripPrefix: '/api/v1/proxy/whisper',
            serviceName: 'Local Whisper STT',
          );
          return;
        }

        if (path.startsWith('/api/v1/proxy/piper') ||
            path.startsWith('/api/v1/proxy/voxcpm')) {
          final prefix = path.startsWith('/api/v1/proxy/voxcpm')
              ? '/api/v1/proxy/voxcpm'
              : '/api/v1/proxy/piper';
          await _proxyRequest(
            req,
            upstreamBase: _dynamicPiperHost.isNotEmpty
                ? _dynamicPiperHost
                : HostRuntimeKind.speechTts.defaultEndpoint,
            stripPrefix: prefix,
            serviceName: 'VoxCPM2 Neural TTS',
          );
          return;
        }

        if (path.startsWith('/api/v1/proxy/seamless')) {
          await _proxyRequest(
            req,
            upstreamBase: _dynamicSeamlessHost.isNotEmpty
                ? _dynamicSeamlessHost
                : HostRuntimeKind.speechSeamless.defaultEndpoint,
            stripPrefix: '/api/v1/proxy/seamless',
            serviceName: 'SeamlessM4T v2 Speech',
          );
          return;
        }

        // Unified Host Runtime Suite endpoints (Ollama, Diffusers, ComfyUI,
        // Local Whisper STT, Local Piper TTS, FFmpeg, Cloudflared).
        if (path == '/api/v1/runtimes/status' && req.method == 'GET') {
          if (onGetRuntimeSuite != null) {
            try {
              final data = await onGetRuntimeSuite!();
              final snap = HostRuntimeSuiteSnapshot.fromJson(data);
              _syncDynamicHostsFromSuite(snap);
              await _sendJson(res, HttpStatus.ok, {
                'service': 'antic',
                'ok': true,
                ...data,
              });
            } catch (e) {
              await _sendJson(res, HttpStatus.serviceUnavailable, {
                'ok': false,
                'error': e.toString().replaceFirst('Exception: ', ''),
              });
            }
            return;
          }
          final prov = _ensureHeadlessProvisioner();
          final snap = await prov.refreshAll();
          _syncDynamicHostsFromSuite(snap);
          await _sendJson(res, HttpStatus.ok, {
            'service': 'antic',
            'ok': true,
            ...snap.toJson(),
          });
          return;
        }

        if (path == '/api/v1/runtimes/usage' && req.method == 'GET') {
          final compRaw = (req.uri.queryParameters['component'] ?? '').trim();
          final wsId = (req.uri.queryParameters['workspaceId'] ?? '').trim();
          final kind = HostRuntimeKind.tryFromWire(compRaw);
          if (kind == null) {
            await _sendJson(res, HttpStatus.badRequest, {
              'ok': false,
              'error': 'Unknown runtime component "$compRaw".',
            });
            return;
          }
          final others = await _listWorkspaceIdsUsingRuntime(
            kind,
            excludeWorkspaceId: wsId.isEmpty ? null : wsId,
          );
          await _sendJson(res, HttpStatus.ok, {
            'service': 'antic',
            'ok': true,
            'component': kind.wireName,
            'otherWorkspaceCount': others.length,
            'otherWorkspaceIds': others,
          });
          return;
        }

        if (path == '/api/v1/runtimes/action' && req.method == 'POST') {
          final rawBody = await utf8.decoder.bind(req).join();
          final body = rawBody.trim().isEmpty
              ? const <String, dynamic>{}
              : (jsonDecode(rawBody) as Map<String, dynamic>);
          final compRaw = (body['component'] ?? body['runtime'] ?? '').toString().trim();
          final action = (body['action'] ?? '').toString().trim().toLowerCase();
          if (action.isEmpty) {
            await _sendJson(res, HttpStatus.badRequest, {
              'ok': false,
              'error': 'Field "action" is required.',
            });
            return;
          }
          if (onRunRuntimeSuiteAction != null) {
            try {
              final data = await onRunRuntimeSuiteAction!(compRaw, action, body);
              final snap = HostRuntimeSuiteSnapshot.fromJson(data);
              _syncDynamicHostsFromSuite(snap);
              broadcastRuntimeChanged();
              await _sendJson(res, HttpStatus.ok, {
                'service': 'antic',
                'ok': true,
                ...data,
              });
            } catch (e) {
              await _sendJson(res, HttpStatus.serviceUnavailable, {
                'ok': false,
                'error': e.toString().replaceFirst('Exception: ', ''),
              });
            }
            return;
          }
          final prov = _ensureHeadlessProvisioner();
          try {
            if (action == 'refresh_all' || (action == 'refresh' && compRaw.isEmpty)) {
              final snap = await prov.refreshAll();
              _syncDynamicHostsFromSuite(snap);
              await _sendJson(res, HttpStatus.ok, {
                'service': 'antic',
                'ok': true,
                ...snap.toJson(),
              });
              return;
            }
            final kind = HostRuntimeKind.tryFromWire(compRaw);
            if (kind == null) {
              await _sendJson(res, HttpStatus.badRequest, {
                'ok': false,
                'error':
                    'Unknown runtime component "$compRaw". Use: ollama, diffusers, comfyui, speech_stt, speech_tts, speech_seamless, ffmpeg, cloudflared.',
              });
              return;
            }
            switch (action) {
              case 'install':
              case 'repair':
                await prov.install(kind, autoStart: body['autoStart'] != false);
                break;
              case 'start':
                await prov.start(kind);
                break;
              case 'stop':
                await prov.stop(kind);
                break;
              case 'uninstall':
                final reqWsId = (body['workspaceId'] ?? '').toString().trim();
                final forceDisk = body['force'] == true;
                if (!forceDisk && reqWsId.isNotEmpty) {
                  final others = await _listWorkspaceIdsUsingRuntime(
                    kind,
                    excludeWorkspaceId: reqWsId,
                  );
                  if (others.isNotEmpty) {
                    final snapKeep = prov.snapshot;
                    await _sendJson(res, HttpStatus.ok, {
                      'service': 'antic',
                      'ok': true,
                      'uninstalledFromDisk': false,
                      'sharedByOtherWorkspaces': others.length,
                      ...snapKeep.toJson(),
                    });
                    return;
                  }
                }
                await prov.uninstall(
                  kind,
                  includeSystem: body['includeSystem'] == true,
                );
                break;
              case 'refresh':
              case 'status':
                await prov.refresh(kind);
                break;
              default:
                await _sendJson(res, HttpStatus.badRequest, {
                  'ok': false,
                  'error': 'Unsupported runtime suite action: "$action".',
                });
                return;
            }
            final snap = prov.snapshot;
            _syncDynamicHostsFromSuite(snap);
            broadcastRuntimeChanged();
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'ok': true,
              ...snap.toJson(),
            });
          } catch (e) {
            await _sendJson(res, HttpStatus.serviceUnavailable, {
              'ok': false,
              'error': e.toString().replaceFirst('Exception: ', ''),
            });
          }
          return;
        }

        if (path == '/api/v1/runtime/diffusers/ensure' && req.method == 'POST') {
          final rawBody = await utf8.decoder.bind(req).join();
          final body = rawBody.trim().isEmpty
              ? const <String, dynamic>{}
              : (jsonDecode(rawBody) as Map<String, dynamic>);
          final wsId = body['workspaceId']?.toString().trim() ?? '';
          if (wsId.isNotEmpty &&
              !RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(wsId)) {
            await _sendJson(res, HttpStatus.badRequest, {
              'ok': false,
              'error': 'Invalid workspaceId.',
            });
            return;
          }
          if (onEnsureDiffusersRuntime != null) {
            try {
              final info = await onEnsureDiffusersRuntime!(wsId);
              final ep = info['endpointUrl']?.toString().trim() ?? '';
              if (ep.isNotEmpty) _dynamicDiffusersHost = ep;
              await _sendJson(res, HttpStatus.ok, {
                'service': 'antic',
                'ok': true,
                ...info,
              });
            } catch (e) {
              await _sendJson(res, HttpStatus.serviceUnavailable, {
                'ok': false,
                'error': e.toString().replaceFirst('Exception: ', ''),
              });
            }
            return;
          }
          final fallbackMedia = Directory(
            '${dataDir.path}${Platform.pathSeparator}workspaces${Platform.pathSeparator}${wsId.isEmpty ? 'default' : wsId}${Platform.pathSeparator}media',
          );
          if (!await fallbackMedia.exists()) {
            await fallbackMedia.create(recursive: true);
          }
          await _sendJson(res, HttpStatus.ok, {
            'service': 'antic',
            'ok': true,
            'endpointUrl': _dynamicDiffusersHost.isNotEmpty
                ? _dynamicDiffusersHost
                : diffusersHost,
            'mediaDir': fallbackMedia.path,
          });
          return;
        }

        Future<Map<String, dynamic>> buildHeadlessRuntimeStatus(
          Map<String, String> prefs,
        ) async {
          Map<String, dynamic> decodeMap(String? raw) {
            if (raw == null || raw.trim().isEmpty) return const {};
            try {
              final d = jsonDecode(raw);
              if (d is Map) return Map<String, dynamic>.from(d);
            } catch (_) {}
            return const {};
          }

          final prov = _ensureHeadlessProvisioner();
          final diffState = await prov.refresh(HostRuntimeKind.diffusers);
          _cachedHeadlessHardware ??= await HardwareDetector().detect(
            targetDirectoryPath: dataDir.path,
          );
          final hw = _cachedHeadlessHardware!;
          final assess = HardwareCompatibilityAnalyzer.assess(hw);

          final activeEp = _dynamicDiffusersHost.isNotEmpty
              ? _dynamicDiffusersHost
              : (diffusersHost.isNotEmpty
                    ? diffusersHost
                    : (diffState.status == HostRuntimeStatus.running
                          ? diffState.endpointUrl
                          : ''));
          final statusWire = activeEp.isNotEmpty
              ? 'running_healthy'
              : switch (diffState.status) {
                  HostRuntimeStatus.running => 'running_healthy',
                  HostRuntimeStatus.installedStopped => 'installed_stopped',
                  HostRuntimeStatus.installing => 'installing',
                  HostRuntimeStatus.starting => 'starting',
                  HostRuntimeStatus.uninstalling => 'uninstalling',
                  HostRuntimeStatus.error => 'error',
                  _ => 'not_installed',
                };
          final statusLabel = activeEp.isNotEmpty
              ? 'Running (Healthy)'
              : diffState.status.label;

          final vPrefs = decodeMap(prefs['runtime_version_prefs']);
          final hwScale = decodeMap(prefs['runtime_hardware_scale']);
          return {
            'service': 'antic',
            'ok': true,
            'runtimeId': 'antic-diffusers-v1',
            'version': '1.0.0',
            'status': statusWire,
            'statusLabel': statusLabel,
            'endpointUrl': activeEp.isNotEmpty
                ? activeEp
                : 'http://127.0.0.1:18420',
            'activeEndpointUrl': activeEp,
            'backend': assess.selectedBackend.wireName,
            'installPath': diffState.installPath,
            'hardwareProfile': hw.toJson(),
            'installedPackages': diffState.version.isNotEmpty
                ? {'diffusers': diffState.version}
                : const <String, String>{},
            'versionPreferences': vPrefs,
            'hardwareScale': hwScale,
            'remoteWorkerUrl': _dynamicDiffusersHost,
            'lastError': diffState.lastError,
            'logs': diffState.logs,
            'canManage': true,
          };
        }

        if (path == '/api/v1/runtime/status' && req.method == 'GET') {
          if (onGetRuntimeStatus != null) {
            try {
              final data = await onGetRuntimeStatus!();
              await _sendJson(res, HttpStatus.ok, {
                'service': 'antic',
                'ok': true,
                ...data,
              });
            } catch (e) {
              await _sendJson(res, HttpStatus.serviceUnavailable, {
                'ok': false,
                'error': e.toString().replaceFirst('Exception: ', ''),
              });
            }
            return;
          }
          final prefs = await _store!.getHostPrefs();
          await _sendJson(
            res,
            HttpStatus.ok,
            await buildHeadlessRuntimeStatus(prefs),
          );
          return;
        }

        if (path == '/api/v1/runtime/action' && req.method == 'POST') {
          final rawBody = await utf8.decoder.bind(req).join();
          final body = rawBody.trim().isEmpty
              ? const <String, dynamic>{}
              : (jsonDecode(rawBody) as Map<String, dynamic>);
          final action = body['action']?.toString().trim() ?? '';
          if (action.isEmpty) {
            await _sendJson(res, HttpStatus.badRequest, {
              'ok': false,
              'error': 'Field "action" is required.',
            });
            return;
          }
          if (onRunRuntimeAction == null) {
            final currentPrefs = await _store!.getHostPrefs();
            if (action == 'set_version_prefs') {
              final rawP = body['preferences'] is Map
                  ? Map<String, dynamic>.from(body['preferences'] as Map)
                  : (Map<String, dynamic>.from(body)..remove('action'));
              var existing = const RuntimeVersionPreferences();
              final prevRaw = currentPrefs['runtime_version_prefs'] ?? '';
              if (prevRaw.trim().isNotEmpty) {
                try {
                  final d = jsonDecode(prevRaw);
                  if (d is Map) {
                    existing = RuntimeVersionPreferences.fromJson(
                      Map<String, dynamic>.from(d),
                    );
                  }
                } catch (_) {}
              }
              final merged = existing.mergeJson(rawP);
              await _store!.saveHostPrefs({
                'runtime_version_prefs': jsonEncode(merged.toJson()),
              });
              broadcastRuntimeChanged();
              final saved = await _store!.getHostPrefs();
              await _sendJson(
                res,
                HttpStatus.ok,
                await buildHeadlessRuntimeStatus(saved),
              );
              return;
            }
            if (action == 'set_hardware_scale') {
              final rawS = body['hardwareScale'] is Map
                  ? Map<String, dynamic>.from(body['hardwareScale'] as Map)
                  : (Map<String, dynamic>.from(body)..remove('action'));
              var existing = const HardwareScaleConfig();
              final prevRaw = currentPrefs['runtime_hardware_scale'] ?? '';
              if (prevRaw.trim().isNotEmpty) {
                try {
                  final d = jsonDecode(prevRaw);
                  if (d is Map) {
                    existing = HardwareScaleConfig.fromJson(
                      Map<String, dynamic>.from(d),
                    );
                  }
                } catch (_) {}
              }
              final merged = existing.mergeJson(rawS);
              await _store!.saveHostPrefs({
                'runtime_hardware_scale': jsonEncode(merged.toJson()),
              });
              broadcastRuntimeChanged();
              final saved = await _store!.getHostPrefs();
              await _sendJson(
                res,
                HttpStatus.ok,
                await buildHeadlessRuntimeStatus(saved),
              );
              return;
            }
            if (action == 'connect_remote') {
              final url = (body['url']?.toString() ?? '').trim();
              if (url.isNotEmpty) _dynamicDiffusersHost = url;
              broadcastRuntimeChanged();
              await _sendJson(
                res,
                HttpStatus.ok,
                await buildHeadlessRuntimeStatus(currentPrefs),
              );
              return;
            }
            if (action == 'disconnect_remote') {
              _dynamicDiffusersHost = '';
              broadcastRuntimeChanged();
              await _sendJson(
                res,
                HttpStatus.ok,
                await buildHeadlessRuntimeStatus(currentPrefs),
              );
              return;
            }
            if (action == 'refresh' || action == 'check_updates') {
              _cachedHeadlessHardware = null;
              await _sendJson(
                res,
                HttpStatus.ok,
                await buildHeadlessRuntimeStatus(currentPrefs),
              );
              return;
            }
            final prov = _ensureHeadlessProvisioner();
            try {
              switch (action) {
                case 'install':
                case 'repair':
                case 'update':
                case 'upgrade_packages':
                  await prov.install(HostRuntimeKind.diffusers);
                  break;
                case 'start':
                  await prov.start(HostRuntimeKind.diffusers);
                  break;
                case 'stop':
                  await prov.stop(HostRuntimeKind.diffusers);
                  break;
                case 'uninstall':
                  await prov.uninstall(HostRuntimeKind.diffusers);
                  break;
                default:
                  await _sendJson(res, HttpStatus.badRequest, {
                    'ok': false,
                    'error': 'Unsupported runtime action: "$action".',
                  });
                  return;
              }
              _syncDynamicHostsFromSuite(prov.snapshot);
              broadcastRuntimeChanged();
              await _sendJson(
                res,
                HttpStatus.ok,
                await buildHeadlessRuntimeStatus(currentPrefs),
              );
            } catch (e) {
              await _sendJson(res, HttpStatus.serviceUnavailable, {
                'ok': false,
                'error': e.toString().replaceFirst('Exception: ', ''),
              });
            }
            return;
          }
          try {
            final data = await onRunRuntimeAction!(action, body);
            final ep = data['activeEndpointUrl']?.toString().trim() ?? '';
            if (ep.isNotEmpty) _dynamicDiffusersHost = ep;
            await _sendJson(res, HttpStatus.ok, {
              'service': 'antic',
              'ok': true,
              ...data,
            });
          } catch (e) {
            await _sendJson(res, HttpStatus.serviceUnavailable, {
              'ok': false,
              'error': e.toString().replaceFirst('Exception: ', ''),
            });
          }
          return;
        }

        if (path.startsWith('/api/v1/proxy/diffusers')) {
          final activeDiffusers = _dynamicDiffusersHost.isNotEmpty
              ? _dynamicDiffusersHost
              : diffusersHost;
          await _proxyRequest(
            req,
            upstreamBase: activeDiffusers,
            stripPrefix: '/api/v1/proxy/diffusers',
            serviceName: 'ANTIC Managed Diffusers Runtime',
          );
          return;
        }

        // Authenticated live webpage fetch proxy (`POST /api/v1/proxy/fetch-url`)
        // used by Web clients' `Add Context -> Web` so users can attach any public
        // URL without browser CORS blocks.
        if (path == '/api/v1/proxy/fetch-url' && req.method == 'POST') {
          Map<String, dynamic> body = const {};
          try {
            final rawStr = await utf8.decoder.bind(req).join();
            final decoded = jsonDecode(rawStr);
            if (decoded is Map<String, dynamic>) body = decoded;
          } catch (_) {}
          final rawUrl = (body['url']?.toString() ?? '').trim();
          final uri = Uri.tryParse(rawUrl);
          if (uri == null ||
              !(uri.scheme == 'http' || uri.scheme == 'https') ||
              uri.host.isEmpty) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Valid http:// or https:// url is required.',
            });
            return;
          }
          try {
            final outReq = await _proxyClient.getUrl(uri);
            outReq.headers.set(HttpHeaders.userAgentHeader, 'ANTIC-WebContext/1.0');
            outReq.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
            final upRes = await outReq.close();
            final bytes = <int>[];
            await for (final chunk in upRes) {
              bytes.addAll(chunk);
              if (bytes.length > 512 * 1024) break;
            }
            final html = utf8.decode(bytes, allowMalformed: true);
            final titleMatch = RegExp(
              r'<title[^>]*>([\s\S]*?)</title>',
              caseSensitive: false,
            ).firstMatch(html);
            final title = titleMatch
                    ?.group(1)
                    ?.replaceAll(RegExp(r'\s+'), ' ')
                    .trim() ??
                uri.host;
            final cleaned = html
                .replaceAll(
                  RegExp(r'<script[\s\S]*?</script>', caseSensitive: false),
                  ' ',
                )
                .replaceAll(
                  RegExp(r'<style[\s\S]*?</style>', caseSensitive: false),
                  ' ',
                )
                .replaceAll(RegExp(r'<[^>]+>'), ' ')
                .replaceAll(RegExp(r'\s+'), ' ')
                .trim();
            final excerpt = cleaned.length > 12000
                ? '${cleaned.substring(0, 12000)}…'
                : cleaned;
            await _sendJson(res, HttpStatus.ok, {
              'ok': true,
              'url': rawUrl,
              'statusCode': upRes.statusCode,
              'title': title,
              'text': excerpt,
            });
          } catch (e) {
            await _sendJson(res, HttpStatus.badGateway, {
              'error': 'Failed to fetch URL: $e',
            });
          }
          return;
        }

        // Generic authenticated host-loopback proxy (`/api/v1/proxy/local/<port>/...`)
        // so ANY local runtime on the connected Host (LM Studio, llama.cpp, vLLM,
        // Piper/Whisper/Kokoro, local MCP, custom local APIs) runs on the Host
        // instead of failing from a remote browser. Strictly loopback-only (no SSRF).
        if (path.startsWith('/api/v1/proxy/local/')) {
          final rest = path.substring('/api/v1/proxy/local/'.length);
          final slashIdx = rest.indexOf('/');
          final portStr = slashIdx < 0 ? rest : rest.substring(0, slashIdx);
          final targetPort = int.tryParse(portStr);
          if (targetPort == null ||
              targetPort < 1024 ||
              targetPort > 65535 ||
              targetPort == boundPort) {
            await _sendJson(res, HttpStatus.badRequest, {
              'error': 'Invalid local proxy port: $portStr',
            });
            return;
          }
          await _proxyRequest(
            req,
            upstreamBase: 'http://127.0.0.1:$targetPort',
            stripPrefix: '/api/v1/proxy/local/$targetPort',
            serviceName: 'Local Host Service (:$targetPort)',
          );
          return;
        }

        await _sendJson(res, HttpStatus.notFound, {
          'error': 'Unknown API endpoint: $path',
        });
        return;
      }

      // 4. Browser Auth Gate for Web Panel (First-Run Setup or Sign In)
      if (!allowUnauthenticated && !await _isAuthorized(req)) {
        final setupNeeded = await isSetupRequired;
        final passkeys = await _store!.listPasskeys();
        await _sendAuthPage(
          res,
          isSetup: setupNeeded,
          hasPasskeys: passkeys.isNotEmpty,
        );
        return;
      }

      // 5. Authenticated Flutter Web SPA static files
      await _serveStaticWeb(req);
    } catch (e) {
      try {
        await _sendJson(res, HttpStatus.internalServerError, {
          'error': e.toString(),
        });
      } catch (_) {}
    }
  }

  Future<void> _sendAuthPage(
    HttpResponse res, {
    required bool isSetup,
    bool hasPasskeys = false,
  }) async {
    res.statusCode = HttpStatus.ok;
    res.headers.contentType = ContentType.html;
    final title =
        isSetup ? 'ANTIC Server — First-Run Setup' : 'ANTIC Server — Sign In';
    final heading = isSetup ? 'Create Admin Account' : 'Sign in to ANTIC';
    final subtitle = isSetup
        ? 'First-time setup: create your owner credentials to unlock this ANTIC server.'
        : 'Authenticate to access your self-hosted ANTIC workspace.';
    final btnLabel = isSetup ? 'Create Account & Launch' : 'Sign In';
    final providers = configuredOAuthProviders;
    final altButtons = <String>[
      if (!isSetup && hasPasskeys)
        '<button type="button" class="alt" id="passkeyBtn">Sign in with Passkey</button>',
      if (providers.contains('google'))
        '<a class="alt" href="/api/v1/auth/oauth/google">Continue with Google</a>',
      if (providers.contains('github'))
        '<a class="alt" href="/api/v1/auth/oauth/github">Continue with GitHub</a>',
    ];
    final altHtml = altButtons.isEmpty
        ? ''
        : '<div class="sep"><span>or</span></div>${altButtons.join()}';

    res.write('''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>$title</title>
<style>
  *{box-sizing:border-box;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif}
  body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;
       background:radial-gradient(circle at top,#0e2f23 0%,#07110d 65%);color:#e6f4ea}
  .card{width:100%;max-width:400px;background:#0c1712;border:1px solid #1a3c2d;
        border-radius:16px;padding:28px;box-shadow:0 20px 50px rgba(0,0,0,.5)}
  h1{margin:0 0 6px;font-size:20px;color:#ecfdf5}
  p{margin:0 0 20px;font-size:13px;color:#8fb8a3;line-height:1.45}
  label{display:block;font-size:12px;color:#a7c9b7;margin-bottom:14px}
  input{width:100%;margin-top:6px;padding:10px 12px;border-radius:9px;border:1px solid #1e4232;
        background:#08110d;color:#ecfdf5;font-size:14px;outline:none}
  input:focus{border-color:#10b981}
  .pw-wrap{position:relative;display:flex;align-items:center}
  .pw-wrap input{padding-right:42px}
  .eye{position:absolute;right:8px;top:50%;transform:translateY(-35%);width:28px;height:28px;
       margin:0;padding:0;background:transparent;border:0;color:#8fb8a3;cursor:pointer;
       display:flex;align-items:center;justify-content:center;font-size:14px}
  .eye:hover{color:#ecfdf5;background:transparent}
  button{width:100%;margin-top:6px;padding:11px;border:0;border-radius:10px;
         background:#10b981;color:#042016;font-weight:700;font-size:14px;cursor:pointer}
  button:hover{background:#34d399}
  .alt{display:block;width:100%;margin-top:8px;padding:10px;border:1px solid #1e4232;
       border-radius:10px;background:#08110d;color:#ecfdf5;font-weight:600;font-size:13.5px;
       text-align:center;text-decoration:none;cursor:pointer}
  .alt:hover{border-color:#10b981;background:#0e2018}
  .sep{display:flex;align-items:center;gap:10px;margin:14px 0 6px;color:#6b8f7b;font-size:11.5px}
  .sep::before,.sep::after{content:"";flex:1;height:1px;background:#1a3c2d}
  #err{margin-top:12px;font-size:12.5px;color:#f87171;min-height:18px}
</style>
</head>
<body>
  <form class="card" id="f">
    <h1 id="h">$heading</h1>
    <p id="sub">$subtitle</p>
    <div id="nameWrap" style="${isSetup ? '' : 'display:none'}">
      <label>Your Name<input id="name" type="text" ${isSetup ? 'required' : ''} placeholder="Adam" autocomplete="name"/></label>
    </div>
    <label id="emailLbl">Email<input id="email" type="email" required placeholder="you@domain.com" autocomplete="email"/></label>
    <label id="pwLbl">Password<div class="pw-wrap"><input id="pw" type="password" required minlength="8" placeholder="Minimum 8 characters" autocomplete="${isSetup ? 'new-password' : 'current-password'}"/><button type="button" class="eye" data-target="pw" title="Show/hide password">&#128065;</button></div></label>
    <div id="confirmWrap" style="display:none">
      <label>Confirm Password<div class="pw-wrap"><input id="confirmPw" type="password" minlength="8" placeholder="Confirm password" autocomplete="new-password"/><button type="button" class="eye" data-target="confirmPw" title="Show/hide password">&#128065;</button></div></label>
    </div>
    <button type="submit" id="btn">$btnLabel</button>
    $altHtml
    <div id="err"></div>
  </form>
  <script>
    document.querySelectorAll('.eye').forEach((btn) => {
      btn.addEventListener('click', () => {
        const inp = document.getElementById(btn.dataset.target);
        if (!inp) return;
        inp.type = inp.type === 'password' ? 'text' : 'password';
        btn.style.color = inp.type === 'text' ? '#10b981' : '#8fb8a3';
      });
    });
    let mode = '${isSetup ? 'setup' : 'login'}';
    let initialPw = '';
    document.getElementById('f').addEventListener('submit', async (e) => {
      e.preventDefault();
      const err = document.getElementById('err');
      err.textContent = '';
      if (mode === 'rotate') {
        const name = document.getElementById('name').value.trim();
        const email = document.getElementById('email').value.trim();
        const pw = document.getElementById('pw').value;
        const cpw = document.getElementById('confirmPw').value;
        if (!name) { err.textContent = 'Please enter your name.'; return; }
        if (pw !== cpw) { err.textContent = 'Passwords do not match.'; return; }
        const res = await fetch('/api/v1/auth/change-password', {
          method: 'POST',
          headers: {'Content-Type': 'application/json'},
          body: JSON.stringify({ currentPassword: initialPw, newName: name, newEmail: email, newPassword: pw }),
        });
        const data = await res.json().catch(() => ({}));
        if (res.ok) { location.reload(); }
        else { err.textContent = data.error || 'Failed to save credentials.'; }
        return;
      }
      const payload = {
        email: document.getElementById('email').value.trim(),
        password: document.getElementById('pw').value,
      };
      if (mode === 'setup') payload.name = document.getElementById('name').value.trim();
      const res = await fetch(mode === 'setup' ? '/api/v1/auth/setup' : '/api/v1/auth/login', {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify(payload),
      });
      const data = await res.json().catch(() => ({}));
      if (res.ok) {
        if (data.mustChangePassword) {
          mode = 'rotate';
          initialPw = payload.password;
          document.getElementById('h').textContent = 'Create Your Account';
          document.getElementById('sub').textContent = 'Initial .env credentials verified. Now create your permanent name, email, and password to save in the database.';
          document.getElementById('nameWrap').style.display = '';
          document.getElementById('name').required = true;
          document.getElementById('confirmWrap').style.display = '';
          document.getElementById('confirmPw').required = true;
          document.getElementById('email').value = '';
          document.getElementById('pw').value = '';
          document.getElementById('confirmPw').value = '';
          document.getElementById('btn').textContent = 'Create Account & Launch';
        } else {
          location.reload();
        }
      } else {
        err.textContent = data.error || 'Authentication failed.';
      }
    });
    const pkBtn = document.getElementById('passkeyBtn');
    if (pkBtn && window.PublicKeyCredential) {
      const b64ToBuf = (s) => Uint8Array.from(atob(s.replace(/-/g,'+').replace(/_/g,'/')), c => c.charCodeAt(0));
      const bufToB64 = (b) => btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\\+/g,'-').replace(/\\//g,'_').replace(/=+\$/,'');
      pkBtn.addEventListener('click', async () => {
        const err = document.getElementById('err');
        err.textContent = '';
        try {
          const optRes = await fetch('/api/v1/auth/passkey/login/options', { method: 'POST' });
          const opts = await optRes.json();
          if (!optRes.ok) { err.textContent = opts.error || 'Passkey unavailable.'; return; }
          opts.challenge = b64ToBuf(opts.challenge);
          if (opts.allowCredentials) {
            opts.allowCredentials = opts.allowCredentials.map(c => ({ ...c, id: b64ToBuf(c.id) }));
          }
          const cred = await navigator.credentials.get({ publicKey: opts });
          const verRes = await fetch('/api/v1/auth/passkey/login/verify', {
            method: 'POST',
            headers: {'Content-Type': 'application/json'},
            body: JSON.stringify({
              id: cred.id,
              clientDataJSON: bufToB64(cred.response.clientDataJSON),
              authenticatorData: bufToB64(cred.response.authenticatorData),
              signature: bufToB64(cred.response.signature),
            }),
          });
          const vData = await verRes.json().catch(() => ({}));
          if (verRes.ok) { location.reload(); }
          else { err.textContent = vData.error || 'Passkey verification failed.'; }
        } catch (ex) {
          err.textContent = ex.message || 'Passkey sign-in cancelled.';
        }
      });
    }
  </script>
</body>
</html>''');
    await res.close();
  }

  /// Strictly RFC 6455 / RFC 7230 compliant WebSocket upgrade.
  ///
  /// Dart's built-in `WebSocketTransformer.upgrade(req)` erroneously emits
  /// `content-length: 0` and `content-type: text/plain` on the `101 Switching
  /// Protocols` response, causing Go-based reverse proxies like Cloudflare
  /// Tunnel (`cloudflared`) to immediately terminate the upgraded stream with
  /// WebSocket close code `1006`. Writing the raw 101 handshake without
  /// `Content-Length` fixes bidirectional WebSocket streaming through
  /// Cloudflare Tunnel, Caddy, Nginx, Traefik, and Dokploy.
  Future<WebSocket?> _upgradeWebSocketRfc(HttpRequest req) async {
    final wsKey = req.headers.value('sec-websocket-key')?.trim() ?? '';
    if (!WebSocketTransformer.isUpgradeRequest(req) || wsKey.isEmpty) {
      req.response.statusCode = HttpStatus.badRequest;
      req.response.write('WebSocket upgrade required.');
      await req.response.close();
      return null;
    }
    const wsGuid = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
    final accept = base64.encode(sha1.convert(utf8.encode(wsKey + wsGuid)).bytes);
    final rawSocket = await req.response.detachSocket(writeHeaders: false);
    rawSocket.write(
      'HTTP/1.1 101 Switching Protocols\r\n'
      'Upgrade: websocket\r\n'
      'Connection: Upgrade\r\n'
      'Sec-WebSocket-Accept: $accept\r\n'
      '\r\n',
    );
    await rawSocket.flush();
    return WebSocket.fromUpgradedSocket(rawSocket, serverSide: true);
  }

  Future<void> _handleHostWebSocket(HttpRequest req) async {
    final alreadyAuthed = await _isAuthorized(req);
    final socket = await _upgradeWebSocketRfc(req);
    if (socket == null) return;
    var authed = alreadyAuthed;

    void register() {
      _hostSockets.add(socket);
      try {
        socket.add(jsonEncode({'type': 'ready', 'scope': 'host'}));
      } catch (_) {}
    }

    if (authed) {
      register();
    }

    socket.listen(
      (raw) async {
        try {
          final decoded = jsonDecode(raw.toString());
          if (decoded is Map && decoded['type'] == 'ping') {
            try {
              socket.add(jsonEncode({'type': 'pong'}));
            } catch (_) {}
            return;
          }
          if (authed) return;
          if (decoded is Map && decoded['type'] == 'auth') {
            final tok = decoded['token']?.toString().trim() ?? '';
            if (tok.isNotEmpty) {
              final hash = sha256Hex(tok);
              final ok =
                  (accessToken.isNotEmpty &&
                      _constantTimeEquals(tok, accessToken)) ||
                  await _store!.findValidSessionByHash(hash) != null ||
                  await _store!.findApiTokenByHash(hash) != null;
              if (ok) {
                authed = true;
                register();
                return;
              }
            }
          }
        } catch (_) {}
        if (!authed) {
          try {
            await socket.close(WebSocketStatus.policyViolation, 'Unauthorized');
          } catch (_) {}
        }
      },
      onDone: () => _hostSockets.remove(socket),
      onError: (_) => _hostSockets.remove(socket),
      cancelOnError: true,
    );
  }

  Future<void> _handleWorkspaceWebSocket(
    HttpRequest req,
    String workspaceId,
  ) async {
    final alreadyAuthed = await _isAuthorized(req);
    final socket = await _upgradeWebSocketRfc(req);
    if (socket == null) return;
    var authed = alreadyAuthed;

    void register() {
      _workspaceSockets.putIfAbsent(workspaceId, () => <WebSocket>{}).add(socket);
      try {
        socket.add(
          jsonEncode({
            'type': 'ready',
            'workspaceId': workspaceId,
          }),
        );
      } catch (_) {}
    }

    if (authed) {
      register();
    }

    socket.listen(
      (raw) async {
        try {
          final decoded = jsonDecode(raw.toString());
          if (decoded is Map && decoded['type'] == 'ping') {
            try {
              socket.add(jsonEncode({'type': 'pong'}));
            } catch (_) {}
            return;
          }
          if (authed) {
            if (decoded is Map && decoded['type'] == 'agent_stream_delta') {
              final payload = Map<String, dynamic>.from(decoded);
              payload['workspaceId'] = workspaceId;
              onWorkspaceStreamDelta?.call(workspaceId, payload);
              broadcastWorkspaceStreamDelta(
                workspaceId,
                payload,
                exclude: socket,
              );
            }
            return;
          }
          if (decoded is Map && decoded['type'] == 'auth') {
            final tok = decoded['token']?.toString().trim() ?? '';
            if (tok.isNotEmpty) {
              final hash = sha256Hex(tok);
              final ok =
                  (accessToken.isNotEmpty &&
                      _constantTimeEquals(tok, accessToken)) ||
                  await _store!.findValidSessionByHash(hash) != null ||
                  await _store!.findApiTokenByHash(hash) != null;
              if (ok) {
                authed = true;
                register();
                return;
              }
            }
          }
        } catch (_) {}
        if (!authed) {
          try {
            await socket.close(WebSocketStatus.policyViolation, 'Unauthorized');
          } catch (_) {}
        }
      },
      onDone: () {
        _workspaceSockets[workspaceId]?.remove(socket);
      },
      onError: (_) {
        _workspaceSockets[workspaceId]?.remove(socket);
      },
      cancelOnError: true,
    );
  }

  Future<void> _proxyRequest(
    HttpRequest req, {
    required String upstreamBase,
    required String stripPrefix,
    required String serviceName,
  }) async {
    if (upstreamBase.trim().isEmpty) {
      await _sendJson(req.response, HttpStatus.serviceUnavailable, {
        'error': '$serviceName upstream is not configured on this ANTIC server.',
      });
      return;
    }
    final cleanBase = upstreamBase.replaceAll(RegExp(r'/+$'), '');
    final suffix = req.uri.path.substring(stripPrefix.length);
    final query = req.uri.hasQuery ? '?${req.uri.query}' : '';
    final targetUri =
        Uri.parse('$cleanBase${suffix.isEmpty ? '/' : suffix}$query');

    final isStreamingEndpoint =
        suffix.contains('/chat') ||
        suffix.contains('/generate') ||
        suffix.contains('/responses') ||
        suffix.contains('/completions') ||
        suffix.contains('/messages') ||
        suffix.contains('/pull') ||
        suffix.contains('stream');

    HttpClientRequest? outReq;
    HttpClientResponse upRes;
    try {
      outReq = await _proxyClient.openUrl(req.method, targetUri);
      // Avoid reusing stale pooled keep-alive sockets on long LLM streams.
      if (isStreamingEndpoint) {
        outReq.persistentConnection = false;
      }
      final hasAnticTokenHeader =
          (req.headers.value('x-antic-token') ?? '').trim().isNotEmpty;
      final hasSessionCookie = req.cookies.any(
        (c) => c.name == 'antic_session' && c.value.isNotEmpty,
      );
      final hasDedicatedAnticAuth = hasAnticTokenHeader || hasSessionCookie;
      // Strip hop-by-hop, framing, encoding, auth-cookie, and Cloudflare headers
      // before forwarding so Dart never sends duplicate headers or conflicting
      // Content-Length + Transfer-Encoding (RFC 7230 §3.3.3) to Go/Ollama.
      req.headers.forEach((name, values) {
        final lower = name.toLowerCase();
        if (lower == 'host' ||
            lower == 'connection' ||
            lower == 'keep-alive' ||
            lower == 'proxy-connection' ||
            lower == 'upgrade' ||
            lower == 'te' ||
            lower == 'trailers' ||
            lower == 'transfer-encoding' ||
            lower == 'content-length' ||
            lower == 'accept-encoding' ||
            lower == 'origin' ||
            lower == 'referer' ||
            (!hasDedicatedAnticAuth && lower == 'authorization') ||
            lower == 'cookie' ||
            lower == 'x-antic-token' ||
            lower == 'cdn-loop' ||
            lower.startsWith('cf-') ||
            lower.startsWith('x-forwarded-')) {
          return;
        }
        outReq!.headers.removeAll(name);
        for (final v in values) {
          outReq.headers.add(name, v);
        }
      });
      // Request uncompressed responses from upstream so streaming NDJSON/SSE
      // tokens flush immediately without gzip block-buffering or HTTP/2 framing errors.
      outReq.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (req.method != 'GET' && req.method != 'HEAD') {
        if (req.contentLength >= 0) {
          outReq.contentLength = req.contentLength;
          outReq.headers.chunkedTransferEncoding = false;
        } else {
          outReq.headers.chunkedTransferEncoding = true;
        }
        await outReq.addStream(req);
      } else {
        outReq.contentLength = 0;
        outReq.headers.chunkedTransferEncoding = false;
      }
      upRes = await outReq.close();
    } catch (e) {
      try {
        outReq?.abort();
      } catch (_) {}
      await _sendJson(req.response, HttpStatus.badGateway, {
        'error': '$serviceName proxy error: $e',
      });
      return;
    }

    final res = req.response;
    res.bufferOutput = false;
    res.statusCode = upRes.statusCode;
    final isBodyless =
        req.method == 'HEAD' ||
        upRes.statusCode == HttpStatus.noContent ||
        upRes.statusCode == HttpStatus.notModified ||
        (upRes.statusCode >= 100 && upRes.statusCode < 200);
    final hasContentLength = upRes.contentLength >= 0;
    upRes.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (lower == 'transfer-encoding' ||
          lower == 'content-length' ||
          lower == 'connection' ||
          lower == 'keep-alive' ||
          lower == 'proxy-connection' ||
          lower == 'te' ||
          lower == 'trailers' ||
          lower == 'upgrade' ||
          lower == 'access-control-allow-origin' ||
          lower == 'access-control-allow-credentials' ||
          lower == 'access-control-allow-methods' ||
          lower == 'access-control-allow-headers' ||
          lower == 'access-control-expose-headers') {
        return;
      }
      res.headers.removeAll(name);
      for (final v in values) {
        res.headers.add(name, v);
      }
    });
    if (isBodyless) {
      // RFC 7230 §3.3.1: bodyless responses must not carry chunked framing.
      res.headers.chunkedTransferEncoding = false;
    } else if (hasContentLength) {
      res.headers.contentLength = upRes.contentLength;
    } else {
      res.headers.chunkedTransferEncoding = true;
      // Prevent Dart, nginx, and Cloudflare Tunnel from buffering NDJSON/SSE
      // streaming responses (e.g. Ollama thinking/token streams).
      res.headers.set(HttpHeaders.cacheControlHeader, 'no-cache, no-transform');
      res.headers.set('X-Accel-Buffering', 'no');
    }
    _applyCors(req, res);

    if (isBodyless) {
      try {
        await upRes.drain<void>();
      } catch (_) {}
      try {
        await res.close();
      } catch (_) {}
      return;
    }

    // Spec-compliant streaming keepalive heartbeat prevents Cloudflare's 100s
    // idle read timeout (HTTP/2 RST_STREAM / Error 524) during slow prompt eval
    // or reasoning pauses without ever breaking NDJSON or SSE parsers.
    final mime = (upRes.headers.contentType?.mimeType ?? '').toLowerCase();
    final List<int>? heartbeatBytes = !hasContentLength
        ? (mime == 'text/event-stream'
              ? utf8.encode(': keepalive\n\n')
              : (mime == 'application/x-ndjson' ||
                      mime == 'application/jsonl' ||
                      mime == 'application/ndjson' ||
                      (isStreamingEndpoint && mime == 'application/json'))
                  ? const <int>[10]
                  : null)
        : null;

    var closed = false;
    var endsWithNewline = true;
    Future<void> writeQueue = Future<void>.value();
    Timer? heartbeatTimer;
    StreamSubscription<List<int>>? upSub;
    final doneCompleter = Completer<void>();

    void enqueueWrite(List<int> bytes, {bool flushNow = false}) {
      if (closed || bytes.isEmpty) return;
      endsWithNewline = bytes.last == 10;
      writeQueue = writeQueue.then((_) async {
        if (closed) return;
        try {
          res.add(bytes);
          if (flushNow) {
            await res.flush();
          }
        } catch (_) {
          closed = true;
          heartbeatTimer?.cancel();
          unawaited(upSub?.cancel());
          try {
            outReq?.abort();
          } catch (_) {}
          if (!doneCompleter.isCompleted) doneCompleter.complete();
        }
      });
    }

    void armHeartbeat() {
      heartbeatTimer?.cancel();
      if (heartbeatBytes == null || closed) return;
      heartbeatTimer = Timer(const Duration(seconds: 15), () {
        if (closed) return;
        // Only emit keepalive bytes on a clean line boundary so a multi-packet
        // NDJSON/SSE JSON frame is never split in half.
        if (endsWithNewline) {
          enqueueWrite(heartbeatBytes, flushNow: true);
        }
        armHeartbeat();
      });
    }

    // Abort upstream immediately if the downstream client disconnects (Stop).
    unawaited(
      res.done.then(
        (_) {},
        onError: (_) {
          closed = true;
          heartbeatTimer?.cancel();
          unawaited(upSub?.cancel());
          try {
            outReq?.abort();
          } catch (_) {}
          if (!doneCompleter.isCompleted) doneCompleter.complete();
        },
      ),
    );

    armHeartbeat();
    upSub = upRes.listen(
      (chunk) {
        if (closed) return;
        armHeartbeat();
        enqueueWrite(chunk, flushNow: !hasContentLength);
      },
      onError: (_) {
        heartbeatTimer?.cancel();
        if (!doneCompleter.isCompleted) doneCompleter.complete();
      },
      onDone: () {
        heartbeatTimer?.cancel();
        if (!doneCompleter.isCompleted) doneCompleter.complete();
      },
      cancelOnError: true,
    );

    try {
      await doneCompleter.future;
      await writeQueue;
    } finally {
      closed = true;
      heartbeatTimer?.cancel();
      try {
        await upSub.cancel();
      } catch (_) {}
      try {
        await res.close();
      } catch (_) {}
    }
  }

  // ── OAuth 2.0 (Google & GitHub) ───────────────────────────────────────────

  String _resolvePublicOrigin(HttpRequest req) {
    if (publicUrl.trim().isNotEmpty) {
      return publicUrl.trim().replaceAll(RegExp(r'/+$'), '');
    }
    final scheme = _isHttpsRequest(req) ? 'https' : 'http';
    final hostHeader = req.headers.value(HttpHeaders.hostHeader)?.trim() ??
        '${req.requestedUri.host}:${req.requestedUri.port}';
    return '$scheme://$hostHeader';
  }

  Future<void> _handleOAuthStart(
    HttpRequest req,
    HttpResponse res,
    String provider,
  ) async {
    if (!configuredOAuthProviders.contains(provider)) {
      await _sendJson(res, HttpStatus.serviceUnavailable, {
        'error': 'OAuth provider "$provider" is not configured on this server.',
      });
      return;
    }
    final state = generateToken(24);
    final now = DateTime.now().toUtc();
    _oauthStates.removeWhere((_, v) => v.expiresAt.isBefore(now));
    _oauthStates[state] = (
      provider: provider,
      expiresAt: now.add(const Duration(minutes: 10)),
    );
    final redirectUri =
        '${_resolvePublicOrigin(req)}/api/v1/auth/oauth/$provider/callback';
    final Uri authUri;
    if (provider == 'google') {
      authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': googleClientId.trim(),
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': 'openid email profile',
        'state': state,
        'prompt': 'select_account',
      });
    } else {
      authUri = Uri.https('github.com', '/login/oauth/authorize', {
        'client_id': githubClientId.trim(),
        'redirect_uri': redirectUri,
        'scope': 'read:user user:email',
        'state': state,
      });
    }
    res.statusCode = HttpStatus.found;
    res.headers.set(HttpHeaders.locationHeader, authUri.toString());
    await res.close();
  }

  Future<void> _handleOAuthCallback(
    HttpRequest req,
    HttpResponse res,
    String provider,
  ) async {
    final code = req.uri.queryParameters['code']?.trim() ?? '';
    final state = req.uri.queryParameters['state']?.trim() ?? '';
    final saved = _oauthStates.remove(state);
    if (code.isEmpty ||
        saved == null ||
        saved.provider != provider ||
        saved.expiresAt.isBefore(DateTime.now().toUtc())) {
      await _sendJson(res, HttpStatus.badRequest, {
        'error': 'Invalid or expired OAuth state. Please try signing in again.',
      });
      return;
    }

    final redirectUri =
        '${_resolvePublicOrigin(req)}/api/v1/auth/oauth/$provider/callback';
    try {
      String email = '';
      String name = '';
      if (provider == 'google') {
        final tokBody = await _httpPostForm(
          Uri.parse('https://oauth2.googleapis.com/token'),
          {
            'code': code,
            'client_id': googleClientId.trim(),
            'client_secret': googleClientSecret.trim(),
            'redirect_uri': redirectUri,
            'grant_type': 'authorization_code',
          },
        );
        final accessTok = tokBody['access_token']?.toString() ?? '';
        if (accessTok.isEmpty) {
          throw Exception('Google token exchange failed.');
        }
        final userInfo = await _httpGetJson(
          Uri.parse('https://www.googleapis.com/oauth2/v3/userinfo'),
          headers: {'Authorization': 'Bearer $accessTok'},
        );
        if (userInfo['email_verified'] != true) {
          throw Exception('Google account email is not verified.');
        }
        email = (userInfo['email']?.toString() ?? '').trim().toLowerCase();
        name = (userInfo['name']?.toString() ?? '').trim();
      } else {
        final tokBody = await _httpPostForm(
          Uri.parse('https://github.com/login/oauth/access_token'),
          {
            'code': code,
            'client_id': githubClientId.trim(),
            'client_secret': githubClientSecret.trim(),
            'redirect_uri': redirectUri,
          },
        );
        final accessTok = tokBody['access_token']?.toString() ?? '';
        if (accessTok.isEmpty) {
          throw Exception('GitHub token exchange failed.');
        }
        final ghHeaders = {
          'Authorization': 'Bearer $accessTok',
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'ANTIC-Server',
        };
        final userInfo = await _httpGetJson(
          Uri.parse('https://api.github.com/user'),
          headers: ghHeaders,
        );
        name = (userInfo['name']?.toString() ??
                userInfo['login']?.toString() ??
                '')
            .trim();
        email = (userInfo['email']?.toString() ?? '').trim().toLowerCase();
        if (email.isEmpty) {
          final emails = await _httpGetJsonList(
            Uri.parse('https://api.github.com/user/emails'),
            headers: ghHeaders,
          );
          for (final item in emails) {
            if (item is Map &&
                item['verified'] == true &&
                item['primary'] == true) {
              email = (item['email']?.toString() ?? '').trim().toLowerCase();
              break;
            }
          }
        }
      }

      if (!email.contains('@')) {
        await _sendJson(res, HttpStatus.unauthorized, {
          'error': 'OAuth provider did not return a verified email address.',
        });
        return;
      }

      final admin = await _store!.getAdminUser();
      final allowedLower =
          oauthAllowedEmails.map((e) => e.trim().toLowerCase()).toSet();
      final isAllowed = allowedLower.isNotEmpty
          ? allowedLower.contains(email)
          : (admin != null &&
              _constantTimeEquals(
                email,
                (admin['email']?.toString() ?? '').toLowerCase(),
              ));
      if (!isAllowed) {
        await _sendJson(res, HttpStatus.forbidden, {
          'error':
              'Email "$email" is not authorized for this ANTIC server. Add it to ANTIC_OAUTH_ALLOWED_EMAILS or match the owner email.',
        });
        return;
      }

      if (admin == null) {
        final salt = generateToken(16);
        final randHash = await hashPasswordAsync(generateToken(32), salt);
        await _store!.upsertAdminUser(
          name: name.isNotEmpty ? name : email.split('@').first,
          email: email,
          salt: salt,
          passwordHash: randHash,
          mustChangePassword: false,
        );
      }

      final rawToken = await _createSession(
        req: req,
        email: email,
        name: name.isNotEmpty ? name : (admin?['name']?.toString() ?? 'Admin'),
      );
      _setSessionCookie(req, res, rawToken);
      res.statusCode = HttpStatus.found;
      res.headers.set(HttpHeaders.locationHeader, '/');
      await res.close();
    } catch (e) {
      await _sendJson(res, HttpStatus.badGateway, {
        'error': 'OAuth login failed: $e',
      });
    }
  }

  Future<Map<String, dynamic>> _httpPostForm(
    Uri uri,
    Map<String, String> fields,
  ) async {
    final req = await _proxyClient.postUrl(uri);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    req.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
      charset: 'utf-8',
    );
    req.write(Uri(queryParameters: fields).query);
    final res = await req.close();
    final body = await utf8.decoder.bind(res).join();
    final decoded = jsonDecode(body);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> _httpGetJson(
    Uri uri, {
    Map<String, String> headers = const {},
  }) async {
    final req = await _proxyClient.getUrl(uri);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    headers.forEach((k, v) => req.headers.set(k, v));
    final res = await req.close();
    final body = await utf8.decoder.bind(res).join();
    final decoded = jsonDecode(body);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  Future<List<dynamic>> _httpGetJsonList(
    Uri uri, {
    Map<String, String> headers = const {},
  }) async {
    final req = await _proxyClient.getUrl(uri);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    headers.forEach((k, v) => req.headers.set(k, v));
    final res = await req.close();
    final body = await utf8.decoder.bind(res).join();
    final decoded = jsonDecode(body);
    return decoded is List ? decoded : const [];
  }

  // ── Passkeys (WebAuthn / FIDO2) ───────────────────────────────────────────

  ({String rpId, String origin}) _webAuthnContext(HttpRequest req) {
    final originHeader = req.headers.value('origin')?.trim() ?? '';
    final origin = originHeader.isNotEmpty
        ? originHeader
        : _resolvePublicOrigin(req);
    final parsed = Uri.tryParse(origin);
    final rpId = (parsed?.host.isNotEmpty == true)
        ? parsed!.host
        : (req.headers.value(HttpHeaders.hostHeader)?.split(':').first ??
            'localhost');
    return (rpId: rpId, origin: origin);
  }

  List<int> _decodeBase64Url(String input) {
    final normalized = base64Url.normalize(input.trim());
    return base64Url.decode(normalized);
  }

  Future<void> _handlePasskeyRegisterOptions(
    HttpRequest req,
    HttpResponse res,
  ) async {
    final admin = await _store!.getAdminUser();
    if (admin == null) {
      await _sendJson(res, HttpStatus.badRequest, {
        'error': 'Owner account must be created before registering a passkey.',
      });
      return;
    }
    final ctx = _webAuthnContext(req);
    final challenge = generateToken(32);
    final now = DateTime.now().toUtc();
    _webAuthnChallenges.removeWhere((_, v) => v.expiresAt.isBefore(now));
    _webAuthnChallenges[challenge] = (
      kind: 'register',
      expiresAt: now.add(const Duration(minutes: 5)),
      rpId: ctx.rpId,
      origin: ctx.origin,
    );
    final existing = await _store!.listPasskeys();
    final email = admin['email']?.toString() ?? 'owner@antic.local';
    final name = admin['name']?.toString() ?? 'ANTIC Owner';
    await _sendJson(res, HttpStatus.ok, {
      'challenge': challenge,
      'rp': {'name': 'ANTIC', 'id': ctx.rpId},
      'user': {
        'id': base64UrlEncode(utf8.encode(email)).replaceAll('=', ''),
        'name': email,
        'displayName': name,
      },
      'pubKeyCredParams': [
        {'type': 'public-key', 'alg': -7},
        {'type': 'public-key', 'alg': -257},
      ],
      'timeout': 60000,
      'authenticatorSelection': {
        'residentKey': 'preferred',
        'userVerification': 'preferred',
      },
      'excludeCredentials': [
        for (final pk in existing) {'type': 'public-key', 'id': pk['id']},
      ],
    });
  }

  Future<void> _handlePasskeyRegisterVerify(
    HttpRequest req,
    HttpResponse res,
  ) async {
    final admin = await _store!.getAdminUser();
    if (admin == null) {
      await _sendJson(res, HttpStatus.badRequest, {
        'error': 'Owner account not found.',
      });
      return;
    }
    final rawBody = await utf8.decoder.bind(req).join();
    final body = jsonDecode(rawBody) as Map<String, dynamic>;
    final credId = (body['id']?.toString() ?? '').trim();
    final clientDataB64 = (body['clientDataJSON']?.toString() ?? '').trim();
    final publicKeyB64 = (body['publicKey']?.toString() ??
            body['attestationObject']?.toString() ??
            '')
        .trim();
    final label = (body['name']?.toString() ?? '').trim();
    if (credId.isEmpty || clientDataB64.isEmpty || publicKeyB64.isEmpty) {
      await _sendJson(res, HttpStatus.badRequest, {
        'error': 'Missing passkey registration fields.',
      });
      return;
    }

    final clientData = jsonDecode(utf8.decode(_decodeBase64Url(clientDataB64)))
        as Map<String, dynamic>;
    final challenge = clientData['challenge']?.toString() ?? '';
    final saved = _webAuthnChallenges.remove(challenge);
    if (saved == null ||
        saved.kind != 'register' ||
        saved.expiresAt.isBefore(DateTime.now().toUtc()) ||
        clientData['type'] != 'webauthn.create' ||
        clientData['origin'] != saved.origin) {
      await _sendJson(res, HttpStatus.unauthorized, {
        'error': 'Passkey registration challenge or origin mismatch.',
      });
      return;
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await _store!.insertPasskey({
      'id': credId,
      'userEmail': admin['email']?.toString() ?? '',
      'name': label.isNotEmpty ? label : 'Passkey (${saved.rpId})',
      'publicKey': publicKeyB64,
      'algorithm': body['algorithm'] is int ? body['algorithm'] : -7,
      'signCount': 0,
      'transports': (body['transports'] is List)
          ? (body['transports'] as List).join(',')
          : '',
      'createdAt': now,
      'lastUsedAt': null,
    });
    await _sendJson(res, HttpStatus.created, {'registered': true, 'id': credId});
  }

  Future<void> _handlePasskeyLoginOptions(
    HttpRequest req,
    HttpResponse res,
  ) async {
    final passkeys = await _store!.listPasskeys();
    if (passkeys.isEmpty) {
      await _sendJson(res, HttpStatus.notFound, {
        'error': 'No passkeys are registered on this server.',
      });
      return;
    }
    final ctx = _webAuthnContext(req);
    final challenge = generateToken(32);
    final now = DateTime.now().toUtc();
    _webAuthnChallenges.removeWhere((_, v) => v.expiresAt.isBefore(now));
    _webAuthnChallenges[challenge] = (
      kind: 'login',
      expiresAt: now.add(const Duration(minutes: 5)),
      rpId: ctx.rpId,
      origin: ctx.origin,
    );
    await _sendJson(res, HttpStatus.ok, {
      'challenge': challenge,
      'rpId': ctx.rpId,
      'timeout': 60000,
      'userVerification': 'preferred',
      'allowCredentials': [
        for (final pk in passkeys) {'type': 'public-key', 'id': pk['id']},
      ],
    });
  }

  Future<void> _handlePasskeyLoginVerify(
    HttpRequest req,
    HttpResponse res,
  ) async {
    final rawBody = await utf8.decoder.bind(req).join();
    final body = jsonDecode(rawBody) as Map<String, dynamic>;
    final credId = (body['id']?.toString() ?? '').trim();
    final clientDataB64 = (body['clientDataJSON']?.toString() ?? '').trim();
    final authDataB64 = (body['authenticatorData']?.toString() ?? '').trim();
    final sigB64 = (body['signature']?.toString() ?? '').trim();
    if (credId.isEmpty ||
        clientDataB64.isEmpty ||
        authDataB64.isEmpty ||
        sigB64.isEmpty) {
      await _sendJson(res, HttpStatus.badRequest, {
        'error': 'Incomplete passkey assertion.',
      });
      return;
    }

    final stored = await _store!.findPasskeyById(credId);
    if (stored == null) {
      await _sendJson(res, HttpStatus.unauthorized, {
        'error': 'Unknown passkey credential.',
      });
      return;
    }

    final clientData = jsonDecode(utf8.decode(_decodeBase64Url(clientDataB64)))
        as Map<String, dynamic>;
    final challenge = clientData['challenge']?.toString() ?? '';
    final saved = _webAuthnChallenges.remove(challenge);
    if (saved == null ||
        saved.kind != 'login' ||
        saved.expiresAt.isBefore(DateTime.now().toUtc()) ||
        clientData['type'] != 'webauthn.get' ||
        clientData['origin'] != saved.origin) {
      await _sendJson(res, HttpStatus.unauthorized, {
        'error': 'Passkey challenge or origin verification failed.',
      });
      return;
    }

    // Verify WebAuthn authenticatorData: 32-byte rpIdHash + 1-byte flags + 4-byte signCount
    final authBytes = _decodeBase64Url(authDataB64);
    if (authBytes.length < 37) {
      await _sendJson(res, HttpStatus.unauthorized, {
        'error': 'Malformed authenticatorData.',
      });
      return;
    }
    final expectedRpHash = sha256.convert(utf8.encode(saved.rpId)).bytes;
    var hashDiff = 0;
    for (var i = 0; i < 32; i++) {
      hashDiff |= authBytes[i] ^ expectedRpHash[i];
    }
    final flags = authBytes[32];
    final userPresent = (flags & 0x01) != 0;
    if (hashDiff != 0 || !userPresent) {
      await _sendJson(res, HttpStatus.unauthorized, {
        'error': 'Passkey RP ID or user-presence check failed.',
      });
      return;
    }
    final signCount = (authBytes[33] << 24) |
        (authBytes[34] << 16) |
        (authBytes[35] << 8) |
        authBytes[36];
    final prevCount = stored['signCount'] is int ? stored['signCount'] as int : 0;
    if (prevCount > 0 && signCount > 0 && signCount <= prevCount) {
      await _sendJson(res, HttpStatus.unauthorized, {
        'error': 'Passkey sign-count replay detected.',
      });
      return;
    }

    // Fail closed until cryptographic COSE/ECDSA P-256 signature verification
    // against stored['publicKey'] is implemented so forged assertions can never
    // mint an admin session.
    await _sendJson(res, HttpStatus.notImplemented, {
      'error':
          'Passkey cryptographic signature verification is not yet enabled on this server. Sign in with email and password.',
    });
  }

  Future<void> _serveStaticWeb(HttpRequest req) async {
    final res = req.response;
    final cleanRel = req.uri.path
        .replaceAll('\\', '/')
        .replaceFirst(RegExp(r'^/+'), '');
    if (cleanRel.contains('..')) {
      res.statusCode = HttpStatus.forbidden;
      await res.close();
      return;
    }

    var file = File(
      '${webDir.path}${Platform.pathSeparator}${cleanRel.isEmpty ? 'index.html' : cleanRel.replaceAll('/', Platform.pathSeparator)}',
    );
    if (!await file.exists() || await FileSystemEntity.isDirectory(file.path)) {
      file = File('${webDir.path}${Platform.pathSeparator}index.html');
    }
    if (!await file.exists()) {
      res.statusCode = HttpStatus.serviceUnavailable;
      res.headers.contentType = ContentType.html;
      res.write(
        '<!doctype html><html><body style="font-family:sans-serif;background:#0b120e;color:#e6f4ea;padding:32px">'
        '<h2>ANTIC Server is running</h2>'
        '<p>Web UI assets were not found in <code>${webDir.path}</code>. '
        'Run <code>flutter build web --release</code> or connect from ANTIC Desktop.</p>'
        '<p>Health endpoint: <a style="color:#10b981" href="/api/v1/health">/api/v1/health</a></p>'
        '</body></html>',
      );
      await res.close();
      return;
    }

    res.headers.contentType = _contentTypeFor(file.path);
    final lowerPath = file.path.toLowerCase();
    if (lowerPath.endsWith('index.html') ||
        lowerPath.endsWith('.js') ||
        lowerPath.endsWith('.mjs') ||
        lowerPath.endsWith('.wasm') ||
        lowerPath.endsWith('flutter_bootstrap.js') ||
        lowerPath.endsWith('flutter_service_worker.js')) {
      res.headers.set(
        HttpHeaders.cacheControlHeader,
        'no-cache, must-revalidate',
      );
    } else {
      res.headers.set(
        HttpHeaders.cacheControlHeader,
        'public, max-age=86400',
      );
    }

    final acceptsGzip = (req.headers.value(HttpHeaders.acceptEncodingHeader) ??
            '')
        .toLowerCase()
        .contains('gzip');
    final compressible = lowerPath.endsWith('.js') ||
        lowerPath.endsWith('.mjs') ||
        lowerPath.endsWith('.wasm') ||
        lowerPath.endsWith('.json') ||
        lowerPath.endsWith('.html') ||
        lowerPath.endsWith('.css') ||
        lowerPath.endsWith('.svg');

    if (acceptsGzip && compressible) {
      res.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
      res.headers.set('Vary', 'Accept-Encoding');
      await file.openRead().transform(gzip.encoder).pipe(res);
    } else {
      res.headers.contentLength = await file.length();
      await file.openRead().pipe(res);
    }
  }

  /// Executes real OS filesystem & terminal tools on the Host computer on
  /// behalf of connected Web clients (`POST /api/v1/host/tools/execute`),
  /// strictly enforcing [allowOutsideWorkspace] and returning real `beforeText`
  /// / `afterText` snapshots so the Web Diff Viewer renders genuine file diffs.
  Future<void> _handleHostToolExecute(
    HttpRequest req,
    HttpResponse res,
  ) async {
    try {
      final raw = await utf8.decoder.bind(req).join();
      final body = raw.trim().isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final workspaceId = (body['workspaceId']?.toString() ?? '').trim();
      final requestedRoot = (body['workspaceRootPath']?.toString() ?? '').trim();
      final toolName = (body['toolName']?.toString() ?? '').trim();
      final args = body['arguments'] is Map
          ? Map<String, dynamic>.from(body['arguments'] as Map)
          : <String, dynamic>{};
      final allowOutside = body['allowOutsideWorkspace'] == true;
      final allowTerminal = body['allowTerminal'] != false;

      if (toolName.isEmpty) {
        await _sendJson(res, HttpStatus.badRequest, {
          'error': 'toolName is required.',
        });
        return;
      }

      // Resolve workspace root directory on Host OS.
      final sep = Platform.pathSeparator;
      String rootPath;
      if (requestedRoot.isNotEmpty && await Directory(requestedRoot).exists()) {
        rootPath = Directory(requestedRoot).absolute.path;
      } else {
        final safeWs = workspaceId.isEmpty
            ? 'default'
            : workspaceId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
        final wsDir = Directory('${dataDir.path}${sep}workspaces$sep$safeWs');
        await wsDir.create(recursive: true);
        rootPath = wsDir.absolute.path;
      }
      final normRoot = _normalizeHostPath(rootPath);

      String resolveTarget(String rawPath) {
        final trimmed = rawPath.trim().isEmpty ? '.' : rawPath.trim();
        final isAbs = trimmed.startsWith('/') ||
            trimmed.startsWith(r'\\') ||
            RegExp(r'^[A-Za-z]:[/\\]').hasMatch(trimmed);
        final combined = isAbs ? trimmed : '$rootPath$sep$trimmed';
        final resolved = _normalizeHostPath(File(combined).absolute.path);
        final rootLower =
            Platform.isWindows ? normRoot.toLowerCase() : normRoot;
        final resLower =
            Platform.isWindows ? resolved.toLowerCase() : resolved;
        final inside = resLower == rootLower ||
            resLower.startsWith('$rootLower$sep') ||
            resLower.startsWith('$rootLower/');
        if (!inside && !allowOutside) {
          throw Exception(
            'Access denied: "$rawPath" is outside the workspace directory.',
          );
        }
        return resolved;
      }

      String displayPath(String fullPath) {
        final rLow = Platform.isWindows ? normRoot.toLowerCase() : normRoot;
        final fLow = Platform.isWindows ? fullPath.toLowerCase() : fullPath;
        if (fLow.startsWith('$rLow$sep') || fLow.startsWith('$rLow/')) {
          return fullPath.substring(normRoot.length + 1).replaceAll('\\', '/');
        }
        return fullPath.replaceAll('\\', '/');
      }

      String baseNameOf(String fullPath) =>
          fullPath.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).last;

      switch (toolName) {
        case 'list_workspace_files':
        case 'inspect_project_structure':
          final target = resolveTarget(args['path']?.toString() ?? '.');
          final dir = Directory(target);
          if (!await dir.exists()) {
            throw Exception('Directory not found: $target');
          }
          final entries = <Map<String, dynamic>>[];
          await for (final ent in dir.list(followLinks: false)) {
            final stat = await ent.stat();
            entries.add({
              'path': displayPath(ent.path),
              'type': stat.type == FileSystemEntityType.directory
                  ? 'dir'
                  : 'file',
              'sizeBytes': stat.size,
            });
            if (entries.length >= 200) break;
          }
          await _sendJson(res, HttpStatus.ok, {
            'output': jsonEncode({'entries': entries}),
          });
          return;

        case 'read_file':
          final target = resolveTarget(args['path']?.toString() ?? '');
          final file = File(target);
          if (!await file.exists()) {
            throw Exception('File not found: $target');
          }
          final text = await file.readAsString();
          final clipped = text.length > 24000
              ? '${text.substring(0, 24000)}\n...[truncated]'
              : text;
          await _sendJson(res, HttpStatus.ok, {'output': clipped});
          return;

        case 'write_file':
          final target = resolveTarget(args['path']?.toString() ?? '');
          final content = args['content']?.toString() ?? '';
          final file = File(target);
          var beforeText = '';
          if (await file.exists()) {
            try {
              beforeText = await file.readAsString();
            } catch (_) {}
          }
          await file.parent.create(recursive: true);
          await file.writeAsString(content);
          final disp = displayPath(target);
          await _sendJson(res, HttpStatus.ok, {
            'output': jsonEncode({
              'written': disp,
              'fullPath': target,
              'bytes': utf8.encode(content).length,
            }),
            'diff': {
              'targetPath': disp,
              'title': baseNameOf(target),
              'beforeText': beforeText,
              'afterText': content,
            },
          });
          return;

        case 'edit_file':
          final target = resolveTarget(args['path']?.toString() ?? '');
          final oldText =
              (args['target'] ?? args['old_text'] ?? args['oldText'] ?? '')
                  .toString();
          final newText =
              (args['replacement'] ??
                      args['new_text'] ??
                      args['newText'] ??
                      '')
                  .toString();
          if (oldText.isEmpty) {
            throw Exception('edit_file requires a non-empty "target".');
          }
          final file = File(target);
          if (!await file.exists()) {
            throw Exception('File not found: $target');
          }
          final beforeText = await file.readAsString();
          if (!beforeText.contains(oldText)) {
            throw Exception('old_text not found in $target.');
          }
          final afterText = beforeText.replaceFirst(oldText, newText);
          await file.writeAsString(afterText);
          final disp = displayPath(target);
          await _sendJson(res, HttpStatus.ok, {
            'output': jsonEncode({
              'edited': disp,
              'fullPath': target,
              'bytes': utf8.encode(afterText).length,
            }),
            'diff': {
              'targetPath': disp,
              'title': baseNameOf(target),
              'beforeText': beforeText,
              'afterText': afterText,
            },
          });
          return;

        case 'delete_file':
          final target = resolveTarget(args['path']?.toString() ?? '');
          final file = File(target);
          final dir = Directory(target);
          var beforeText = '';
          if (await file.exists()) {
            try {
              beforeText = await file.readAsString();
            } catch (_) {}
            await file.delete();
          } else if (await dir.exists()) {
            await dir.delete(recursive: true);
          } else {
            throw Exception('Path not found: $target');
          }
          final disp = displayPath(target);
          await _sendJson(res, HttpStatus.ok, {
            'output': jsonEncode({'deleted': disp, 'fullPath': target}),
            if (beforeText.isNotEmpty)
              'diff': {
                'targetPath': disp,
                'title': baseNameOf(target),
                'beforeText': beforeText,
                'afterText': '',
              },
          });
          return;

        case 'move_file':
          final fromTarget = resolveTarget(
            (args['from'] ?? args['source'] ?? args['old_path'] ?? '').toString(),
          );
          final toTarget = resolveTarget(
            (args['to'] ?? args['destination'] ?? args['new_path'] ?? '').toString(),
          );
          final srcFile = File(fromTarget);
          if (await srcFile.exists()) {
            await File(toTarget).parent.create(recursive: true);
            await srcFile.rename(toTarget);
          } else if (await Directory(fromTarget).exists()) {
            await Directory(toTarget).parent.create(recursive: true);
            await Directory(fromTarget).rename(toTarget);
          } else {
            throw Exception('Source path not found: $fromTarget');
          }
          await _sendJson(res, HttpStatus.ok, {
            'output': jsonEncode({
              'movedFrom': displayPath(fromTarget),
              'movedTo': displayPath(toTarget),
            }),
          });
          return;

        case 'search_files':
          final query = (args['query']?.toString() ?? '').trim();
          if (query.isEmpty) {
            throw Exception('search_files requires a non-empty "query".');
          }
          final target = resolveTarget(args['path']?.toString() ?? '.');
          final dir = Directory(target);
          if (!await dir.exists()) {
            throw Exception('Directory not found: $target');
          }
          const skipDirs = <String>[
            '.git',
            '.dart_tool',
            'node_modules',
            'build',
            '.venv',
            'venv',
            'runtimes',
            '__pycache__',
            '.gradle',
          ];
          const skipExts = <String>[
            '.exe',
            '.dll',
            '.so',
            '.dylib',
            '.png',
            '.jpg',
            '.jpeg',
            '.webp',
            '.gif',
            '.pdf',
            '.zip',
            '.gz',
            '.tar',
            '.gguf',
            '.onnx',
            '.safetensors',
            '.bin',
            '.pt',
            '.pth',
            '.wav',
            '.mp3',
            '.mp4',
            '.sqlite',
            '.db',
          ];
          final matches = <Map<String, dynamic>>[];
          final qLow = query.toLowerCase();
          final deadline = DateTime.now().add(const Duration(seconds: 8));
          var scanned = 0;
          var truncated = false;
          await for (final ent in dir.list(recursive: true, followLinks: false)) {
            if (matches.length >= 60) break;
            if (scanned >= 3000 || DateTime.now().isAfter(deadline)) {
              truncated = true;
              break;
            }
            if (ent is! File) continue;
            final pLow = ent.path.toLowerCase();
            if (skipDirs.any((d) => pLow.contains('$sep$d$sep'))) {
              continue;
            }
            if (skipExts.any(pLow.endsWith)) {
              continue;
            }
            scanned++;
            try {
              if (await ent.length() > 512 * 1024) continue;
              final lines = await ent.readAsLines();
              for (var i = 0; i < lines.length; i++) {
                if (lines[i].toLowerCase().contains(qLow)) {
                  matches.add({
                    'path': displayPath(ent.path),
                    'line': i + 1,
                    'text': lines[i].trim(),
                  });
                  if (matches.length >= 60) break;
                }
              }
            } catch (_) {}
          }
          await _sendJson(res, HttpStatus.ok, {
            'output': jsonEncode({
              'matches': matches,
              if (truncated) 'truncated': true,
            }),
          });
          return;

        case 'run_command':
        case 'run_tests':
        case 'run_build':
          if (!allowTerminal) {
            throw Exception('Terminal execution is disabled by policy.');
          }
          final rawCmd = (args['command']?.toString() ?? '').trim();
          if (rawCmd.isEmpty) {
            throw Exception('$toolName requires a non-empty "command".');
          }
          final cwd = resolveTarget(
            (args['working_dir'] ?? args['workingDirectory'] ?? args['cwd'] ?? '.')
                .toString(),
          );
          final timeoutSec =
              ((args['timeout_seconds'] as num?)?.toInt() ?? 45).clamp(2, 180);
          final exe = Platform.isWindows ? 'powershell.exe' : '/bin/sh';
          final exeArgs = Platform.isWindows
              ? ['-NoProfile', '-NonInteractive', '-Command', rawCmd]
              : ['-c', rawCmd];
          final proc = await Process.run(
            exe,
            exeArgs,
            workingDirectory: cwd,
          ).timeout(Duration(seconds: timeoutSec));
          final outStr = (proc.stdout?.toString() ?? '').trim();
          final errStr = (proc.stderr?.toString() ?? '').trim();
          final combined = [
            if (outStr.isNotEmpty) outStr,
            if (errStr.isNotEmpty) '[stderr]\n$errStr',
          ].join('\n');
          await _sendJson(res, HttpStatus.ok, {
            'output': combined.length > 24000
                ? '${combined.substring(0, 24000)}\n...[truncated]'
                : (combined.isEmpty ? '(no output)' : combined),
            'exitCode': proc.exitCode,
          });
          return;

        default:
          await _sendJson(res, HttpStatus.badRequest, {
            'error': 'Unsupported host tool "$toolName".',
          });
          return;
      }
    } catch (e) {
      await _sendJson(res, HttpStatus.badRequest, {
        'error': e.toString().replaceFirst('Exception: ', ''),
      });
    }
  }

  Future<List<String>> _listWorkspaceIdsUsingRuntime(
    HostRuntimeKind kind, {
    String? excludeWorkspaceId,
  }) async {
    final speechWireKind = switch (kind) {
      HostRuntimeKind.speechStt => 'faster_whisper',
      HostRuntimeKind.speechTts => 'voxcpm2',
      HostRuntimeKind.speechSeamless => 'seamless_m4t_v2',
      _ => null,
    };
    if (speechWireKind == null) return const [];
    final wsRoot = Directory('${dataDir.path}${Platform.pathSeparator}workspaces');
    if (!await wsRoot.exists()) return const [];
    final ids = <String>[];
    await for (final entity in wsRoot.list()) {
      if (entity is! Directory) continue;
      final wsId = entity.uri.pathSegments
          .where((s) => s.isNotEmpty)
          .lastOrNull ?? '';
      if (wsId.isEmpty ||
          (excludeWorkspaceId != null && wsId == excludeWorkspaceId)) {
        continue;
      }
      final snap = await _readSnapshotMap(wsId);
      final conns = snap['speechConnections'];
      if (conns is List) {
        final uses = conns.any(
          (c) =>
              c is Map &&
              (c['kind']?.toString() ?? '') == speechWireKind &&
              c['enabled'] != false,
        );
        if (uses) ids.add(wsId);
      }
    }
    return ids;
  }

  Future<Map<String, dynamic>> _readSnapshotMap(String wsId) async {
    final snapshotFile = File(
      '${dataDir.path}${Platform.pathSeparator}workspaces${Platform.pathSeparator}$wsId${Platform.pathSeparator}snapshot.json',
    );
    if (!await snapshotFile.exists()) {
      return {'workspaceId': wsId};
    }
    try {
      final raw = await _serializedSnapshotIo(
        wsId,
        () => snapshotFile.readAsString(),
      );
      final dec = jsonDecode(raw);
      if (dec is Map) return Map<String, dynamic>.from(dec);
    } catch (_) {}
    return {'workspaceId': wsId};
  }

  Future<void> _writeSnapshotMap(String wsId, Map<String, dynamic> snap) async {
    final snapshotFile = File(
      '${dataDir.path}${Platform.pathSeparator}workspaces${Platform.pathSeparator}$wsId${Platform.pathSeparator}snapshot.json',
    );
    final serialized = jsonEncode(snap);
    await _serializedSnapshotIo(wsId, () async {
      await snapshotFile.parent.create(recursive: true);
      final tmp = File(
        '${snapshotFile.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await tmp.writeAsString(serialized, flush: true);
      try {
        await tmp.rename(snapshotFile.path);
      } catch (_) {
        await snapshotFile.writeAsString(serialized, flush: true);
        try {
          if (await tmp.exists()) await tmp.delete();
        } catch (_) {}
      }
    });
  }

  Future<void> _handleHeadlessUsageApi({
    required HttpResponse res,
    required String? wsId,
    required String method,
    required String subPath,
    required Map<String, String> query,
    Map<String, dynamic>? body,
  }) async {
    final targetWs = wsId ?? 'ws-default';
    final snap = await _readSnapshotMap(targetWs);
    final records = <Map<String, dynamic>>[
      for (final r in (snap['usageRecords'] as List?) ?? const [])
        if (r is Map) Map<String, dynamic>.from(r),
    ];
    final budgets = <Map<String, dynamic>>[
      for (final b in (snap['usageBudgetRules'] as List?) ?? const [])
        if (b is Map) Map<String, dynamic>.from(b),
    ];
    final rates = <Map<String, dynamic>>[
      for (final r in (snap['pricingRates'] as List?) ?? const [])
        if (r is Map) Map<String, dynamic>.from(r),
    ];

    if (subPath == 'records' && method == 'GET') {
      final filtered = records.where((r) {
        if ((query['taskId'] ?? '').isNotEmpty && r['taskId'] != query['taskId']) {
          return false;
        }
        if ((query['modelId'] ?? '').isNotEmpty && r['modelId'] != query['modelId']) {
          return false;
        }
        return true;
      }).toList();
      await _sendJson(res, HttpStatus.ok, {
        'service': 'antic',
        'apiVersion': 1,
        'records': filtered,
      });
      return;
    }
    if (subPath == 'summary' && method == 'GET') {
      double totalCost = 0;
      int totalIn = 0;
      int totalOut = 0;
      for (final r in records) {
        totalCost += (r['totalCostUsd'] as num?)?.toDouble() ?? 0.0;
        totalIn += (r['inputTokens'] as num?)?.toInt() ?? 0;
        totalOut += (r['outputTokens'] as num?)?.toInt() ?? 0;
      }
      await _sendJson(res, HttpStatus.ok, {
        'service': 'antic',
        'apiVersion': 1,
        'requestCount': records.length,
        'totalInputTokens': totalIn,
        'totalOutputTokens': totalOut,
        'totalSpendUsd': totalCost,
      });
      return;
    }
    if (subPath == 'budgets' && method == 'GET') {
      await _sendJson(res, HttpStatus.ok, {
        'service': 'antic',
        'apiVersion': 1,
        'budgets': budgets,
      });
      return;
    }
    if (subPath == 'budgets' && method == 'POST' && body != null) {
      final item = {...body, 'workspaceId': targetWs};
      final id = item['id']?.toString() ?? 'bdg_${DateTime.now().microsecondsSinceEpoch}';
      item['id'] = id;
      budgets.removeWhere((b) => b['id'] == id);
      budgets.add(item);
      snap['usageBudgetRules'] = budgets;
      await _writeSnapshotMap(targetWs, snap);
      broadcastWorkspaceChanged(targetWs, reason: 'usage_api');
      await _sendJson(res, HttpStatus.ok, {
        'service': 'antic',
        'apiVersion': 1,
        'budget': item,
      });
      return;
    }
    if (subPath.startsWith('budgets/') && method == 'DELETE') {
      final id = Uri.decodeComponent(subPath.substring('budgets/'.length)).trim();
      budgets.removeWhere((b) => b['id'] == id);
      snap['usageBudgetRules'] = budgets;
      await _writeSnapshotMap(targetWs, snap);
      broadcastWorkspaceChanged(targetWs, reason: 'usage_api');
      await _sendJson(res, HttpStatus.ok, {
        'service': 'antic',
        'apiVersion': 1,
        'deleted': id,
      });
      return;
    }
    if (subPath == 'pricing' && method == 'GET') {
      await _sendJson(res, HttpStatus.ok, {
        'service': 'antic',
        'apiVersion': 1,
        'rates': rates,
      });
      return;
    }
    if (subPath == 'pricing' && method == 'POST' && body != null) {
      final item = Map<String, dynamic>.from(body);
      final id = item['id']?.toString() ?? 'rate_${DateTime.now().microsecondsSinceEpoch}';
      item['id'] = id;
      rates.removeWhere((r) => r['id'] == id);
      rates.add(item);
      snap['pricingRates'] = rates;
      await _writeSnapshotMap(targetWs, snap);
      await _sendJson(res, HttpStatus.ok, {
        'service': 'antic',
        'apiVersion': 1,
        'rate': item,
      });
      return;
    }
    await _sendJson(res, HttpStatus.notFound, {
      'error': 'Unknown usage route: $subPath',
    });
  }

  String _normalizeHostPath(String raw) {
    final normalized = Uri.file(raw, windows: Platform.isWindows).toFilePath(
      windows: Platform.isWindows,
    );
    if (normalized.length > 3 &&
        (normalized.endsWith('/') || normalized.endsWith('\\'))) {
      return normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  ContentType _contentTypeFor(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.html')) return ContentType.html;
    if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
      return ContentType('application', 'javascript', charset: 'utf-8');
    }
    if (lower.endsWith('.css')) {
      return ContentType('text', 'css', charset: 'utf-8');
    }
    if (lower.endsWith('.json')) return ContentType.json;
    if (lower.endsWith('.wasm')) return ContentType('application', 'wasm');
    if (lower.endsWith('.svg')) return ContentType('image', 'svg+xml');
    if (lower.endsWith('.png')) return ContentType('image', 'png');
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return ContentType('image', 'jpeg');
    }
    if (lower.endsWith('.ico')) return ContentType('image', 'x-icon');
    if (lower.endsWith('.ttf')) return ContentType('font', 'ttf');
    if (lower.endsWith('.otf')) return ContentType('font', 'otf');
    if (lower.endsWith('.woff2')) return ContentType('font', 'woff2');
    return ContentType.binary;
  }
}
