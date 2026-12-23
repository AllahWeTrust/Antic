import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/app_prefs_provider.dart';
import '../../application/providers.dart';
import '../../application/workspace/workspace_list_controller.dart';
import '../../core/theme/antic_colors.dart';
import '../../core/widgets/antic_button.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';
import '../../infrastructure/platform/local_env_loader.dart';

String _hashPasswordSync(({String password, String salt}) args) {
  final key = utf8.encode(args.password);
  var digest = Hmac(sha256, key).convert(utf8.encode(args.salt)).bytes;
  for (var i = 0; i < 20000; i++) {
    digest = Hmac(sha256, key).convert(digest).bytes;
  }
  return base64UrlEncode(digest);
}

/// Reactive Web authentication session state (allows any screen to show the
/// signed-in email and trigger Sign Out).
class WebAuthSessionState {
  const WebAuthSessionState({
    this.authenticated = false,
    this.serverBacked = false,
    this.email = '',
    this.logoutVersion = 0,
  });

  final bool authenticated;
  final bool serverBacked;
  final String email;
  final int logoutVersion;

  WebAuthSessionState copyWith({
    bool? authenticated,
    bool? serverBacked,
    String? email,
    int? logoutVersion,
  }) => WebAuthSessionState(
    authenticated: authenticated ?? this.authenticated,
    serverBacked: serverBacked ?? this.serverBacked,
    email: email ?? this.email,
    logoutVersion: logoutVersion ?? this.logoutVersion,
  );
}

class WebAuthSessionController extends Notifier<WebAuthSessionState> {
  static const _apiBase = String.fromEnvironment('ANTIC_API_BASE_URL');

  @override
  WebAuthSessionState build() => const WebAuthSessionState();

  void setAuthenticated({required bool serverBacked, String email = ''}) {
    state = state.copyWith(
      authenticated: true,
      serverBacked: serverBacked,
      email: email,
    );
  }

  Future<void> signOut() async {
    if (state.serverBacked) {
      try {
        final root = _apiBase.trim().replaceAll(RegExp(r'/+$'), '');
        await Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 3),
            receiveTimeout: const Duration(seconds: 3),
            validateStatus: (s) => s != null && s < 600,
          ),
        ).post<dynamic>('$root/api/v1/auth/logout');
      } catch (_) {}
    }
    try {
      await ref.read(appPrefsStoreProvider).write('antic_local_session_v1', '');
    } catch (_) {}
    state = state.copyWith(
      authenticated: false,
      logoutVersion: state.logoutVersion + 1,
    );
  }
}

final webAuthSessionProvider =
    NotifierProvider<WebAuthSessionController, WebAuthSessionState>(
      WebAuthSessionController.new,
    );

/// Web authentication & first-run setup gate.
///
/// - On native desktop (`!kIsWeb`): passes [child] straight through (no-op).
/// - On Web (`kIsWeb`), works identically on BOTH:
///   1. **`antic-server` deployments** (Docker / Dokploy / bare-metal Linux):
///      checks `/api/v1/auth/status`, and posts to `/api/v1/auth/setup` or
///      `/api/v1/auth/login`.
///   2. **Static CDN deployments** (Vercel / Netlify / Cloudflare / GitHub Pages):
///      enforces a local salted+hashed Owner Account (Name, Email, Password)
///      stored in browser IndexedDB via [appPrefsStoreProvider], so the web app
///      NEVER opens unauthenticated on first visit or new sessions.
class WebAuthGate extends ConsumerStatefulWidget {
  const WebAuthGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WebAuthGate> createState() => _WebAuthGateState();
}

class _WebAuthGateState extends ConsumerState<WebAuthGate> {
  static const _apiBase = String.fromEnvironment('ANTIC_API_BASE_URL');
  static const _authDisabled =
      bool.fromEnvironment('ANTIC_WEB_AUTH_DISABLED') ||
      bool.fromEnvironment('ANTIC_AUTH_DISABLED');
  static const _localAuthKey = 'antic_web_owner_auth_v1';
  static const _localSessionKey = 'antic_local_session_v1';

