import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_host_controller_stub.dart'
    if (dart.library.io) 'local_host_controller_io.dart';

class LocalHostState {
  const LocalHostState({
    this.isSupported = false,
    this.serverRunning = false,
    this.serverStarting = false,
    this.port = 8420,
    this.localUrl = '',
    this.accessToken = '',
    this.tunnelRunning = false,
    this.tunnelStarting = false,
    this.publicUrl = '',
    this.tunnelStatus = '',
    this.minimizeToTrayOnClose = true,
    this.customTunnelToken = '',
    this.customPublicUrl = '',
    this.customHostname = '',
    this.cloudflareLoggedIn = false,
    this.cloudflareSetupBusy = false,
    this.lastError,
  });

  final bool isSupported;
  final bool serverRunning;
  final bool serverStarting;
  final int port;
  final String localUrl;
  final String accessToken;
  final bool tunnelRunning;
  final bool tunnelStarting;
  final String publicUrl;
  final String tunnelStatus;
  final bool minimizeToTrayOnClose;
  final String customTunnelToken;
  final String customPublicUrl;
  final String customHostname;
  final bool cloudflareLoggedIn;
  final bool cloudflareSetupBusy;
  final String? lastError;

  bool get hasPermanentTunnelConfigured =>
      customTunnelToken.trim().isNotEmpty || customHostname.trim().isNotEmpty;

  LocalHostState copyWith({
    bool? isSupported,
    bool? serverRunning,
    bool? serverStarting,
    int? port,
    String? localUrl,
    String? accessToken,
    bool? tunnelRunning,
    bool? tunnelStarting,
    String? publicUrl,
    String? tunnelStatus,
    bool? minimizeToTrayOnClose,
    String? customTunnelToken,
    String? customPublicUrl,
    String? customHostname,
    bool? cloudflareLoggedIn,
    bool? cloudflareSetupBusy,
    String? Function()? lastError,
  }) => LocalHostState(
    isSupported: isSupported ?? this.isSupported,
    serverRunning: serverRunning ?? this.serverRunning,
    serverStarting: serverStarting ?? this.serverStarting,
    port: port ?? this.port,
    localUrl: localUrl ?? this.localUrl,
    accessToken: accessToken ?? this.accessToken,
    tunnelRunning: tunnelRunning ?? this.tunnelRunning,
    tunnelStarting: tunnelStarting ?? this.tunnelStarting,
    publicUrl: publicUrl ?? this.publicUrl,
    tunnelStatus: tunnelStatus ?? this.tunnelStatus,
    minimizeToTrayOnClose: minimizeToTrayOnClose ?? this.minimizeToTrayOnClose,
    customTunnelToken: customTunnelToken ?? this.customTunnelToken,
    customPublicUrl: customPublicUrl ?? this.customPublicUrl,
    customHostname: customHostname ?? this.customHostname,
    cloudflareLoggedIn: cloudflareLoggedIn ?? this.cloudflareLoggedIn,
    cloudflareSetupBusy: cloudflareSetupBusy ?? this.cloudflareSetupBusy,
    lastError: lastError != null ? lastError() : this.lastError,
  );
}

abstract class LocalHostControllerBase extends Notifier<LocalHostState> {
  LocalHostState get currentState => state;
  Future<void> startLocalServer({int? port});
  Future<void> stopLocalServer();
  Future<void> startCloudflareTunnel();
  Future<void> stopCloudflareTunnel();
  Future<void> rotateAccessToken();
  Future<void> setMinimizeToTray(bool enabled);
  Future<void> savePermanentTunnelConfig({
    required String tunnelToken,
    required String publicUrl,
  });
  Future<void> clearPermanentTunnelConfig();
  Future<void> loginCloudflareAccount();
  Future<void> setupNamedTunnelForHostname(String hostname);
  void notifyWorkspaceChanged(String workspaceId);
  void broadcastStreamDelta(String workspaceId, Map<String, dynamic> payload);
  Future<void> shutdownAll();
}

final localHostControllerProvider =
    NotifierProvider<LocalHostControllerBase, LocalHostState>(
      createLocalHostController,
    );
