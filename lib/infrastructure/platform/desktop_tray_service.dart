import 'desktop_tray_service_stub.dart'
    if (dart.library.io) 'desktop_tray_service_io.dart';

/// Cross-platform desktop system tray controller (Windows / macOS / Linux).
/// Keeps ANTIC running in the system tray when the window is closed until the
/// user explicitly clicks **Quit ANTIC** from the tray menu.
abstract interface class DesktopTrayService {
  Future<void> init({
    required bool Function() shouldMinimizeToTrayOnClose,
    required Future<void> Function() onQuitRequested,
  });

  Future<void> updateStatus({
    required bool serverRunning,
    required int port,
    String publicUrl = '',
  });
}

DesktopTrayService createDesktopTrayService() => createPlatformTrayService();