  bool get _bypassAuth =>
      _authDisabled ||
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _currentPwCtrl = TextEditingController();
  final _confirmPwCtrl = TextEditingController();

  bool _checking = true;
  bool _authenticated = false;
  bool _setupRequired = false;
  bool _envVerifyRequired = false;
  bool _mustChangePassword = false;
  bool _serverBacked = false;
  bool _serverUnreachable = false;
  bool _busy = false;
  bool _obscurePw = true;
  bool _obscureConfirmPw = true;
  String? _error;
  String _initialLoginPassword = '';
  ({String email, String password})? _envBootstrapCreds;

  @override
  void initState() {
    super.initState();
    if (_bypassAuth) {
      _checking = false;
      _authenticated = true;
    } else {
      _checkAuthStatus();
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _pwCtrl.dispose();
    _currentPwCtrl.dispose();
    _confirmPwCtrl.dispose();
    super.dispose();
  }

  Future<String> _hashPassword(String password, String salt) =>
      compute(_hashPasswordSync, (password: password, salt: salt));

  String _randomSalt() {
    final rng = Random.secure();
    return base64UrlEncode(List<int>.generate(16, (_) => rng.nextInt(256)))
        .replaceAll('=', '');
  }

  String get _serverRoot => _apiBase.trim().replaceAll(RegExp(r'/+$'), '');

  /// When running against an `antic-server` (e.g., PC Cloudflare Tunnel or
  /// Dokploy/Docker), pulls the server's real workspaces into the local
  /// [workspaceRepositoryProvider] so the user sees their actual workspaces
  /// immediately upon login instead of an empty browser IndexedDB.
  Future<void> _syncServerWorkspaces() async {
    if (!_serverBacked) return;
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final res = await dio.get<dynamic>('$_serverRoot/api/v1/workspaces');
      if (res.statusCode != 200 || res.data is! Map) return;
      final list = (res.data as Map)['workspaces'];
      if (list is! List) return;
      final repo = ref.read(workspaceRepositoryProvider);
      final origin = _serverRoot.isNotEmpty
          ? _serverRoot
          : (kIsWeb ? Uri.base.origin : '');
      final now = DateTime.now().toUtc();
      var synced = 0;
      for (final raw in list) {
        if (raw is! Map) continue;
        final id = raw['id']?.toString() ?? '';
        final name = raw['name']?.toString() ?? '';
        if (id.isEmpty || name.isEmpty) continue;
        final existing = await repo.findById(id);
        final createdAt =
            DateTime.tryParse(raw['createdAt']?.toString() ?? '') ?? now;
        await repo.save(
          Workspace(
            id: id,
            name: name,
            description: raw['description']?.toString(),
            deployment: DeploymentType.custom,
            location: origin.isNotEmpty
                ? origin
                : (raw['location']?.toString() ?? ''),
            status: ConnectionStatus.ready,
            createdAt: existing?.createdAt ?? createdAt,
            lastUsedAt: existing?.lastUsedAt ?? now,
          ),
        );
        synced++;
      }
      if (synced > 0 && mounted) {
        ref.invalidate(workspaceListControllerProvider);
      }
    } catch (_) {}
  }

