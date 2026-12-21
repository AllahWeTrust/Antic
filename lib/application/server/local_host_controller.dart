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
  final String? lastError;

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
    lastError: lastError != null ? lastError() : this.lastError,
  );
}

abstract class LocalHostControllerBase extends Notifier<LocalHostState> {
  Future<void> startLocalServer({int? port});
  Future<void> stopLocalServer();
  Future<void> startCloudflareTunnel();
  Future<void> stopCloudflareTunnel();
  Future<void> rotateAccessToken();
  Future<void> setMinimizeToTray(bool enabled);
  void notifyWorkspaceChanged(String workspaceId);
  Future<void> shutdownAll();
}

final localHostControllerProvider =
    NotifierProvider<LocalHostControllerBase, LocalHostState>(
      createLocalHostController,
    );
