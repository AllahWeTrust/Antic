import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../server/antic_http_server.dart';

Future<({String email, String password})?>
    loadPlatformEnvAdminCredentials() async {
  try {
    final paths = <String>[];
    try {
      final docs = await getApplicationDocumentsDirectory();
      paths.add(p.join(docs.path, 'ANTIC', '.env'));
    } catch (_) {}

    // Walk up from the executable dir (handles build/windows/x64/runner/Debug/)
    var dir = File(Platform.resolvedExecutable).parent;
    for (var i = 0; i < 6; i++) {
      final candidate = p.join(dir.path, '.env');
      if (!paths.contains(candidate)) paths.add(candidate);
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }

    final cwdEnv = p.join(Directory.current.path, '.env');
    if (!paths.contains(cwdEnv)) paths.add(cwdEnv);

    final env = AnticServer.loadEnv(paths);
    final email = (env['ANTIC_ADMIN_EMAIL'] ?? '').trim().toLowerCase();
    final password = (env['ANTIC_ADMIN_PASSWORD'] ?? '').trim();
    if (email.isNotEmpty && password.isNotEmpty) {
      return (email: email, password: password);
    }
  } catch (_) {}
  return null;
}