  Future<void> _checkAuthStatus() async {
    final store = ref.read(appPrefsStoreProvider);
    final originKey = kIsWeb
        ? 'antic_was_server_backed_${_serverRoot.isNotEmpty ? _serverRoot : Uri.base.origin}'
        : '';
    final wasServerBacked = originKey.isNotEmpty &&
        (await store.read(originKey))?.trim() == 'true';

    // 1. Probe antic-server `/api/v1/auth/status` on Web or when ANTIC_API_BASE_URL is set.
    //    Retry transient timeouts/5xx so a slow tunnel or restarting host NEVER
    //    falls back to a bogus "Create ANTIC Owner Account" screen.
    if (kIsWeb || _serverRoot.isNotEmpty) {
      bool confirmedStaticCdn = false;
      String? lastServerErr;
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          final res = await dio.get<dynamic>('$_serverRoot/api/v1/auth/status');
          if (res.statusCode == 200 && res.data is Map) {
            final data = res.data as Map;
            if (originKey.isNotEmpty && !wasServerBacked) {
              unawaited(store.write(originKey, 'true').catchError((_) {}));
            }
            if (!mounted) return;
            final isAuth = data['authenticated'] == true;
            final serverEmail = (data['user'] is Map)
                ? (data['user']['email']?.toString() ?? '')
                : '';
            final serverName = (data['user'] is Map)
                ? (data['user']['name']?.toString() ?? '').trim()
                : '';
            if (isAuth) {
              if (serverName.isNotEmpty) {
                await ref
                    .read(appPrefsProvider.notifier)
                    .setProfileName(serverName);
              }
              if (!mounted) return;
              ref
                  .read(webAuthSessionProvider.notifier)
                  .setAuthenticated(serverBacked: true, email: serverEmail);
            }
            final mustRotate = isAuth && data['mustChangePassword'] == true;
            _serverBacked = true;
            if (isAuth && !mustRotate) {
              await _syncServerWorkspaces();
              if (!mounted) return;
            }
            setState(() {
              _serverBacked = true;
              _serverUnreachable = false;
              _authenticated = isAuth;
              _setupRequired = data['setupRequired'] == true;
              _mustChangePassword = mustRotate;
              _checking = false;
              _error = null;
            });
            return;
          }
          // Static CDN (Vercel / Netlify / CF Pages) returns 404/405 for /api/*.
          if ((res.statusCode == 404 || res.statusCode == 405) &&
              !wasServerBacked) {
            confirmedStaticCdn = true;
            break;
          }
          lastServerErr = 'Server returned HTTP ${res.statusCode}';
        } catch (e) {
          lastServerErr = e.toString().replaceFirst('Exception: ', '');
        }
        if (attempt < 2) {
          await Future<void>.delayed(Duration(milliseconds: 600 * (attempt + 1)));
        }
      }

