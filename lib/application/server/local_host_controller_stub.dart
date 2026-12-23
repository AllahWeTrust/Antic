import 'local_host_controller.dart';

class _StubLocalHostController extends LocalHostControllerBase {
  @override
  LocalHostState build() => const LocalHostState(isSupported: false);

  @override
  Future<void> startLocalServer({int? port}) async {}

  @override
  Future<void> stopLocalServer() async {}

  @override
  Future<void> startCloudflareTunnel() async {}

  @override
  Future<void> stopCloudflareTunnel() async {}

  @override
  Future<void> rotateAccessToken() async {}

  @override
  Future<void> setMinimizeToTray(bool enabled) async {}

  @override
  Future<void> savePermanentTunnelConfig({
    required String tunnelToken,
    required String publicUrl,
  }) async {}

  @override
  Future<void> clearPermanentTunnelConfig() async {}

  @override
  Future<void> loginCloudflareAccount() async {}

  @override
  Future<void> setupNamedTunnelForHostname(String hostname) async {}

  @override
  void notifyWorkspaceChanged(String workspaceId) {}

  @override
  void broadcastStreamDelta(String workspaceId, Map<String, dynamic> payload) {}

  @override
  Future<void> shutdownAll() async {}
}

LocalHostControllerBase createLocalHostController() =>
    _StubLocalHostController();
