import 'dart:io';

import 'package:mysql_client/mysql_client.dart' as my;
import 'package:postgres/postgres.dart' as pg;
import 'package:sqlite3/sqlite3.dart' as sq;

/// Provider-independent SQL persistence contract for `antic-server`.
///
/// Automatically selects:
/// - **SQLite (WAL mode)** when `DATABASE_URL` is empty or `sqlite://...`
/// - **PostgreSQL (pooled)** when `DATABASE_URL` is `postgres://...` or `postgresql://...`
/// - **MySQL / MariaDB (pooled)** when `DATABASE_URL` is `mysql://...` or `mariadb://...`
///
/// Stores `server_users`, `server_sessions`, `server_api_tokens`, and
/// `server_workspaces` in transactional SQL tables (never flat JSON files).
abstract interface class AnticServerStore {
  String get engineName;

  Future<Map<String, dynamic>?> getAdminUser();
  Future<void> upsertAdminUser({
    required String name,
    required String email,
    required String salt,
    required String passwordHash,
    bool mustChangePassword = false,
  });

  Future<void> insertSession(Map<String, dynamic> session);
  Future<Map<String, dynamic>?> findValidSessionByHash(String tokenHash);
  Future<List<Map<String, dynamic>>> listValidSessions();
  Future<void> deleteSessionByHash(String tokenHash);
  Future<void> deleteSessionsExceptHash(String? keepHash);
  Future<void> deleteAllSessions();

  Future<void> insertApiToken(Map<String, dynamic> token);
  Future<Map<String, dynamic>?> findApiTokenByHash(String tokenHash);
  Future<void> touchApiToken(String tokenHash);
  Future<List<Map<String, dynamic>>> listApiTokens();
  Future<bool> deleteApiTokenById(String id);

  Future<List<Map<String, dynamic>>> listWorkspaces();
  Future<void> insertWorkspace(Map<String, dynamic> ws);
  Future<bool> updateWorkspace(String id, {required String name, String? description});
  Future<bool> deleteWorkspace(String id);

  Future<Map<String, String>> getHostPrefs();
  Future<void> saveHostPrefs(Map<String, String> prefs);

  Future<void> insertPasskey(Map<String, dynamic> passkey);
  Future<Map<String, dynamic>?> findPasskeyById(String credentialId);
  Future<List<Map<String, dynamic>>> listPasskeys();
  Future<void> touchPasskey(String credentialId, int signCount);
  Future<bool> deletePasskeyById(String credentialId);

  Future<void> close();

  /// Opens the configured SQL backend from [databaseUrl], defaulting to
  /// `<dataDir>/antic_server.sqlite` when [databaseUrl] is empty.
  static Future<AnticServerStore> open({
    required Directory dataDir,
    String databaseUrl = '',
  }) async {
    final trimmed = databaseUrl.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase().startsWith('sqlite://')) {
      final path = trimmed.isEmpty
          ? '${dataDir.path}${Platform.pathSeparator}antic_server.sqlite'
          : trimmed.substring('sqlite://'.length);
      return SqliteServerStore.open(path);
    }
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('postgres://') || lower.startsWith('postgresql://')) {
      return PostgresServerStore.open(trimmed);
    }
    if (lower.startsWith('mysql://') || lower.startsWith('mariadb://')) {
      return MysqlServerStore.open(trimmed);
    }
    throw ArgumentError(
      'Unsupported DATABASE_URL scheme "$trimmed". '
      'Supported: empty/sqlite://<path>, postgres://..., postgresql://..., mysql://..., mariadb://...',
    );
  }
}

/// SQLite implementation (WAL mode + 5s busy timeout) for local/single-node servers.
class SqliteServerStore implements AnticServerStore {
  SqliteServerStore._(this._db);

  final sq.Database _db;

  @override
  String get engineName => 'sqlite';

  static Future<SqliteServerStore> open(String dbPath) async {
    final parent = File(dbPath).parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    final db = sq.sqlite3.open(dbPath);
    db.execute('PRAGMA journal_mode = WAL;');
    db.execute('PRAGMA synchronous = NORMAL;');
    db.execute('PRAGMA busy_timeout = 1000;');
    db.execute('PRAGMA foreign_keys = ON;');
    db.execute('''
      CREATE TABLE IF NOT EXISTS server_users (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        salt TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'owner',
        must_change_password INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS server_sessions (
        id TEXT PRIMARY KEY,
        token_hash TEXT NOT NULL UNIQUE,
        email TEXT NOT NULL,
        name TEXT NOT NULL,
        ip TEXT NOT NULL DEFAULT '',
        user_agent TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS server_api_tokens (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        prefix TEXT NOT NULL,
        token_hash TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL,
        last_used_at TEXT
      );
      CREATE TABLE IF NOT EXISTS server_workspaces (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT,
        deployment TEXT NOT NULL,
        location TEXT NOT NULL,
        created_at TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS server_host_prefs (
        pref_key TEXT PRIMARY KEY,
        pref_value TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS server_passkeys (
        id TEXT PRIMARY KEY,
        user_email TEXT NOT NULL,
        name TEXT NOT NULL,
        public_key TEXT NOT NULL,
        algorithm INTEGER NOT NULL DEFAULT -7,
        sign_count INTEGER NOT NULL DEFAULT 0,
        transports TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        last_used_at TEXT
      );
    ''');
    try {
      db.execute(
        'ALTER TABLE server_users ADD COLUMN must_change_password INTEGER NOT NULL DEFAULT 0;',
      );
    } catch (_) {}
    try {
      db.execute('ALTER TABLE server_workspaces ADD COLUMN description TEXT;');
    } catch (_) {}
    return SqliteServerStore._(db);
  }