      // If this origin is a known ANTIC server (or returned 5xx/timeout instead
      // of a static-CDN 404), NEVER fall back to "Create Account".
      if (!confirmedStaticCdn && (wasServerBacked || _serverRoot.isNotEmpty)) {
        if (!mounted) return;
        setState(() {
          _serverBacked = true;
          _serverUnreachable = true;
          _checking = false;
          _error =
              'Could not reach ANTIC server (${lastServerErr ?? 'timeout'}). '
              'Ensure the Host server is running and click Retry.';
        });
        return;
      }
    }

    // 2. Local device (Windows/macOS/Linux/Android/iOS) or static CDN mode:
    //    check salted+hashed owner credentials in appPrefsStoreProvider
    final raw = await store.read(_localAuthKey);
    Map<String, dynamic>? saved;
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic> &&
            (decoded['email']?.toString() ?? '').isNotEmpty &&
            (decoded['passwordHash']?.toString() ?? '').isNotEmpty) {
          saved = decoded;
        }
      } catch (_) {}
    }

    // If no account exists in DB yet, check if `.env` defines bootstrap
    // credentials (`ANTIC_ADMIN_EMAIL` + `ANTIC_ADMIN_PASSWORD`). When present,
    // require matching `.env` login FIRST, then transition to Create Account.
    ({String email, String password})? envCreds;
    if (saved == null) {
      envCreds = await loadLocalEnvAdminCredentials();
    }

    // Check persisted 7-day local session so page refresh / relaunch stays signed in
    var restoredAuth = false;
    if (saved != null) {
      final sessRaw = await store.read(_localSessionKey);
      if (sessRaw != null && sessRaw.trim().isNotEmpty) {
        try {
          final sess = jsonDecode(sessRaw);
          if (sess is Map<String, dynamic>) {
            final sessEmail = sess['email']?.toString() ?? '';
            final exp = DateTime.tryParse(sess['expiresAt']?.toString() ?? '');
            if (sessEmail == saved['email']?.toString() &&
                exp != null &&
                exp.isAfter(DateTime.now().toUtc())) {
              restoredAuth = true;
            }
          }
        } catch (_) {}
      }
    }

    if (restoredAuth) {
      ref.read(webAuthSessionProvider.notifier).setAuthenticated(
        serverBacked: false,
        email: saved?['email']?.toString() ?? '',
      );
    }

    if (!mounted) return;
    setState(() {
      _serverBacked = false;
      _authenticated = restoredAuth;
      _envBootstrapCreds = envCreds;
      _envVerifyRequired = saved == null && envCreds != null;
      _setupRequired = saved == null && envCreds == null;
      _checking = false;
    });
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _pwCtrl.text;

    if (_envVerifyRequired) {
      if (!email.contains('@') || password.isEmpty) {
        setState(() => _error = 'Enter the initial email and password from .env.');
        return;
      }
      final expected = _envBootstrapCreds;
      if (expected == null ||
          email != expected.email ||
          password != expected.password) {
        setState(() => _error = 'Invalid initial (.env) credentials.');
        return;
      }
      _nameCtrl.clear();
      _emailCtrl.clear();
      _pwCtrl.clear();
      _confirmPwCtrl.clear();
      setState(() {
        _envVerifyRequired = false;
        _setupRequired = true;
        _error = null;
      });
      return;
    }

    if (_setupRequired && name.isEmpty) {
      setState(() => _error = 'Please enter your name.');
      return;
    }
    if (!email.contains('@')) {
      setState(() => _error = 'Please enter a valid email address.');
      return;
    }
    if (password.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters.');
      return;
    }
    if ((_setupRequired || _mustChangePassword) &&
        password != _confirmPwCtrl.text) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (_serverBacked && _mustChangePassword) {
        final effectiveCurrentPw = _initialLoginPassword.isNotEmpty
            ? _initialLoginPassword
            : _currentPwCtrl.text;
        final dio = Dio(
          BaseOptions(validateStatus: (s) => s != null && s < 600),
        );
        final res = await dio.post<dynamic>(
          '$_serverRoot/api/v1/auth/change-password',
          data: {
            'currentPassword': effectiveCurrentPw,
            if (name.isNotEmpty) 'newName': name,
            if (email.contains('@')) 'newEmail': email,
            'newPassword': password,
          },
        );
        if (res.statusCode == 200) {
          if (!mounted) return;
          if (name.isNotEmpty) {
            await ref.read(appPrefsProvider.notifier).setProfileName(name);
          }
          if (!mounted) return;
          ref
              .read(webAuthSessionProvider.notifier)
              .setAuthenticated(serverBacked: true, email: email);
          setState(() {
            _authenticated = true;
            _mustChangePassword = false;
            _initialLoginPassword = '';
            _currentPwCtrl.clear();
            _pwCtrl.clear();
            _confirmPwCtrl.clear();
            _busy = false;
          });
          unawaited(_syncServerWorkspaces());
        } else {
          final msg = res.data is Map
              ? (res.data['error']?.toString() ?? 'Could not update credentials.')
              : 'Could not update credentials (${res.statusCode}).';
          if (!mounted) return;
          setState(() {
            _error = msg;
            _busy = false;
          });
        }
        return;
      }

      if (_serverBacked) {
        final dio = Dio(
          BaseOptions(validateStatus: (s) => s != null && s < 600),
        );
        final endpoint = _setupRequired
            ? '$_serverRoot/api/v1/auth/setup'
            : '$_serverRoot/api/v1/auth/login';
        final res = await dio.post<dynamic>(
          endpoint,
          data: {
            if (_setupRequired) 'name': name,
            'email': email,
            'password': password,
          },
        );
        if (res.statusCode == 200 || res.statusCode == 201) {
          final mustRotate =
              res.data is Map && res.data['mustChangePassword'] == true;
          final returnedName = (res.data is Map && res.data['user'] is Map)
              ? (res.data['user']['name']?.toString() ?? '').trim()
              : '';
          final profileName = name.isNotEmpty ? name : returnedName;
          if (profileName.isNotEmpty) {
            await ref.read(appPrefsProvider.notifier).setProfileName(profileName);
          }
          ref
              .read(webAuthSessionProvider.notifier)
              .setAuthenticated(serverBacked: true, email: email);
          if (!mounted) return;
          if (mustRotate) {
            _initialLoginPassword = password;
            _pwCtrl.clear();
            _confirmPwCtrl.clear();
          }
          setState(() {
            _authenticated = true;
            _mustChangePassword = mustRotate;
            _busy = false;
          });
          if (!mustRotate) {
            unawaited(_syncServerWorkspaces());
          }
        } else {
          final msg = res.data is Map
              ? (res.data['error']?.toString() ?? 'Authentication failed.')
              : 'Authentication failed (${res.statusCode}).';
          if (!mounted) return;
          setState(() {
            _error = msg;
            _busy = false;
          });
        }
        return;
      }

      // Static web hosting (Vercel/Netlify/Cloudflare) owner account flow
      final store = ref.read(appPrefsStoreProvider);
      if (_setupRequired) {
        final salt = _randomSalt();
        final hash = await _hashPassword(password, salt);
        await store.write(
          _localAuthKey,
          jsonEncode({
            'name': name,
            'email': email,
            'salt': salt,
            'passwordHash': hash,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          }),
        );
        await store.write(
          _localSessionKey,
          jsonEncode({
            'email': email,
            'expiresAt': DateTime.now()
                .toUtc()
                .add(const Duration(days: 7))
                .toIso8601String(),
          }),
        );
        await ref.read(appPrefsProvider.notifier).setProfileName(name);
        ref
            .read(webAuthSessionProvider.notifier)
            .setAuthenticated(serverBacked: false, email: email);
        if (!mounted) return;
        setState(() {
          _authenticated = true;
          _setupRequired = false;
          _busy = false;
        });
      } else {
        final raw = await store.read(_localAuthKey);
        final saved = raw == null
            ? null
            : jsonDecode(raw) as Map<String, dynamic>;
        final expectedEmail = saved?['email']?.toString() ?? '';
        final salt = saved?['salt']?.toString() ?? '';
        final expectedHash = saved?['passwordHash']?.toString() ?? '';
        final candidateHash = await _hashPassword(password, salt);
        if (email != expectedEmail || candidateHash != expectedHash) {
          if (!mounted) return;
          setState(() {
            _error = 'Invalid email or password.';
            _busy = false;
          });
          return;
        }
        await store.write(
          _localSessionKey,
          jsonEncode({
            'email': email,
            'expiresAt': DateTime.now()
                .toUtc()
                .add(const Duration(days: 7))
                .toIso8601String(),
          }),
        );
        final savedName = saved?['name']?.toString() ?? '';
        if (savedName.isNotEmpty) {
          await ref.read(appPrefsProvider.notifier).setProfileName(savedName);
        }
        ref
            .read(webAuthSessionProvider.notifier)
            .setAuthenticated(serverBacked: false, email: email);
        if (!mounted) return;
        setState(() {
          _authenticated = true;
          _busy = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<WebAuthSessionState>(webAuthSessionProvider, (prev, next) {
      if (prev != null && next.logoutVersion != prev.logoutVersion) {
        _pwCtrl.clear();
        _confirmPwCtrl.clear();
        setState(() {
          _authenticated = false;
          _error = null;
        });
      }
    });

    if (_bypassAuth || (_authenticated && !_mustChangePassword)) {
      return widget.child;
    }

    AnticColors.of(context);
    if (_checking) {
      return Scaffold(
        backgroundColor: AnticColors.obsidian,
        body: Center(
          child: CircularProgressIndicator(color: AnticColors.emerald),
        ),
      );
    }

    if (_serverUnreachable) {
      return Scaffold(
        backgroundColor: AnticColors.obsidian,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: AnticColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AnticColors.emeraldLine),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Image.asset(
                      'assets/brand/antic_logo.png',
                      width: 60,
                      height: 60,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'ANTIC Server Unreachable',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _error ??
                        'Waiting for your ANTIC Host server to come online.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  AnticButton(
                    label: 'Retry Connection',
                    icon: Icons.refresh_rounded,
                    onPressed: () {
                      setState(() {
                        _checking = true;
                        _serverUnreachable = false;
                        _error = null;
                      });
                      unawaited(_checkAuthStatus());
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Navigator(
      onDidRemovePage: (_) {},
      pages: [
        MaterialPage<void>(
          child: Scaffold(
            backgroundColor: AnticColors.obsidian,
            body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.2,
            colors: [
              AnticColors.emerald.withValues(alpha: 0.16),
              AnticColors.obsidian,
            ],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: AnticColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AnticColors.emeraldLine),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Image.asset(
                        'assets/brand/antic_logo.png',
                        width: 68,
                        height: 68,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _envVerifyRequired
                          ? 'Verify Initial (.env) Credentials'
                          : (_mustChangePassword
                                ? 'Create Your Account'
                                : (_setupRequired
                                      ? 'Create ANTIC Owner Account'
                                      : 'Sign in to ANTIC')),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _envVerifyRequired
                          ? 'Enter the bootstrap credentials configured in .env first. Once verified, you will create your permanent account.'
                          : (_mustChangePassword
                                ? 'Initial .env credentials verified. Now create your permanent name, email, and password to save in the database.'
                                : (_setupRequired
                                      ? 'First-time setup: create your credentials to protect access to this ANTIC workspace.'
                                      : 'Enter your email and password to unlock ANTIC.')),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AnticColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (!_envVerifyRequired &&
                        (_setupRequired || _mustChangePassword)) ...[
                      TextField(
                        controller: _nameCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Full Name',
                          hintText: 'Adam',
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: _envVerifyRequired
                            ? 'Initial Email (.env)'
                            : (_mustChangePassword ? 'New Email' : 'Email'),
                        hintText: 'you@domain.com',
                      ),
                    ),
                    if (_mustChangePassword &&
                        _initialLoginPassword.isEmpty) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _currentPwCtrl,
                        obscureText: true,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Current Password',
                          hintText: 'Enter your current password',
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pwCtrl,
                      obscureText: _obscurePw,
                      textInputAction: (!_envVerifyRequired &&
                              (_setupRequired || _mustChangePassword))
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onSubmitted: (!_envVerifyRequired &&
                              (_setupRequired || _mustChangePassword))
                          ? null
                          : (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: _envVerifyRequired
                            ? 'Initial Password (.env)'
                            : (_mustChangePassword
                                  ? 'New Password'
                                  : 'Password'),
                        hintText: 'Minimum 8 characters',
                        suffixIcon: IconButton(
                          tooltip: _obscurePw ? 'Show password' : 'Hide password',
                          icon: Icon(
                            _obscurePw
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 18,
                          ),
                          onPressed: () =>
                              setState(() => _obscurePw = !_obscurePw),
                        ),
                      ),
                    ),
                    if (!_envVerifyRequired &&
                        (_setupRequired || _mustChangePassword)) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _confirmPwCtrl,
                        obscureText: _obscureConfirmPw,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Confirm Password',
                          suffixIcon: IconButton(
                            tooltip: _obscureConfirmPw
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              _obscureConfirmPw
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 18,
                            ),
                            onPressed: () => setState(
                              () => _obscureConfirmPw = !_obscureConfirmPw,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(
                          fontSize: 12,
                          color: AnticColors.danger,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    AnticButton(
                      label: _envVerifyRequired
                          ? 'Verify & Continue'
                          : (_mustChangePassword
                                ? 'Create Account & Save'
                                : (_setupRequired
                                      ? 'Create Account & Launch'
                                      : 'Sign In')),
                      busy: _busy,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
          ),
        ),
      ],
    );
  }
}
