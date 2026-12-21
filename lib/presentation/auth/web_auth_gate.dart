import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/app_prefs_provider.dart';
import '../../core/theme/antic_colors.dart';
import '../../core/widgets/antic_button.dart';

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
  static const _webAuthDisabled = bool.fromEnvironment(
    'ANTIC_WEB_AUTH_DISABLED',
  );
  static const _localAuthKey = 'antic_web_owner_auth_v1';

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _confirmPwCtrl = TextEditingController();

  bool _checking = true;
  bool _authenticated = false;
  bool _setupRequired = false;
  bool _serverBacked = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb || _webAuthDisabled) {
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
    _confirmPwCtrl.dispose();
    super.dispose();
  }

  String _hashPassword(String password, String salt) {
    final key = utf8.encode(password);
    var digest = Hmac(sha256, key).convert(utf8.encode(salt)).bytes;
    for (var i = 0; i < 20000; i++) {
      digest = Hmac(sha256, key).convert(digest).bytes;
    }
    return base64UrlEncode(digest);
  }

  String _randomSalt() {
    final rng = Random.secure();
    return base64UrlEncode(List<int>.generate(16, (_) => rng.nextInt(256)))
        .replaceAll('=', '');
  }

  String get _serverRoot => _apiBase.trim().replaceAll(RegExp(r'/+$'), '');

  Future<void> _checkAuthStatus() async {
    // 1. Probe antic-server `/api/v1/auth/status` if available
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 3),
          receiveTimeout: const Duration(seconds: 3),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final res = await dio.get<dynamic>('$_serverRoot/api/v1/auth/status');
      if (res.statusCode == 200 && res.data is Map) {
        final data = res.data as Map;
        if (!mounted) return;
        final isAuth = data['authenticated'] == true;
        final serverEmail = (data['user'] is Map)
            ? (data['user']['email']?.toString() ?? '')
            : '';
        if (isAuth) {
          ref
              .read(webAuthSessionProvider.notifier)
              .setAuthenticated(serverBacked: true, email: serverEmail);
        }
        setState(() {
          _serverBacked = true;
          _authenticated = isAuth;
          _setupRequired = data['setupRequired'] == true;
          _checking = false;
        });
        return;
      }
    } catch (_) {
      // Static CDN hosting (Vercel/Netlify/Cloudflare/GitHub Pages) — fall back to local web auth
    }

    // 2. Static CDN mode: check local salted+hashed owner credentials in IndexedDB
    final store = ref.read(appPrefsStoreProvider);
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

    if (!mounted) return;
    setState(() {
      _serverBacked = false;
      _authenticated = false;
      _setupRequired = saved == null;
      _checking = false;
    });
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _pwCtrl.text;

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
    if (_setupRequired && password != _confirmPwCtrl.text) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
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
          if (_setupRequired && name.isNotEmpty) {
            await ref.read(appPrefsProvider.notifier).setProfileName(name);
          }
          ref
              .read(webAuthSessionProvider.notifier)
              .setAuthenticated(serverBacked: true, email: email);
          if (!mounted) return;
          setState(() {
            _authenticated = true;
            _busy = false;
          });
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
        final hash = _hashPassword(password, salt);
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
        if (email != expectedEmail ||
            _hashPassword(password, salt) != expectedHash) {
          if (!mounted) return;
          setState(() {
            _error = 'Invalid email or password.';
            _busy = false;
          });
          return;
        }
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

    if (!kIsWeb || _webAuthDisabled || _authenticated) {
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

    return Scaffold(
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
                      _setupRequired
                          ? 'Create ANTIC Owner Account'
                          : 'Sign in to ANTIC',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _setupRequired
                          ? 'First-time setup: create your credentials to protect access to this ANTIC workspace.'
                          : 'Enter your email and password to unlock ANTIC.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AnticColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (_setupRequired) ...[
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
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        hintText: 'you@domain.com',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pwCtrl,
                      obscureText: true,
                      textInputAction: _setupRequired
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onSubmitted: _setupRequired ? null : (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        hintText: 'Minimum 8 characters',
                      ),
                    ),
                    if (_setupRequired) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _confirmPwCtrl,
                        obscureText: true,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        decoration: const InputDecoration(
                          labelText: 'Confirm Password',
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
                      label: _setupRequired
                          ? 'Create Account & Launch'
                          : 'Sign In',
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
    );
  }
}
