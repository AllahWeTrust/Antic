import 'dart:io';

import 'package:antic/server/antic_http_server.dart';

Future<void> main(List<String> args) async {
  final env = AnticServer.loadEnv([
    '${Directory.current.path}${Platform.pathSeparator}.env',
  ]);
  final host = env['ANTIC_HOST']?.trim().isNotEmpty == true
      ? env['ANTIC_HOST']!.trim()
      : '0.0.0.0';
  final port = int.tryParse(env['ANTIC_PORT'] ?? '') ?? 8420;
  final dataDirPath = env['ANTIC_DATA_DIR']?.trim().isNotEmpty == true
      ? env['ANTIC_DATA_DIR']!.trim()
      : '${Directory.current.path}${Platform.pathSeparator}antic-data';
  final databaseUrl = (env['DATABASE_URL'] ?? '').trim();

  // CLI recovery: `antic-server --reset-password <new-password>`
  final resetIdx = args.indexOf('--reset-password');
  if (resetIdx >= 0) {
    if (resetIdx + 1 >= args.length || args[resetIdx + 1].length < 8) {
      stderr.writeln(
        'Usage: antic-server --reset-password <new-password-min-8-chars>',
      );
      exit(2);
    }
    final ok = await AnticServer.resetPasswordInDatabase(
      dataDir: Directory(dataDirPath),
      newPassword: args[resetIdx + 1],
      databaseUrl: databaseUrl,
    );
    if (!ok) {
      stderr.writeln('No admin account found in database.');
      exit(1);
    }
    stdout.writeln(
      'Admin password updated and all active sessions revoked.',
    );
    exit(0);
  }
  final webDirPath = env['ANTIC_WEB_DIR']?.trim().isNotEmpty == true
      ? env['ANTIC_WEB_DIR']!.trim()
      : '${Directory.current.path}${Platform.pathSeparator}build${Platform.pathSeparator}web';
  final allowUnauth =
      (env['ANTIC_ALLOW_UNAUTHENTICATED'] ?? '').toLowerCase() == 'true';

  final token = (env['ANTIC_ACCESS_TOKEN'] ?? '').trim();
  final seedName = (env['ANTIC_ADMIN_NAME'] ?? '').trim();
  final seedEmail = (env['ANTIC_ADMIN_EMAIL'] ?? '').trim();
  final seedPassword = (env['ANTIC_ADMIN_PASSWORD'] ?? '').trim();
  final ollamaHost = (env['OLLAMA_HOST'] ?? '').trim();
  final comfyUiHost = (env['COMFYUI_HOST'] ?? '').trim();
  final diffusersHost = (env['ANTIC_DIFFUSERS_HOST'] ?? '').trim();
  final corsOrigins = (env['ANTIC_CORS_ORIGINS'] ?? '')
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);
  final publicUrl = (env['ANTIC_PUBLIC_URL'] ?? '').trim();
  final googleClientId = (env['ANTIC_OAUTH_GOOGLE_CLIENT_ID'] ?? '').trim();
  final googleClientSecret =
      (env['ANTIC_OAUTH_GOOGLE_CLIENT_SECRET'] ?? '').trim();
  final githubClientId = (env['ANTIC_OAUTH_GITHUB_CLIENT_ID'] ?? '').trim();
  final githubClientSecret =
      (env['ANTIC_OAUTH_GITHUB_CLIENT_SECRET'] ?? '').trim();
  final oauthAllowedEmails = (env['ANTIC_OAUTH_ALLOWED_EMAILS'] ?? '')
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);

  final server = AnticServer(
    host: host,
    port: port,
    dataDir: Directory(dataDirPath),
    webDir: Directory(webDirPath),
    databaseUrl: databaseUrl,
    accessToken: token,
    allowUnauthenticated: allowUnauth,
    seedAdminName: seedName,
    seedAdminEmail: seedEmail,
    seedAdminPassword: seedPassword,
    ollamaHost: ollamaHost,
    comfyUiHost: comfyUiHost,
    diffusersHost: diffusersHost,
    corsOrigins: corsOrigins,
    publicUrl: publicUrl,
    googleClientId: googleClientId,
    googleClientSecret: googleClientSecret,
    githubClientId: githubClientId,
    githubClientSecret: githubClientSecret,
    oauthAllowedEmails: oauthAllowedEmails,
    requireEnvAdminOnFirstBoot: true,
  );

  try {
    await server.start();
  } on StateError catch (e) {
    stderr.writeln('');
    stderr.writeln('==============================================================');
    stderr.writeln('  ANTIC SERVER STARTUP BLOCKED (SECURITY)');
    stderr.writeln('  ${e.message}');
    stderr.writeln('==============================================================');
    stderr.writeln('');
    exit(2);
  }
  final setupNeeded = await server.isSetupRequired;

  stdout.writeln('');
  stdout.writeln('==============================================================');
  stdout.writeln('  ANTIC Server listening on http://$host:${server.boundPort}');
  stdout.writeln('  Web Panel : http://$host:${server.boundPort}/');
  stdout.writeln('  Health    : http://$host:${server.boundPort}/api/v1/health');
  stdout.writeln('  Data Dir  : $dataDirPath');
  stdout.writeln('  Database  : ${server.databaseEngine}');
  stdout.writeln('  Web Dir   : $webDirPath');
  if (ollamaHost.isNotEmpty) {
    stdout.writeln('  Ollama    : $ollamaHost  ->  /api/v1/proxy/ollama');
  }
  if (comfyUiHost.isNotEmpty) {
    stdout.writeln('  ComfyUI   : $comfyUiHost ->  /api/v1/proxy/comfyui');
  }
  if (allowUnauth) {
    stdout.writeln('  Auth      : DISABLED (ANTIC_ALLOW_UNAUTHENTICATED=true)');
  } else if (setupNeeded) {
    stdout.writeln(
      '  Auth      : FIRST-RUN SETUP REQUIRED — open Web Panel to create admin account',
    );
  } else {
    stdout.writeln('  Auth      : Admin login enabled (email + password)');
  }
  if (token.isNotEmpty) {
    stdout.writeln('  API Token : Bearer token enabled (ANTIC_ACCESS_TOKEN)');
  }
  stdout.writeln('==============================================================');
  stdout.writeln('');

  Future<void> shutdown(ProcessSignal signal) async {
    stdout.writeln('Received $signal — shutting down ANTIC Server...');
    await server.stop();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
