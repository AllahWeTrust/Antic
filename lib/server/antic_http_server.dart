import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Pure-Dart headless ANTIC server (zero Flutter dependencies; AOT-compilable
/// via `dart compile exe bin/antic_server.dart -o antic-server`).
///
/// Production-hardened **Hybrid Authentication**:
/// - **Env-seeded admin** (`ANTIC_ADMIN_EMAIL` + `ANTIC_ADMIN_PASSWORD`) OR
///   **First-Run Setup UI** (`POST /api/v1/auth/setup`, locked permanently once created)
/// - **Persistent hashed sessions** in `<dataDir>/sessions.json` (survive restarts;
///   only SHA-256 hashes stored on disk; `HttpOnly`, `SameSite=Lax`, auto-`Secure` behind HTTPS)
/// - **Per-IP brute-force protection** (5 failed attempts -> 15-min `429` lockout)
/// - **Password change** (`POST /api/v1/auth/change-password`) & CLI recovery
/// - **Named revocable Personal Access Tokens** (`/api/v1/auth/tokens`, hashed in `<dataDir>/tokens.json`)
class AnticServer {
  AnticServer({
    required this.host,
    required this.port,
    required this.dataDir,
    required this.webDir,
    this.accessToken = '',
    this.allowUnauthenticated = false,
    this.seedAdminName = '',
    this.seedAdminEmail = '',
    this.seedAdminPassword = '',
    this.ollamaHost = '',
    this.comfyUiHost = '',
    this.maxFailedLoginAttempts = 5,
    this.lockoutDuration = const Duration(minutes: 15),
  });

  final String host;
  final int port;
  final Directory dataDir;
  final Directory webDir;
  final String accessToken;
  final bool allowUnauthenticated;
  final String seedAdminName;
  final String seedAdminEmail;
  final String seedAdminPassword;
  final String ollamaHost;
  final String comfyUiHost;
  final int maxFailedLoginAttempts;
  final Duration lockoutDuration;

  HttpServer? _server;
  final DateTime _startedAt = DateTime.now().toUtc();
  final HttpClient _proxyClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);

  // Persistent hashed session store: tokenHash -> session metadata
  final Map<String, Map<String, dynamic>> _sessionsByHash = {};
  // Persistent hashed Personal Access Tokens: tokenHash -> token metadata
  final Map<String, Map<String, dynamic>> _apiTokensByHash = {};
  // Per-IP failed login tracker for brute-force lockout
  final Map<String, ({int attempts, DateTime? lockedUntil})> _loginFailures = {};

  int get boundPort => _server?.port ?? port;

  File get _authFile =>
      File('${dataDir.path}${Platform.pathSeparator}auth.json');
  File get _sessionsFile =>
      File('${dataDir.path}${Platform.pathSeparator}sessions.json');
  File get _tokensFile =>
      File('${dataDir.path}${Platform.pathSeparator}tokens.json');

  static String generateToken([int byteLength = 24]) {
    final rng = Random.secure();
    final bytes = List<int>.generate(byteLength, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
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

  Future<Map<String, dynamic>?> _loadAdminAccount() async {
    if (!await _authFile.exists()) return null;
    try {
      final decoded = jsonDecode(await _authFile.readAsString());
      if (decoded is Map<String, dynamic> &&
          (decoded['email']?.toString() ?? '').isNotEmpty &&
          (decoded['passwordHash']?.toString() ?? '').isNotEmpty) {
        return decoded;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _saveAdminAccount({
    required String name,
    required String email,
    required String password,
  }) async {
    final salt = generateToken(16);
    final hash = hashPassword(password, salt);
    final record = {
      'name': name.trim(),
      'email': email.trim().toLowerCase(),
      'salt': salt,
      'passwordHash': hash,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    };
    await _authFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(record),
    );
  }

  /// CLI helper: resets the admin password directly on disk and revokes all
  /// existing sessions.
  static Future<bool> resetPasswordOnDisk({
    required Directory dataDir,
    required String newPassword,
  }) async {
    if (newPassword.length < 8) {
      throw ArgumentError('Password must be at least 8 characters.');
    }
    final authFile = File('${dataDir.path}${Platform.pathSeparator}auth.json');
    if (!await authFile.exists()) return false;
    final existing =
        jsonDecode(await authFile.readAsString()) as Map<String, dynamic>;
    final salt = generateToken(16);
    existing['salt'] = salt;
    existing['passwordHash'] = hashPassword(newPassword, salt);
    existing['updatedAt'] = DateTime.now().toUtc().toIso8601String();
    await authFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(existing),
    );
    final sessionsFile =
        File('${dataDir.path}${Platform.pathSeparator}sessions.json');
    if (await sessionsFile.exists()) {
      await sessionsFile.delete();
    }
    return true;
  }

  Future<void> _loadPersistedAuthStores() async {
    _sessionsByHash.clear();
    if (await _sessionsFile.exists()) {
      try {
        final decoded = jsonDecode(await _sessionsFile.readAsString());
        if (decoded is List) {
          final now = DateTime.now().toUtc();
          for (final item in decoded.whereType<Map>()) {
            final map = Map<String, dynamic>.from(item);
            final exp = DateTime.tryParse(map['expiresAt']?.toString() ?? '');
            final hash = map['tokenHash']?.toString() ?? '';
            if (hash.isNotEmpty && exp != null && exp.isAfter(now)) {
              _sessionsByHash[hash] = map;
            }
          }
        }
      } catch (_) {}
    }

    _apiTokensByHash.clear();
    if (await _tokensFile.exists()) {
      try {
        final decoded = jsonDecode(await _tokensFile.readAsString());
        if (decoded is List) {
          for (final item in decoded.whereType<Map>()) {
            final map = Map<String, dynamic>.from(item);
            final hash = map['tokenHash']?.toString() ?? '';
            if (hash.isNotEmpty) _apiTokensByHash[hash] = map;
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _persistSessions() async {
    final now = DateTime.now().toUtc();
    _sessionsByHash.removeWhere((_, s) {
      final exp = DateTime.tryParse(s['expiresAt']?.toString() ?? '');
      return exp == null || !exp.isAfter(now);
    });
    await _sessionsFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(_sessionsByHash.values.toList()),
    );
  }

  Future<void> _persistApiTokens() async {
    await _tokensFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(_apiTokensByHash.values.toList()),
    );
  }

  Future<bool> get isSetupRequired async =>
      !allowUnauthenticated && (await _loadAdminAccount()) == null;

  Future<void> start() async {
    await dataDir.create(recursive: true);
    await Directory('${dataDir.path}${Platform.pathSeparator}workspaces')
        .create(recursive: true);
    await _loadPersistedAuthStores();

    // Hybrid Mode A: Seed admin account from env vars if not already created.
    if (seedAdminEmail.trim().isNotEmpty &&
        seedAdminPassword.trim().isNotEmpty &&
        await _loadAdminAccount() == null) {
      await _saveAdminAccount(
        name: seedAdminName.trim().isNotEmpty ? seedAdminName.trim() : 'Admin',
        email: seedAdminEmail.trim(),
        password: seedAdminPassword.trim(),
      );
    }

    _server = await HttpServer.bind(host, port, shared: true);
    unawaited(_serveLoop(_server!));
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _proxyClient.close(force: true);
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
      'Authorization, Content-Type, X-Antic-Token',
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

  String? _extractRawBearerOrCookieToken(HttpRequest req) {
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

  Map<String, dynamic>? _activeSessionFor(HttpRequest req) {
    final raw = _extractRawBearerOrCookieToken(req);
    if (raw == null) return null;
    final hash = sha256Hex(raw);
    final sess = _sessionsByHash[hash];
    if (sess == null) return null;
    final exp = DateTime.tryParse(sess['expiresAt']?.toString() ?? '');
    if (exp == null || !exp.isAfter(DateTime.now().toUtc())) {
      _sessionsByHash.remove(hash);
      return null;
    }
    return sess;
  }

  bool _isAuthorized(HttpRequest req) {
    if (allowUnauthenticated) return true;

    // 1. Persisted user session (cookie or Bearer session token)
    if (_activeSessionFor(req) != null) return true;

    final raw = _extractRawBearerOrCookieToken(req);
    if (raw == null) return false;

    // 2. Named revocable Personal Access Token
    final hash = sha256Hex(raw);
    final pat = _apiTokensByHash[hash];
    if (pat != null) {
      pat['lastUsedAt'] = DateTime.now().toUtc().toIso8601String();
      unawaited(_persistApiTokens());
      return true;
    }

    // 3. Optional static ANTIC_ACCESS_TOKEN (for automation/desktop)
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
    _sessionsByHash[hash] = {
      'id': 'sess-${generateToken(8)}',
      'tokenHash': hash,
      'email': email,
      'name': name,
      'ip': _clientIp(req),
      'userAgent': req.headers.value(HttpHeaders.userAgentHeader) ?? '',
      'createdAt': now.toIso8601String(),
      'expiresAt': now.add(const Duration(days: 7)).toIso8601String(),
    };
    await _persistSessions();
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
        final admin = await _loadAdminAccount();
        await _sendJson(res, HttpStatus.ok, {
          'status': 'ok',
          'service': 'antic-server',
          'version': '0.1.0',
          'os': Platform.operatingSystem,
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
        final admin = await _loadAdminAccount();
        final sess = _activeSessionFor(req);
        await _sendJson(res, HttpStatus.ok, {
          'setupRequired': !allowUnauthenticated && admin == null,
          'authenticated': _isAuthorized(req),
          if (sess != null)
            'user': {'name': sess['name'], 'email': sess['email']},
        });
        return;
      }

      if (path == '/api/v1/auth/setup' && req.method == 'POST') {
        if (await _loadAdminAccount() != null) {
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
        await _saveAdminAccount(name: name, email: email, password: password);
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

        final admin = await _loadAdminAccount();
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
          'token': rawToken,
          'user': {'name': name, 'email': expectedEmail},
        });
        return;
      }

      if (path == '/api/v1/auth/logout' && req.method == 'POST') {
        final raw = _extractRawBearerOrCookieToken(req);
        if (raw != null) {
          _sessionsByHash.remove(sha256Hex(raw));
          await _persistSessions();
        }
        _clearSessionCookie(req, res);
        await _sendJson(res, HttpStatus.ok, {'authenticated': false});
        return;
      }

      // 3. Protected API endpoints
      if (path.startsWith('/api/')) {
        if (!_isAuthorized(req)) {
          final setupNeeded = await isSetupRequired;
          await _sendJson(res, HttpStatus.unauthorized, {
            'error': setupNeeded
                ? 'First-run setup required. Open the web panel to create the admin account.'
                : 'Unauthorized',
            'setupRequired': setupNeeded,
          });
          return;
        }

        // 3a. Authenticated Account, Session & Personal Access Token Management
        if (path == '/api/v1/auth/change-password' && req.method == 'POST') {
          final admin = await _loadAdminAccount();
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
          final curHash = hashPassword(currentPw, admin['salt']?.toString() ?? '');
          if (!_constantTimeEquals(curHash, admin['passwordHash']?.toString() ?? '')) {
            await _sendJson(res, HttpStatus.unauthorized, {
              'error': 'Current password is incorrect.',
            });
            return;
          }
          await _saveAdminAccount(
            name: admin['name']?.toString() ?? 'Admin',
            email: admin['email']?.toString() ?? '',
            password: newPw,
          );
          // Revoke all other sessions on password change
          final currentRaw = _extractRawBearerOrCookieToken(req);
          final keepHash = currentRaw != null ? sha256Hex(currentRaw) : null;
          _sessionsByHash.removeWhere((h, _) => h != keepHash);
          await _persistSessions();
          await _sendJson(res, HttpStatus.ok, {'changed': true});
          return;
        }

        if (path == '/api/v1/auth/sessions' && req.method == 'GET') {
          await _persistSessions();
          await _sendJson(res, HttpStatus.ok, {
            'sessions': [
              for (final s in _sessionsByHash.values)
                {
                  'id': s['id'],
                  'email': s['email'],
                  'ip': s['ip'],
                  'createdAt': s['createdAt'],
                  'expiresAt': s['expiresAt'],
                },
            ],
          });
          return;
        }

        if (path == '/api/v1/auth/logout-all' && req.method == 'POST') {
          _sessionsByHash.clear();
          await _persistSessions();
          _clearSessionCookie(req, res);
          await _sendJson(res, HttpStatus.ok, {'revokedAll': true});
          return;
        }

        if (path == '/api/v1/auth/tokens' && req.method == 'GET') {
          await _sendJson(res, HttpStatus.ok, {
            'tokens': [
              for (final t in _apiTokensByHash.values)
                {
                  'id': t['id'],
                  'name': t['name'],
                  'prefix': t['prefix'],
                  'createdAt': t['createdAt'],
                  'lastUsedAt': t['lastUsedAt'],
                },
            ],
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
          final hash = sha256Hex(rawPat);
          final id = 'tok-${generateToken(8)}';
          final meta = {
            'id': id,
            'name': name,
            'prefix': rawPat.substring(0, 12),
            'tokenHash': hash,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
            'lastUsedAt': null,
          };
          _apiTokensByHash[hash] = meta;
          await _persistApiTokens();
          await _sendJson(res, HttpStatus.created, {
            'id': id,
            'name': name,
            'prefix': meta['prefix'],
            'token': rawPat, // Returned ONCE at creation time only
            'createdAt': meta['createdAt'],
          });
          return;
        }

        if (path.startsWith('/api/v1/auth/tokens/') && req.method == 'DELETE') {
          final targetId = path.substring('/api/v1/auth/tokens/'.length).trim();
          final before = _apiTokensByHash.length;
          _apiTokensByHash.removeWhere((_, t) => t['id'] == targetId);
          if (_apiTokensByHash.length == before) {
            await _sendJson(res, HttpStatus.notFound, {
              'error': 'Token "$targetId" not found.',
            });
            return;
          }
          await _persistApiTokens();
          await _sendJson(res, HttpStatus.ok, {'revoked': targetId});
          return;
        }

        if (path == '/api/v1/server/info' && req.method == 'GET') {
          final workspaces = await _loadWorkspaces();
          await _sendJson(res, HttpStatus.ok, {
            'service': 'antic-server',
            'version': '0.1.0',
            'os': Platform.operatingSystem,
            'osVersion': Platform.operatingSystemVersion,
            'processors': Platform.numberOfProcessors,
            'dataDir': dataDir.path,
            'workspaceCount': workspaces.length,
            'ollamaHost': ollamaHost.isNotEmpty ? '/api/v1/proxy/ollama' : '',
            'comfyUiHost': comfyUiHost.isNotEmpty ? '/api/v1/proxy/comfyui' : '',
          });
          return;
        }

        if (path == '/api/v1/workspaces' && req.method == 'GET') {
          final workspaces = await _loadWorkspaces();
          await _sendJson(res, HttpStatus.ok, {'workspaces': workspaces});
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
            'deployment': 'self_hosted',
            'location': wsPath,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          };
          final all = await _loadWorkspaces();
          all.add(entry);
          await _saveWorkspaces(all);
          await _sendJson(res, HttpStatus.created, entry);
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
      if (!allowUnauthenticated && !_isAuthorized(req)) {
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
    final title = isSetup ? 'ANTIC Server — First-Run Setup' : 'ANTIC Server — Sign In';
    final heading = isSetup ? 'Create Admin Account' : 'Sign in to ANTIC';
    final subtitle = isSetup
        ? 'First-time setup: create your owner credentials to unlock this ANTIC server.'
        : 'Authenticate to access your self-hosted ANTIC workspace.';
    final endpoint = isSetup ? '/api/v1/auth/setup' : '/api/v1/auth/login';
    final btnLabel = isSetup ? 'Create Account & Launch' : 'Sign In';
    final nameField = isSetup
        ? '<label>Your Name<input id="name" type="text" required placeholder="Adam" autocomplete="name"/></label>'
        : '';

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
    <h1>$heading</h1>
    <p>$subtitle</p>
    $nameField
    <label>Email<input id="email" type="email" required placeholder="you@domain.com" autocomplete="email"/></label>
    <label>Password<input id="pw" type="password" required minlength="8" placeholder="Minimum 8 characters" autocomplete="${isSetup ? 'new-password' : 'current-password'}"/></label>
    <button type="submit">$btnLabel</button>
    <div id="err"></div>
  </form>
  <script>
    document.getElementById('f').addEventListener('submit', async (e) => {
      e.preventDefault();
      const err = document.getElementById('err');
      err.textContent = '';
      const payload = {
        email: document.getElementById('email').value.trim(),
        password: document.getElementById('pw').value,
      };
      const nameEl = document.getElementById('name');
      if (nameEl) payload.name = nameEl.value.trim();
      const res = await fetch('$endpoint', {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify(payload),
      });
      const data = await res.json().catch(() => ({}));
      if (res.ok) { location.reload(); }
      else { err.textContent = data.error || 'Authentication failed.'; }
    });
  </script>
</body>
</html>''');
    await res.close();
  }

  File get _workspacesManifest =>
      File('${dataDir.path}${Platform.pathSeparator}workspaces.json');

  Future<List<Map<String, dynamic>>> _loadWorkspaces() async {
    if (!await _workspacesManifest.exists()) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(await _workspacesManifest.readAsString());
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
    } catch (_) {}
    return <Map<String, dynamic>>[];
  }

  Future<void> _saveWorkspaces(List<Map<String, dynamic>> list) async {
    await _workspacesManifest.writeAsString(
      const JsonEncoder.withIndent('  ').convert(list),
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
