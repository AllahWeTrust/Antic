import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'desktop_tray_service.dart';

class _IoDesktopTrayService
    with TrayListener, WindowListener
    implements DesktopTrayService {
  bool _initialized = false;
  bool _trayReady = false;
  bool _quitting = false;
  bool Function() _shouldMinimize = () => true;
  Future<void> Function() _onQuit = () async {};
  String _publicUrl = '';
  bool? _lastServerRunning;
  int? _lastPort;
  String? _lastPublicUrl;

  @override
  Future<void> init({
    required bool Function() shouldMinimizeToTrayOnClose,
    required Future<void> Function() onQuitRequested,
  }) async {
    if (_initialized) return;
    if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) return;
    _initialized = true;
    _shouldMinimize = shouldMinimizeToTrayOnClose;
    _onQuit = onQuitRequested;

    // Defer native window/tray binding until after the first frame so the
    // platform HWND / NSWindow / GtkWindow is guaranteed to exist.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initNativeWindowAndTray());
    });
  }

  Future<void> _initNativeWindowAndTray() async {
    // 1. Native window close interception (single hook — avoids Win32 WndProc deadlock).
    try {
      await windowManager.ensureInitialized();
      windowManager.addListener(this);
      await windowManager.setPreventClose(true);
    } catch (e) {
      debugPrint('[DesktopTray] windowManager init warning: $e');
    }

    // 2. System tray icon & context menu (independent of windowManager).
    try {
      trayManager.addListener(this);
      await _setTrayIconWithFallback();
      if (!Platform.isLinux) {
        await trayManager.setToolTip('ANTIC — AI Workspace');
      }
      await _rebuildMenu(serverRunning: false, port: 8420, publicUrl: '');
      _trayReady = true;
    } catch (e) {
      debugPrint('[DesktopTray] trayManager init warning: $e');
    }
  }

  Future<void> _setTrayIconWithFallback() async {
    final candidates = <String>[
      if (Platform.isWindows) ...[
        p.join(
          Directory.current.path,
          'windows',
          'runner',
          'resources',
          'app_icon.ico',
        ),
        p.join(
          File(Platform.resolvedExecutable).parent.path,
          'data',
          'flutter_assets',
          'assets',
          'brand',
          'antic_logo.png',
        ),
      ],
      'assets/brand/antic_logo.png',
    ];

    Object? lastError;
    for (final candidate in candidates) {
      try {
        final isAssetKey = candidate.startsWith('assets/');
        if (!isAssetKey && !File(candidate).existsSync()) continue;
        await trayManager.setIcon(candidate);
        return;
      } catch (e) {
        lastError = e;
      }
    }
    if (lastError != null) {
      debugPrint('[DesktopTray] Failed to load tray icon: $lastError');
    }
  }

  Future<void> _hideToTray() async {
    try {
      await windowManager.hide();
    } catch (e) {
      debugPrint('[DesktopTray] hide() failed: $e');
    }
  }

  Future<void> _showFromTray() async {
    try {
      await windowManager.show();
      await windowManager.focus();
    } catch (e) {
      debugPrint('[DesktopTray] show() failed: $e');
    }
  }

  Future<void> _rebuildMenu({
    required bool serverRunning,
    required int port,
    required String publicUrl,
  }) async {
    _publicUrl = publicUrl;
    final items = <MenuItem>[
      MenuItem(key: 'open_antic', label: 'Open ANTIC'),
      MenuItem.separator(),
      MenuItem(
        key: 'server_status',
        label: serverRunning
            ? 'Local Server: Running (:$port)'
            : 'Local Server: Stopped',
        disabled: true,
      ),
      if (publicUrl.isNotEmpty)
        MenuItem(key: 'copy_tunnel', label: 'Copy Public Tunnel URL'),
      MenuItem.separator(),
      MenuItem(key: 'quit_antic', label: 'Quit ANTIC'),
    ];
    await trayManager.setContextMenu(Menu(items: items));
  }

  @override
  Future<void> updateStatus({
    required bool serverRunning,
    required int port,
    String publicUrl = '',
  }) async {
    if (!_trayReady) return;
    if (_lastServerRunning == serverRunning &&
        _lastPort == port &&
        _lastPublicUrl == publicUrl) {
      return;
    }
    _lastServerRunning = serverRunning;
    _lastPort = port;
    _lastPublicUrl = publicUrl;
    try {
      await _rebuildMenu(
        serverRunning: serverRunning,
        port: port,
        publicUrl: publicUrl,
      );
      if (!Platform.isLinux) {
        await trayManager.setToolTip(
          serverRunning
              ? 'ANTIC — Server running on :$port${publicUrl.isNotEmpty ? ' (Exposed)' : ''}'
              : 'ANTIC — AI Workspace',
        );
      }
    } catch (_) {}
  }

  @override
  void onWindowClose() {
    if (_quitting) return;
    // Schedule off the synchronous native WM_CLOSE callback to prevent Win32
    // WndProc re-entrancy deadlocks.
    Timer.run(() {
      if (_quitting) return;
      if (_shouldMinimize()) {
        unawaited(_hideToTray());
      } else {
        unawaited(_quitNow());
      }
    });
  }

  @override
  void onTrayIconMouseDown() {
    Timer.run(() => unawaited(_showFromTray()));
  }

  @override
  void onTrayIconRightMouseDown() {
    Timer.run(() => unawaited(trayManager.popUpContextMenu()));
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    Timer.run(() {
      switch (menuItem.key) {
        case 'open_antic':
          unawaited(_showFromTray());
        case 'copy_tunnel':
          if (_publicUrl.isNotEmpty) {
            unawaited(Clipboard.setData(ClipboardData(text: _publicUrl)));
          }
        case 'quit_antic':
          unawaited(_quitNow());
      }
    });
  }

  Future<void> _quitNow() async {
    if (_quitting) return;
    _quitting = true;
    try {
      await _onQuit();
    } catch (_) {}
    try {
      await trayManager.destroy();
    } catch (_) {}
    try {
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    } catch (_) {
      exit(0);
    }
  }
}

DesktopTrayService createPlatformTrayService() => _IoDesktopTrayService();