  @override
  Future<Map<String, dynamic>?> getAdminUser() async {
    final rows = _db.select(
      "SELECT id, name, email, salt, password_hash, role, must_change_password, updated_at FROM server_users WHERE role = 'owner' LIMIT 1",
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return {
      'id': r['id'],
      'name': r['name'],
      'email': r['email'],
      'salt': r['salt'],
      'passwordHash': r['password_hash'],
      'role': r['role'],
      'mustChangePassword': r['must_change_password'] == 1,
      'updatedAt': r['updated_at'],
    };
  }

  @override
  Future<void> upsertAdminUser({
    required String name,
    required String email,
    required String salt,
    required String passwordHash,
    bool mustChangePassword = false,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute(
      '''
      INSERT INTO server_users (id, name, email, salt, password_hash, role, must_change_password, updated_at)
      VALUES ('owner', ?, ?, ?, ?, 'owner', ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        email = excluded.email,
        salt = excluded.salt,
        password_hash = excluded.password_hash,
        must_change_password = excluded.must_change_password,
        updated_at = excluded.updated_at
      ''',
      [
        name.trim(),
        email.trim().toLowerCase(),
        salt,
        passwordHash,
        mustChangePassword ? 1 : 0,
        now,
      ],
    );
  }

  @override
  Future<void> insertSession(Map<String, dynamic> s) async {
    _db.execute(
      '''
      INSERT INTO server_sessions (id, token_hash, email, name, ip, user_agent, created_at, expires_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        s['id'],
        s['tokenHash'],
        s['email'],
        s['name'],
        s['ip'] ?? '',
        s['userAgent'] ?? '',
        s['createdAt'],
        s['expiresAt'],
      ],
    );
  }

  @override
  Future<Map<String, dynamic>?> findValidSessionByHash(String tokenHash) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final rows = _db.select(
      'SELECT id, token_hash, email, name, ip, user_agent, created_at, expires_at '
      'FROM server_sessions WHERE token_hash = ? AND expires_at > ? LIMIT 1',
      [tokenHash, now],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return {
      'id': r['id'],
      'tokenHash': r['token_hash'],
      'email': r['email'],
      'name': r['name'],
      'ip': r['ip'],
      'userAgent': r['user_agent'],
      'createdAt': r['created_at'],
      'expiresAt': r['expires_at'],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listValidSessions() async {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute('DELETE FROM server_sessions WHERE expires_at <= ?', [now]);
    final rows = _db.select(
      'SELECT id, email, name, ip, created_at, expires_at FROM server_sessions ORDER BY created_at DESC',
    );
    return [
      for (final r in rows)
        {
          'id': r['id'],
          'email': r['email'],
          'name': r['name'],
          'ip': r['ip'],
          'createdAt': r['created_at'],
          'expiresAt': r['expires_at'],
        },
    ];
  }

  @override
  Future<void> deleteSessionByHash(String tokenHash) async {
    _db.execute('DELETE FROM server_sessions WHERE token_hash = ?', [tokenHash]);
  }

  @override
  Future<void> deleteSessionsExceptHash(String? keepHash) async {
    if (keepHash == null) {
      _db.execute('DELETE FROM server_sessions');
    } else {
      _db.execute(
        'DELETE FROM server_sessions WHERE token_hash != ?',
        [keepHash],
      );
    }
  }

  @override
  Future<void> deleteAllSessions() async {
    _db.execute('DELETE FROM server_sessions');
  }

  @override
  Future<void> insertApiToken(Map<String, dynamic> t) async {
    _db.execute(
      '''
      INSERT INTO server_api_tokens (id, name, prefix, token_hash, created_at, last_used_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ''',
      [
        t['id'],
        t['name'],
        t['prefix'],
        t['tokenHash'],
        t['createdAt'],
        t['lastUsedAt'],
      ],
    );
  }

  @override
  Future<Map<String, dynamic>?> findApiTokenByHash(String tokenHash) async {
    final rows = _db.select(
      'SELECT id, name, prefix, token_hash, created_at, last_used_at '
      'FROM server_api_tokens WHERE token_hash = ? LIMIT 1',
      [tokenHash],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return {
      'id': r['id'],
      'name': r['name'],
      'prefix': r['prefix'],
      'tokenHash': r['token_hash'],
      'createdAt': r['created_at'],
      'lastUsedAt': r['last_used_at'],
    };
  }

  @override
  Future<void> touchApiToken(String tokenHash) async {
    _db.execute(
      'UPDATE server_api_tokens SET last_used_at = ? WHERE token_hash = ?',
      [DateTime.now().toUtc().toIso8601String(), tokenHash],
    );
  }

  @override
  Future<List<Map<String, dynamic>>> listApiTokens() async {
    final rows = _db.select(
      'SELECT id, name, prefix, created_at, last_used_at FROM server_api_tokens ORDER BY created_at DESC',
    );
    return [
      for (final r in rows)
        {
          'id': r['id'],
          'name': r['name'],
          'prefix': r['prefix'],
          'createdAt': r['created_at'],
          'lastUsedAt': r['last_used_at'],
        },
    ];
  }

  @override
  Future<bool> deleteApiTokenById(String id) async {
    final before = _db.select(
      'SELECT COUNT(*) AS c FROM server_api_tokens WHERE id = ?',
      [id],
    ).first['c'] as int;
    if (before == 0) return false;
    _db.execute('DELETE FROM server_api_tokens WHERE id = ?', [id]);
    return true;
  }

  @override
  Future<List<Map<String, dynamic>>> listWorkspaces() async {
    final rows = _db.select(
      'SELECT id, name, description, deployment, location, created_at FROM server_workspaces ORDER BY created_at DESC',
    );
    return [
      for (final r in rows)
        {
          'id': r['id'],
          'name': r['name'],
          'description': r['description'],
          'deployment': r['deployment'],
          'location': r['location'],
          'createdAt': r['created_at'],
        },
    ];
  }

  @override
  Future<void> insertWorkspace(Map<String, dynamic> ws) async {
    _db.execute(
      '''
      INSERT INTO server_workspaces (id, name, description, deployment, location, created_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ''',
      [
        ws['id'],
        ws['name'],
        ws['description'],
        ws['deployment'],
        ws['location'],
        ws['createdAt'],
      ],
    );
  }

  @override
  Future<bool> updateWorkspace(
    String id, {
    required String name,
    String? description,
  }) async {
    _db.execute(
      'UPDATE server_workspaces SET name = ?, description = ? WHERE id = ?',
      [name, description, id],
    );
    return _db.updatedRows > 0;
  }

  @override
  Future<bool> deleteWorkspace(String id) async {
    _db.execute('DELETE FROM server_workspaces WHERE id = ?', [id]);
    return _db.updatedRows > 0;
  }

  @override
  Future<Map<String, String>> getHostPrefs() async {
    final rows = _db.select(
      'SELECT pref_key, pref_value FROM server_host_prefs',
    );
    return {
      for (final r in rows)
        r['pref_key'].toString(): r['pref_value'].toString(),
    };
  }

  @override
  Future<void> saveHostPrefs(Map<String, String> prefs) async {
    for (final e in prefs.entries) {
      _db.execute(
        'INSERT OR REPLACE INTO server_host_prefs (pref_key, pref_value) VALUES (?, ?)',
        [e.key, e.value],
      );
    }
  }

  @override
  Future<void> insertPasskey(Map<String, dynamic> pk) async {
    _db.execute(
      '''
      INSERT OR REPLACE INTO server_passkeys
        (id, user_email, name, public_key, algorithm, sign_count, transports, created_at, last_used_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        pk['id'],
        pk['userEmail'],
        pk['name'],
        pk['publicKey'],
        pk['algorithm'] ?? -7,
        pk['signCount'] ?? 0,
        pk['transports'] ?? '',
        pk['createdAt'],
        pk['lastUsedAt'],
      ],
    );
  }

  @override
  Future<Map<String, dynamic>?> findPasskeyById(String credentialId) async {
    final rows = _db.select(
      'SELECT id, user_email, name, public_key, algorithm, sign_count, transports, created_at, last_used_at '
      'FROM server_passkeys WHERE id = ? LIMIT 1',
      [credentialId],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return {
      'id': r['id'],
      'userEmail': r['user_email'],
      'name': r['name'],
      'publicKey': r['public_key'],
      'algorithm': r['algorithm'],
      'signCount': r['sign_count'],
      'transports': r['transports'],
      'createdAt': r['created_at'],
      'lastUsedAt': r['last_used_at'],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listPasskeys() async {
    final rows = _db.select(
      'SELECT id, user_email, name, algorithm, sign_count, transports, created_at, last_used_at '
      'FROM server_passkeys ORDER BY created_at DESC',
    );
    return [
      for (final r in rows)
        {
          'id': r['id'],
          'userEmail': r['user_email'],
          'name': r['name'],
          'algorithm': r['algorithm'],
          'signCount': r['sign_count'],
          'transports': r['transports'],
          'createdAt': r['created_at'],
          'lastUsedAt': r['last_used_at'],
        },
    ];
  }

  @override
  Future<void> touchPasskey(String credentialId, int signCount) async {
    _db.execute(
      'UPDATE server_passkeys SET sign_count = ?, last_used_at = ? WHERE id = ?',
      [signCount, DateTime.now().toUtc().toIso8601String(), credentialId],
    );
  }

  @override
  Future<bool> deletePasskeyById(String credentialId) async {
    final before = _db.select(
      'SELECT COUNT(*) AS c FROM server_passkeys WHERE id = ?',
      [credentialId],
    ).first['c'] as int;
    if (before == 0) return false;
    _db.execute('DELETE FROM server_passkeys WHERE id = ?', [credentialId]);
    return true;
  }

  @override
  Future<void> close() async {
    _db.close();
  }
}

/// Pooled PostgreSQL implementation for multi-user / high-concurrency servers.
class PostgresServerStore implements AnticServerStore {
  PostgresServerStore._(this._pool);

  final pg.Pool<void> _pool;

  @override
  String get engineName => 'postgresql';

  static Future<PostgresServerStore> open(String databaseUrl) async {
    final uri = Uri.parse(databaseUrl);
    final userInfo = uri.userInfo.split(':');
    final username = userInfo.isNotEmpty && userInfo.first.isNotEmpty
        ? Uri.decodeComponent(userInfo.first)
        : 'postgres';
    final password = userInfo.length > 1
        ? Uri.decodeComponent(userInfo.sublist(1).join(':'))
        : '';
    final dbName = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : 'antic';
    final sslParam = (uri.queryParameters['sslmode'] ?? '').toLowerCase();
    final sslMode = switch (sslParam) {
      'verify-full' => pg.SslMode.verifyFull,
      'verify-ca' || 'require' => pg.SslMode.require,
      _ => pg.SslMode.disable,
    };

    final pool = pg.Pool<void>.withEndpoints(
      [
        pg.Endpoint(
          host: uri.host,
          port: uri.hasPort ? uri.port : 5432,
          database: dbName,
          username: username,
          password: password,
        ),
      ],
      settings: pg.PoolSettings(
        maxConnectionCount: 10,
        sslMode: sslMode,
      ),
    );

    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_users (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        salt TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'owner',
        must_change_password INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');
    try {
      await pool.execute(
        'ALTER TABLE server_users ADD COLUMN IF NOT EXISTS must_change_password INTEGER NOT NULL DEFAULT 0',
      );
    } catch (_) {}
    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_sessions (
        id TEXT PRIMARY KEY,
        token_hash TEXT NOT NULL UNIQUE,
        email TEXT NOT NULL,
        name TEXT NOT NULL,
        ip TEXT NOT NULL DEFAULT '',
        user_agent TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL
      )
    ''');
    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_api_tokens (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        prefix TEXT NOT NULL,
        token_hash TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL,
        last_used_at TEXT
      )
    ''');
    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_workspaces (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT,
        deployment TEXT NOT NULL,
        location TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_host_prefs (
        pref_key TEXT PRIMARY KEY,
        pref_value TEXT NOT NULL
      )
    ''');
    try {
      await pool.execute(
        'ALTER TABLE server_workspaces ADD COLUMN IF NOT EXISTS description TEXT',
      );
    } catch (_) {}
    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_passkeys (
        id TEXT PRIMARY KEY,
        user_email TEXT NOT NULL,
        name TEXT NOT NULL,
        public_key TEXT NOT NULL,
        algorithm INTEGER NOT NULL DEFAULT -7,
        sign_count INTEGER NOT NULL DEFAULT 0,
        transports TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        last_used_at TEXT
      )
    ''');

    return PostgresServerStore._(pool);
  }

  @override
  Future<Map<String, dynamic>?> getAdminUser() async {
    final res = await _pool.execute(
      "SELECT id, name, email, salt, password_hash, role, must_change_password, updated_at FROM server_users WHERE role = 'owner' LIMIT 1",
    );
    if (res.isEmpty) return null;
    final r = res.first;
    return {
      'id': r[0],
      'name': r[1],
      'email': r[2],
      'salt': r[3],
      'passwordHash': r[4],
      'role': r[5],
      'mustChangePassword': r[6] == 1 || r[6] == true,
      'updatedAt': r[7],
    };
  }

  @override
  Future<void> upsertAdminUser({
    required String name,
    required String email,
    required String salt,
    required String passwordHash,
    bool mustChangePassword = false,
  }) async {
    await _pool.execute(
      pg.Sql.named('''
        INSERT INTO server_users (id, name, email, salt, password_hash, role, must_change_password, updated_at)
        VALUES ('owner', @name, @email, @salt, @hash, 'owner', @mustChange, @updatedAt)
        ON CONFLICT (id) DO UPDATE SET
          name = EXCLUDED.name,
          email = EXCLUDED.email,
          salt = EXCLUDED.salt,
          password_hash = EXCLUDED.password_hash,
          must_change_password = EXCLUDED.must_change_password,
          updated_at = EXCLUDED.updated_at
      '''),
      parameters: {
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'salt': salt,
        'hash': passwordHash,
        'mustChange': mustChangePassword ? 1 : 0,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  @override
  Future<void> insertSession(Map<String, dynamic> s) async {
    await _pool.execute(
      pg.Sql.named('''
        INSERT INTO server_sessions (id, token_hash, email, name, ip, user_agent, created_at, expires_at)
        VALUES (@id, @hash, @email, @name, @ip, @ua, @createdAt, @expiresAt)
      '''),
      parameters: {
        'id': s['id'],
        'hash': s['tokenHash'],
        'email': s['email'],
        'name': s['name'],
        'ip': s['ip'] ?? '',
        'ua': s['userAgent'] ?? '',
        'createdAt': s['createdAt'],
        'expiresAt': s['expiresAt'],
      },
    );
  }

  @override
  Future<Map<String, dynamic>?> findValidSessionByHash(String tokenHash) async {
    final res = await _pool.execute(
      pg.Sql.named(
        'SELECT id, token_hash, email, name, ip, user_agent, created_at, expires_at '
        'FROM server_sessions WHERE token_hash = @hash AND expires_at > @now LIMIT 1',
      ),
      parameters: {
        'hash': tokenHash,
        'now': DateTime.now().toUtc().toIso8601String(),
      },
    );
    if (res.isEmpty) return null;
    final r = res.first;
    return {
      'id': r[0],
      'tokenHash': r[1],
      'email': r[2],
      'name': r[3],
      'ip': r[4],
      'userAgent': r[5],
      'createdAt': r[6],
      'expiresAt': r[7],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listValidSessions() async {
    final now = DateTime.now().toUtc().toIso8601String();
    await _pool.execute(
      pg.Sql.named('DELETE FROM server_sessions WHERE expires_at <= @now'),
      parameters: {'now': now},
    );
    final res = await _pool.execute(
      'SELECT id, email, name, ip, created_at, expires_at FROM server_sessions ORDER BY created_at DESC',
    );
    return [
      for (final r in res)
        {
          'id': r[0],
          'email': r[1],
          'name': r[2],
          'ip': r[3],
          'createdAt': r[4],
          'expiresAt': r[5],
        },
    ];
  }

  @override
  Future<void> deleteSessionByHash(String tokenHash) async {
    await _pool.execute(
      pg.Sql.named('DELETE FROM server_sessions WHERE token_hash = @hash'),
      parameters: {'hash': tokenHash},
    );
  }

  @override
  Future<void> deleteSessionsExceptHash(String? keepHash) async {
    if (keepHash == null) {
      await _pool.execute('DELETE FROM server_sessions');
    } else {
      await _pool.execute(
        pg.Sql.named('DELETE FROM server_sessions WHERE token_hash != @hash'),
        parameters: {'hash': keepHash},
      );
    }
  }

  @override
  Future<void> deleteAllSessions() async {
    await _pool.execute('DELETE FROM server_sessions');
  }

  @override
  Future<void> insertApiToken(Map<String, dynamic> t) async {
    await _pool.execute(
      pg.Sql.named('''
        INSERT INTO server_api_tokens (id, name, prefix, token_hash, created_at, last_used_at)
        VALUES (@id, @name, @prefix, @hash, @createdAt, @lastUsedAt)
      '''),
      parameters: {
        'id': t['id'],
        'name': t['name'],
        'prefix': t['prefix'],
        'hash': t['tokenHash'],
        'createdAt': t['createdAt'],
        'lastUsedAt': t['lastUsedAt'],
      },
    );
  }

  @override
  Future<Map<String, dynamic>?> findApiTokenByHash(String tokenHash) async {
    final res = await _pool.execute(
      pg.Sql.named(
        'SELECT id, name, prefix, token_hash, created_at, last_used_at '
        'FROM server_api_tokens WHERE token_hash = @hash LIMIT 1',
      ),
      parameters: {'hash': tokenHash},
    );
    if (res.isEmpty) return null;
    final r = res.first;
    return {
      'id': r[0],
      'name': r[1],
      'prefix': r[2],
      'tokenHash': r[3],
      'createdAt': r[4],
      'lastUsedAt': r[5],
    };
  }

  @override
  Future<void> touchApiToken(String tokenHash) async {
    await _pool.execute(
      pg.Sql.named(
        'UPDATE server_api_tokens SET last_used_at = @now WHERE token_hash = @hash',
      ),
      parameters: {
        'now': DateTime.now().toUtc().toIso8601String(),
        'hash': tokenHash,
      },
    );
  }

  @override
  Future<List<Map<String, dynamic>>> listApiTokens() async {
    final res = await _pool.execute(
      'SELECT id, name, prefix, created_at, last_used_at FROM server_api_tokens ORDER BY created_at DESC',
    );
    return [
      for (final r in res)
        {
          'id': r[0],
          'name': r[1],
          'prefix': r[2],
          'createdAt': r[3],
          'lastUsedAt': r[4],
        },
    ];
  }

  @override
  Future<bool> deleteApiTokenById(String id) async {
    final res = await _pool.execute(
      pg.Sql.named('DELETE FROM server_api_tokens WHERE id = @id'),
      parameters: {'id': id},
    );
    return res.affectedRows > 0;
  }

  @override
  Future<List<Map<String, dynamic>>> listWorkspaces() async {
    final res = await _pool.execute(
      'SELECT id, name, description, deployment, location, created_at FROM server_workspaces ORDER BY created_at DESC',
    );
    return [
      for (final r in res)
        {
          'id': r[0],
          'name': r[1],
          'description': r[2],
          'deployment': r[3],
          'location': r[4],
          'createdAt': r[5],
        },
    ];
  }

  @override
  Future<void> insertWorkspace(Map<String, dynamic> ws) async {
    await _pool.execute(
      pg.Sql.named('''
        INSERT INTO server_workspaces (id, name, description, deployment, location, created_at)
        VALUES (@id, @name, @description, @deployment, @location, @createdAt)
      '''),
      parameters: {
        'id': ws['id'],
        'name': ws['name'],
        'description': ws['description'],
        'deployment': ws['deployment'],
        'location': ws['location'],
        'createdAt': ws['createdAt'],
      },
    );
  }

  @override
  Future<bool> updateWorkspace(
    String id, {
    required String name,
    String? description,
  }) async {
    final res = await _pool.execute(
      pg.Sql.named(
        'UPDATE server_workspaces SET name = @name, description = @description WHERE id = @id',
      ),
      parameters: {'id': id, 'name': name, 'description': description},
    );
    return res.affectedRows > 0;
  }

  @override
  Future<bool> deleteWorkspace(String id) async {
    final res = await _pool.execute(
      pg.Sql.named('DELETE FROM server_workspaces WHERE id = @id'),
      parameters: {'id': id},
    );
    return res.affectedRows > 0;
  }

  @override
  Future<Map<String, String>> getHostPrefs() async {
    final res = await _pool.execute(
      'SELECT pref_key, pref_value FROM server_host_prefs',
    );
    return {for (final r in res) '${r[0]}': '${r[1]}'};
  }

  @override
  Future<void> saveHostPrefs(Map<String, String> prefs) async {
    for (final e in prefs.entries) {
      await _pool.execute(
        pg.Sql.named('''
          INSERT INTO server_host_prefs (pref_key, pref_value)
          VALUES (@k, @v)
          ON CONFLICT (pref_key) DO UPDATE SET pref_value = EXCLUDED.pref_value
        '''),
        parameters: {'k': e.key, 'v': e.value},
      );
    }
  }

  @override
  Future<void> insertPasskey(Map<String, dynamic> pk) async {
    await _pool.execute(
      pg.Sql.named('''
        INSERT INTO server_passkeys
          (id, user_email, name, public_key, algorithm, sign_count, transports, created_at, last_used_at)
        VALUES (@id, @email, @name, @pubKey, @alg, @sc, @tr, @createdAt, @lastUsedAt)
        ON CONFLICT (id) DO UPDATE SET
          name = EXCLUDED.name,
          public_key = EXCLUDED.public_key,
          sign_count = EXCLUDED.sign_count,
          last_used_at = EXCLUDED.last_used_at
      '''),
      parameters: {
        'id': pk['id'],
        'email': pk['userEmail'],
        'name': pk['name'],
        'pubKey': pk['publicKey'],
        'alg': pk['algorithm'] ?? -7,
        'sc': pk['signCount'] ?? 0,
        'tr': pk['transports'] ?? '',
        'createdAt': pk['createdAt'],
        'lastUsedAt': pk['lastUsedAt'],
      },
    );
  }

  @override
  Future<Map<String, dynamic>?> findPasskeyById(String credentialId) async {
    final res = await _pool.execute(
      pg.Sql.named(
        'SELECT id, user_email, name, public_key, algorithm, sign_count, transports, created_at, last_used_at '
        'FROM server_passkeys WHERE id = @id LIMIT 1',
      ),
      parameters: {'id': credentialId},
    );
    if (res.isEmpty) return null;
    final r = res.first;
    return {
      'id': r[0],
      'userEmail': r[1],
      'name': r[2],
      'publicKey': r[3],
      'algorithm': r[4],
      'signCount': r[5],
      'transports': r[6],
      'createdAt': r[7],
      'lastUsedAt': r[8],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listPasskeys() async {
    final res = await _pool.execute(
      'SELECT id, user_email, name, algorithm, sign_count, transports, created_at, last_used_at '
      'FROM server_passkeys ORDER BY created_at DESC',
    );
    return [
      for (final r in res)
        {
          'id': r[0],
          'userEmail': r[1],
          'name': r[2],
          'algorithm': r[3],
          'signCount': r[4],
          'transports': r[5],
          'createdAt': r[6],
          'lastUsedAt': r[7],
        },
    ];
  }

  @override
  Future<void> touchPasskey(String credentialId, int signCount) async {
    await _pool.execute(
      pg.Sql.named(
        'UPDATE server_passkeys SET sign_count = @sc, last_used_at = @now WHERE id = @id',
      ),
      parameters: {
        'sc': signCount,
        'now': DateTime.now().toUtc().toIso8601String(),
        'id': credentialId,
      },
    );
  }

  @override
  Future<bool> deletePasskeyById(String credentialId) async {
    final res = await _pool.execute(
      pg.Sql.named('DELETE FROM server_passkeys WHERE id = @id'),
      parameters: {'id': credentialId},
    );
    return res.affectedRows > 0;
  }

  @override
  Future<void> close() => _pool.close();
}

/// Pooled MySQL / MariaDB implementation for `mysql://` and `mariadb://` URLs.
class MysqlServerStore implements AnticServerStore {
  MysqlServerStore._(this._pool, this._engineName);

  final my.MySQLConnectionPool _pool;
  final String _engineName;

  @override
  String get engineName => _engineName;

  static Future<MysqlServerStore> open(String databaseUrl) async {
    final uri = Uri.parse(databaseUrl);
    final userInfo = uri.userInfo.split(':');
    final username = userInfo.isNotEmpty && userInfo.first.isNotEmpty
        ? Uri.decodeComponent(userInfo.first)
        : 'root';
    final password = userInfo.length > 1
        ? Uri.decodeComponent(userInfo.sublist(1).join(':'))
        : '';
    final dbName = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : 'antic';
    final sslParam = (uri.queryParameters['sslmode'] ?? '').toLowerCase();
    final secure =
        sslParam == 'require' ||
        sslParam == 'verify-full' ||
        sslParam == 'verify-ca' ||
        sslParam == 'true';

    final pool = my.MySQLConnectionPool(
      host: uri.host,
      port: uri.hasPort ? uri.port : 3306,
      userName: username,
      password: password,
      databaseName: dbName,
      maxConnections: 10,
      secure: secure,
    );

    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_users (
        id VARCHAR(64) PRIMARY KEY,
        name VARCHAR(255) NOT NULL,
        email VARCHAR(255) NOT NULL UNIQUE,
        salt VARCHAR(255) NOT NULL,
        password_hash VARCHAR(255) NOT NULL,
        role VARCHAR(32) NOT NULL DEFAULT 'owner',
        must_change_password TINYINT(1) NOT NULL DEFAULT 0,
        updated_at VARCHAR(64) NOT NULL
      )
    ''');
    try {
      await pool.execute(
        'ALTER TABLE server_users ADD COLUMN must_change_password TINYINT(1) NOT NULL DEFAULT 0',
      );
    } catch (_) {}
    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_sessions (
        id VARCHAR(64) PRIMARY KEY,
        token_hash VARCHAR(128) NOT NULL UNIQUE,
        email VARCHAR(255) NOT NULL,
        name VARCHAR(255) NOT NULL,
        ip VARCHAR(128) NOT NULL DEFAULT '',
        user_agent TEXT NOT NULL,
        created_at VARCHAR(64) NOT NULL,
        expires_at VARCHAR(64) NOT NULL
      )
    ''');
    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_api_tokens (
        id VARCHAR(64) PRIMARY KEY,
        name VARCHAR(255) NOT NULL,
        prefix VARCHAR(32) NOT NULL,
        token_hash VARCHAR(128) NOT NULL UNIQUE,
        created_at VARCHAR(64) NOT NULL,
        last_used_at VARCHAR(64) NULL
      )
    ''');
    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_workspaces (
        id VARCHAR(128) PRIMARY KEY,
        name VARCHAR(255) NOT NULL,
        description TEXT NULL,
        deployment VARCHAR(64) NOT NULL,
        location TEXT NOT NULL,
        created_at VARCHAR(64) NOT NULL
      )
    ''');
    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_host_prefs (
        pref_key VARCHAR(128) PRIMARY KEY,
        pref_value TEXT NOT NULL
      )
    ''');
    try {
      await pool.execute(
        'ALTER TABLE server_workspaces ADD COLUMN description TEXT NULL',
      );
    } catch (_) {}
    await pool.execute('''
      CREATE TABLE IF NOT EXISTS server_passkeys (
        id VARCHAR(255) PRIMARY KEY,
        user_email VARCHAR(255) NOT NULL,
        name VARCHAR(255) NOT NULL,
        public_key TEXT NOT NULL,
        algorithm INT NOT NULL DEFAULT -7,
        sign_count INT NOT NULL DEFAULT 0,
        transports VARCHAR(255) NOT NULL DEFAULT '',
        created_at VARCHAR(64) NOT NULL,
        last_used_at VARCHAR(64) NULL
      )
    ''');

    final engine =
        databaseUrl.toLowerCase().startsWith('mariadb://') ? 'mariadb' : 'mysql';
    return MysqlServerStore._(pool, engine);
  }

  @override
  Future<Map<String, dynamic>?> getAdminUser() async {
    final res = await _pool.execute(
      "SELECT id, name, email, salt, password_hash, role, must_change_password, updated_at FROM server_users WHERE role = 'owner' LIMIT 1",
    );
    if (res.rows.isEmpty) return null;
    final r = res.rows.first;
    final mc = r.colByName('must_change_password');
    return {
      'id': r.colByName('id'),
      'name': r.colByName('name'),
      'email': r.colByName('email'),
      'salt': r.colByName('salt'),
      'passwordHash': r.colByName('password_hash'),
      'role': r.colByName('role'),
      'mustChangePassword': mc == '1' || mc == 'true',
      'updatedAt': r.colByName('updated_at'),
    };
  }

  @override
  Future<void> upsertAdminUser({
    required String name,
    required String email,
    required String salt,
    required String passwordHash,
    bool mustChangePassword = false,
  }) async {
    await _pool.execute(
      '''
      INSERT INTO server_users (id, name, email, salt, password_hash, role, must_change_password, updated_at)
      VALUES ('owner', :name, :email, :salt, :hash, 'owner', :mustChange, :updatedAt)
      ON DUPLICATE KEY UPDATE
        name = VALUES(name),
        email = VALUES(email),
        salt = VALUES(salt),
        password_hash = VALUES(password_hash),
        must_change_password = VALUES(must_change_password),
        updated_at = VALUES(updated_at)
      ''',
      {
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'salt': salt,
        'hash': passwordHash,
        'mustChange': mustChangePassword ? 1 : 0,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  @override
  Future<void> insertSession(Map<String, dynamic> s) async {
    await _pool.execute(
      '''
      INSERT INTO server_sessions (id, token_hash, email, name, ip, user_agent, created_at, expires_at)
      VALUES (:id, :hash, :email, :name, :ip, :ua, :createdAt, :expiresAt)
      ''',
      {
        'id': s['id'],
        'hash': s['tokenHash'],
        'email': s['email'],
        'name': s['name'],
        'ip': s['ip'] ?? '',
        'ua': s['userAgent'] ?? '',
        'createdAt': s['createdAt'],
        'expiresAt': s['expiresAt'],
      },
    );
  }

  @override
  Future<Map<String, dynamic>?> findValidSessionByHash(String tokenHash) async {
    final res = await _pool.execute(
      'SELECT id, token_hash, email, name, ip, user_agent, created_at, expires_at '
      'FROM server_sessions WHERE token_hash = :hash AND expires_at > :now LIMIT 1',
      {
        'hash': tokenHash,
        'now': DateTime.now().toUtc().toIso8601String(),
      },
    );
    if (res.rows.isEmpty) return null;
    final r = res.rows.first;
    return {
      'id': r.colByName('id'),
      'tokenHash': r.colByName('token_hash'),
      'email': r.colByName('email'),
      'name': r.colByName('name'),
      'ip': r.colByName('ip'),
      'userAgent': r.colByName('user_agent'),
      'createdAt': r.colByName('created_at'),
      'expiresAt': r.colByName('expires_at'),
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listValidSessions() async {
    final now = DateTime.now().toUtc().toIso8601String();
    await _pool.execute(
      'DELETE FROM server_sessions WHERE expires_at <= :now',
      {'now': now},
    );
    final res = await _pool.execute(
      'SELECT id, email, name, ip, created_at, expires_at FROM server_sessions ORDER BY created_at DESC',
    );
    return [
      for (final r in res.rows)
        {
          'id': r.colByName('id'),
          'email': r.colByName('email'),
          'name': r.colByName('name'),
          'ip': r.colByName('ip'),
          'createdAt': r.colByName('created_at'),
          'expiresAt': r.colByName('expires_at'),
        },
    ];
  }

  @override
  Future<void> deleteSessionByHash(String tokenHash) async {
    await _pool.execute(
      'DELETE FROM server_sessions WHERE token_hash = :hash',
      {'hash': tokenHash},
    );
  }

  @override
  Future<void> deleteSessionsExceptHash(String? keepHash) async {
    if (keepHash == null) {
      await _pool.execute('DELETE FROM server_sessions');
    } else {
      await _pool.execute(
        'DELETE FROM server_sessions WHERE token_hash != :hash',
        {'hash': keepHash},
      );
    }
  }

  @override
  Future<void> deleteAllSessions() async {
    await _pool.execute('DELETE FROM server_sessions');
  }

  @override
  Future<void> insertApiToken(Map<String, dynamic> t) async {
    await _pool.execute(
      '''
      INSERT INTO server_api_tokens (id, name, prefix, token_hash, created_at, last_used_at)
      VALUES (:id, :name, :prefix, :hash, :createdAt, :lastUsedAt)
      ''',
      {
        'id': t['id'],
        'name': t['name'],
        'prefix': t['prefix'],
        'hash': t['tokenHash'],
        'createdAt': t['createdAt'],
        'lastUsedAt': t['lastUsedAt'],
      },
    );
  }

  @override
  Future<Map<String, dynamic>?> findApiTokenByHash(String tokenHash) async {
    final res = await _pool.execute(
      'SELECT id, name, prefix, token_hash, created_at, last_used_at '
      'FROM server_api_tokens WHERE token_hash = :hash LIMIT 1',
      {'hash': tokenHash},
    );
    if (res.rows.isEmpty) return null;
    final r = res.rows.first;
    return {
      'id': r.colByName('id'),
      'name': r.colByName('name'),
      'prefix': r.colByName('prefix'),
      'tokenHash': r.colByName('token_hash'),
      'createdAt': r.colByName('created_at'),
      'lastUsedAt': r.colByName('last_used_at'),
    };
  }

  @override
  Future<void> touchApiToken(String tokenHash) async {
    await _pool.execute(
      'UPDATE server_api_tokens SET last_used_at = :now WHERE token_hash = :hash',
      {
        'now': DateTime.now().toUtc().toIso8601String(),
        'hash': tokenHash,
      },
    );
  }

  @override
  Future<List<Map<String, dynamic>>> listApiTokens() async {
    final res = await _pool.execute(
      'SELECT id, name, prefix, created_at, last_used_at FROM server_api_tokens ORDER BY created_at DESC',
    );
    return [
      for (final r in res.rows)
        {
          'id': r.colByName('id'),
          'name': r.colByName('name'),
          'prefix': r.colByName('prefix'),
          'createdAt': r.colByName('created_at'),
          'lastUsedAt': r.colByName('last_used_at'),
        },
    ];
  }

  @override
  Future<bool> deleteApiTokenById(String id) async {
    final res = await _pool.execute(
      'DELETE FROM server_api_tokens WHERE id = :id',
      {'id': id},
    );
    return res.affectedRows > BigInt.zero;
  }

  @override
  Future<List<Map<String, dynamic>>> listWorkspaces() async {
    final res = await _pool.execute(
      'SELECT id, name, description, deployment, location, created_at FROM server_workspaces ORDER BY created_at DESC',
    );
    return [
      for (final r in res.rows)
        {
          'id': r.colByName('id'),
          'name': r.colByName('name'),
          'description': r.colByName('description'),
          'deployment': r.colByName('deployment'),
          'location': r.colByName('location'),
          'createdAt': r.colByName('created_at'),
        },
    ];
  }

  @override
  Future<void> insertWorkspace(Map<String, dynamic> ws) async {
    await _pool.execute(
      '''
      INSERT INTO server_workspaces (id, name, description, deployment, location, created_at)
      VALUES (:id, :name, :description, :deployment, :location, :createdAt)
      ''',
      {
        'id': ws['id'],
        'name': ws['name'],
        'description': ws['description'],
        'deployment': ws['deployment'],
        'location': ws['location'],
        'createdAt': ws['createdAt'],
      },
    );
  }

  @override
  Future<bool> updateWorkspace(
    String id, {
    required String name,
    String? description,
  }) async {
    final res = await _pool.execute(
      'UPDATE server_workspaces SET name = :name, description = :description WHERE id = :id',
      {'id': id, 'name': name, 'description': description},
    );
    return res.affectedRows.toInt() > 0;
  }

  @override
  Future<bool> deleteWorkspace(String id) async {
    final res = await _pool.execute(
      'DELETE FROM server_workspaces WHERE id = :id',
      {'id': id},
    );
    return res.affectedRows.toInt() > 0;
  }

  @override
  Future<Map<String, String>> getHostPrefs() async {
    final res = await _pool.execute(
      'SELECT pref_key, pref_value FROM server_host_prefs',
    );
    return {
      for (final r in res.rows)
        '${r.colByName('pref_key')}': '${r.colByName('pref_value')}',
    };
  }

  @override
  Future<void> saveHostPrefs(Map<String, String> prefs) async {
    for (final e in prefs.entries) {
      await _pool.execute(
        '''
        INSERT INTO server_host_prefs (pref_key, pref_value)
        VALUES (:k, :v)
        ON DUPLICATE KEY UPDATE pref_value = VALUES(pref_value)
        ''',
        {'k': e.key, 'v': e.value},
      );
    }
  }

  @override
  Future<void> insertPasskey(Map<String, dynamic> pk) async {
    await _pool.execute(
      '''
      INSERT INTO server_passkeys
        (id, user_email, name, public_key, algorithm, sign_count, transports, created_at, last_used_at)
      VALUES (:id, :email, :name, :pubKey, :alg, :sc, :tr, :createdAt, :lastUsedAt)
      ON DUPLICATE KEY UPDATE
        name = VALUES(name),
        public_key = VALUES(public_key),
        sign_count = VALUES(sign_count),
        last_used_at = VALUES(last_used_at)
      ''',
      {
        'id': pk['id'],
        'email': pk['userEmail'],
        'name': pk['name'],
        'pubKey': pk['publicKey'],
        'alg': pk['algorithm'] ?? -7,
        'sc': pk['signCount'] ?? 0,
        'tr': pk['transports'] ?? '',
        'createdAt': pk['createdAt'],
        'lastUsedAt': pk['lastUsedAt'],
      },
    );
  }

  @override
  Future<Map<String, dynamic>?> findPasskeyById(String credentialId) async {
    final res = await _pool.execute(
      'SELECT id, user_email, name, public_key, algorithm, sign_count, transports, created_at, last_used_at '
      'FROM server_passkeys WHERE id = :id LIMIT 1',
      {'id': credentialId},
    );
    if (res.rows.isEmpty) return null;
    final r = res.rows.first;
    return {
      'id': r.colByName('id'),
      'userEmail': r.colByName('user_email'),
      'name': r.colByName('name'),
      'publicKey': r.colByName('public_key'),
      'algorithm': int.tryParse(r.colByName('algorithm') ?? '') ?? -7,
      'signCount': int.tryParse(r.colByName('sign_count') ?? '') ?? 0,
      'transports': r.colByName('transports') ?? '',
      'createdAt': r.colByName('created_at'),
      'lastUsedAt': r.colByName('last_used_at'),
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listPasskeys() async {
    final res = await _pool.execute(
      'SELECT id, user_email, name, algorithm, sign_count, transports, created_at, last_used_at '
      'FROM server_passkeys ORDER BY created_at DESC',
    );
    return [
      for (final r in res.rows)
        {
          'id': r.colByName('id'),
          'userEmail': r.colByName('user_email'),
          'name': r.colByName('name'),
          'algorithm': int.tryParse(r.colByName('algorithm') ?? '') ?? -7,
          'signCount': int.tryParse(r.colByName('sign_count') ?? '') ?? 0,
          'transports': r.colByName('transports') ?? '',
          'createdAt': r.colByName('created_at'),
          'lastUsedAt': r.colByName('last_used_at'),
        },
    ];
  }

  @override
  Future<void> touchPasskey(String credentialId, int signCount) async {
    await _pool.execute(
      'UPDATE server_passkeys SET sign_count = :sc, last_used_at = :now WHERE id = :id',
      {
        'sc': signCount,
        'now': DateTime.now().toUtc().toIso8601String(),
        'id': credentialId,
      },
    );
  }

  @override
  Future<bool> deletePasskeyById(String credentialId) async {
    final res = await _pool.execute(
      'DELETE FROM server_passkeys WHERE id = :id',
      {'id': credentialId},
    );
    return res.affectedRows > BigInt.zero;
  }

  @override
  Future<void> close() => _pool.close();
}
