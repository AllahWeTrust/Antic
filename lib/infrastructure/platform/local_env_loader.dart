import 'local_env_loader_stub.dart'
    if (dart.library.io) 'local_env_loader_io.dart';

/// Reads initial bootstrap admin credentials (`ANTIC_ADMIN_EMAIL` and
/// `ANTIC_ADMIN_PASSWORD`) from local `.env` / process environment on native
/// platforms. Returns `null` on Web or when not configured.
Future<({String email, String password})?> loadLocalEnvAdminCredentials() =>
    loadPlatformEnvAdminCredentials();
