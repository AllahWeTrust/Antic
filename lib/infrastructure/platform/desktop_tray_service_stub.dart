import 'desktop_tray_service.dart';

class _StubDesktopTrayService implements DesktopTrayService {
  @override
  Future<void> init({
    required bool Function() shouldMinimizeToTrayOnClose,
    required Future<void> Function() onQuitRequested,
  }) async {}

  @override
  Future<void> updateStatus({
    required bool serverRunning,
    required int port,
    String publicUrl = '',
  }) async {}
}

DesktopTrayService createPlatformTrayService() => _StubDesktopTrayService();
