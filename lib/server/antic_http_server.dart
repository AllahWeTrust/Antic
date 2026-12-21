import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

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
    this.maxFailedLoginAttempts = 5,
    this.lockoutDuration = const Duration(minutes: 15),
    this.storeOverride,
    this.onListWorkspaces,
    this.onCreateWorkspace,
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
  final int maxFailedLoginAttempts;
  final Duration lockoutDuration;
  final AnticServerStore? storeOverride;
  final Future<List<Map<String, dynamic>>> Function()? onListWorkspaces;
  final Future<Map<String, dynamic>> Function({
    required String name,
    String? description,
  })? onCreateWorkspace;

  AnticServerStore? _store;
  HttpServer? _server;
  final DateTime _startedAt = DateTime.now().toUtc();
  final HttpClient _proxyClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);
  final Map<String, ({int attempts, DateTime? lockedUntil})> _loginFailures = {};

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

    // Hybrid Mode A: Seed initial admin from env vars if no owner exists yet.
    // Marks mustChangePassword=true so first login forces credential rotation
    // into the database; subsequent boots use the DB credentials directly.
    if (seedAdminEmail.trim().isNotEmpty &&
        seedAdminPassword.trim().isNotEmpty &&
        await _store!.getAdminUser() == null) {
      final salt = generateToken(16);
      await _store!.upsertAdminUser(
        name: seedAdminName.trim().isNotEmpty ? seedAdminName.trim() : 'Admin',
        email: seedAdminEmail.trim(),
        salt: salt,
        passwordHash: hashPassword(seedAdminPassword.trim(), salt),
        mustChangePassword: true,
      );
    }

    _server = await HttpServer.bind(host, port, shared: true);
    unawaited(_serveLoop(_server!));
  }

  Future<void> stop() async {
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

  void _applyCors(HttpResponse res) {
    res.headers.set('Access-Control-Allow-Origin', '*');
    res.headers.set(
      'Access-Control-Allow-Methods',
      'GET, POST, PUT, PATCH, DELETE, OPTIONS',
    );
    res.headers.set(
      'Access-Control-Allow-Headers',
      'Accept, Authorization, Content-Type, X-Antic-Token',
    );
  }

  String _clientIp(HttpRequest req) {
    final fwd = req.headers.value('x-forwarded-for')?.trim() ?? '';
    if (fwd.isNotEmpty) return fwd.split(',').first.trim();
    return req.connectionInfo?.remoteAddress.address ?? 'unknown';
  }

  bool _isHttpsRequest(HttpRequest req) {
    final proto = req.headers.value('x-forwarded-proto')?.toLowerCase() ?? '';
    return proto == 'https' || req.requestedUri.scheme == 'https';
  }

  String? _extractRawToken(HttpRequest req) {
    for (final c in req.cookies) {
      if (c.name == 'antic_session' && c.value.isNotEmpty) return c.value;
    }
    final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
    if (auth.startsWith('Bearer ')) {
      final t = auth.substring(7).trim();
      if (t.isNotEmpty) return t;
    }
    final headerToken = req.headers.value('x-antic-token')?.trim() ?? '';
    if (headerToken.isNotEmpty) return headerToken;
    final queryToken = req.uri.queryParameters['token']?.trim() ?? '';
    if (queryToken.isNotEmpty) return queryToken;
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

  Future<void> _sendJson(
    HttpResponse res,
    int statusCode,
    Object payload,
  ) async {
    _applyCors(res);
    res.statusCode = statusCode;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(payload));
    await res.close();
  }

  Future<void> _handleRequest(HttpRequest req) async {
    final res = req.response;
    _applyCors(res);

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
          'ollamaConfigured': ollamaHost.isNotEmpty,
          'comfyUiConfigured': comfyUiHost.isNotEmpty,
        });
        return;
      }

      // 2. Public Auth endpoints
      if (path == '/api/v1/auth/status' && req.method == 'GET') {
        final admin = await _store!.getAdminUser();
        final sess = await _activeSessionFor(req);
        await _sendJson(res, HttpStatus.ok, {
          'setupRequired': !allowUnauthenticated && admin == null,
          'authenticated': await _isAuthorized(req),
          'mustChangePassword': admin?['mustChangePassword'] == true,
          'databaseEngine': _store!.engineName,
          if (sess != null)
            'user': {'name': sess['name'], 'email': sess['email']},
        });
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
        await _store!.upsertAdminUser(
          name: name,
          email: email,
          salt: salt,
          passwordHash: hashPassword(password, salt),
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
        final candidateHash = hashPassword(password, salt);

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
          final curHash =
              hashPassword(currentPw, admin['salt']?.toString() ?? '');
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
          await _store!.upsertAdminUser(
            name: finalName,
            email: finalEmail,
            salt: newSalt,
            passwordHash: hashPassword(newPw, newSalt),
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

        if (path == '/api/v1/auth/tokens' && req.method == 'GET') {
          final tokens = await _store!.listApiTokens();
          await _sendJson(res, HttpStatus.ok, {'tokens': tokens});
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
          final workspaces = await _store!.listWorkspaces();
          await _sendJson(res, HttpStatus.ok, {
            'service': 'antic-server',
            'version': '0.1.0',
            'os': Platform.operatingSystem,
            'osVersion': Platform.operatingSystemVersion,
            'processors': Platform.numberOfProcessors,
            'databaseEngine': _store!.engineName,
            'dataDir': dataDir.path,
            'workspaceCount': workspaces.length,
            'ollamaHost': ollamaHost.isNotEmpty ? '/api/v1/proxy/ollama' : '',
            'comfyUiHost': comfyUiHost.isNotEmpty ? '/api/v1/proxy/comfyui' : '',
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
          await _sendJson(res, HttpStatus.created, {
            'service': 'antic',
            'apiVersion': 1,
            'workspace': entry,
          });
          return;
        }

        if (path.startsWith('/api/v1/proxy/ollama')) {
          await _proxyRequest(
            req,
            upstreamBase: ollamaHost,
            stripPrefix: '/api/v1/proxy/ollama',
            serviceName: 'Ollama',
          );
          return;
        }

        if (path.startsWith('/api/v1/proxy/comfyui')) {
          await _proxyRequest(
            req,
            upstreamBase: comfyUiHost,
            stripPrefix: '/api/v1/proxy/comfyui',
            serviceName: 'ComfyUI',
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
        await _sendAuthPage(res, isSetup: setupNeeded);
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

  Future<void> _sendAuthPage(HttpResponse res, {required bool isSetup}) async {
    res.statusCode = HttpStatus.ok;
    res.headers.contentType = ContentType.html;
    final title =
        isSetup ? 'ANTIC Server — First-Run Setup' : 'ANTIC Server — Sign In';
    final heading = isSetup ? 'Create Admin Account' : 'Sign in to ANTIC';
    final subtitle = isSetup
        ? 'First-time setup: create your owner credentials to unlock this ANTIC server.'
        : 'Authenticate to access your self-hosted ANTIC workspace.';
    final btnLabel = isSetup ? 'Create Account & Launch' : 'Sign In';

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
  button{width:100%;margin-top:6px;padding:11px;border:0;border-radius:10px;
         background:#10b981;color:#042016;font-weight:700;font-size:14px;cursor:pointer}
  button:hover{background:#34d399}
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
    <label id="pwLbl">Password<input id="pw" type="password" required minlength="8" placeholder="Minimum 8 characters" autocomplete="${isSetup ? 'new-password' : 'current-password'}"/></label>
    <div id="confirmWrap" style="display:none">
      <label>Confirm Password<input id="confirmPw" type="password" minlength="8" placeholder="Confirm password" autocomplete="new-password"/></label>
    </div>
    <button type="submit" id="btn">$btnLabel</button>
    <div id="err"></div>
  </form>
  <script>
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
  </script>
</body>
</html>''');
    await res.close();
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

    final outReq = await _proxyClient.openUrl(req.method, targetUri);
    req.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (lower == 'host' ||
          lower == 'authorization' ||
          lower == 'cookie' ||
          lower == 'x-antic-token') {
        return;
      }
      for (final v in values) {
        outReq.headers.add(name, v);
      }
    });
    await outReq.addStream(req);
    final upRes = await outReq.close();

    final res = req.response;
    res.statusCode = upRes.statusCode;
    upRes.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (lower == 'transfer-encoding' ||
          lower == 'access-control-allow-origin') {
        return;
      }
      for (final v in values) {
        res.headers.add(name, v);
      }
    });
    _applyCors(res);
    await upRes.pipe(res);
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
    await file.openRead().pipe(res);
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
