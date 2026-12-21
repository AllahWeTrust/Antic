// ignore_for_file: deprecated_member_use

import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart';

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
  AppLifecycleListener? _lifecycleListener;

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

    // 1. Cross-platform Flutter exit interception (Windows / macOS / Linux).
    _lifecycleListener = AppLifecycleListener(
      onExitRequested: () async {
        if (_quitting) return AppExitResponse.exit;
        if (_shouldMinimize()) {
          await _hideToTray();
          return AppExitResponse.cancel;
        }
        await _onQuit();
        return AppExitResponse.exit;
      },
    );

    // 2. Defer native window/tray binding until after the first frame so the
    //    platform HWND / NSWindow / GtkWindow is guaranteed to exist.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initNativeWindowAndTray();
    });
  }

  Future<void> _initNativeWindowAndTray() async {
    // 2a. Native window close interception (WM_CLOSE / NSWindow / GtkWindow).
    try {
      await windowManager.ensureInitialized();
      windowManager.addListener(this);
      await windowManager.setPreventClose(true);
    } catch (e) {
      debugPrint('[DesktopTray] windowManager init warning: $e');
    }

    // 2b. System tray icon & context menu (independent of windowManager).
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
        // Skip filesystem paths that don't exist, but always allow asset keys.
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
  Future<void> onWindowClose() async {
    if (_quitting) return;
    if (_shouldMinimize()) {
      await _hideToTray();
    } else {
      await _quitNow();
    }
  }

  @override
  void onTrayIconMouseDown() {
    _showFromTray();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'open_antic':
        _showFromTray();
      case 'copy_tunnel':
        if (_publicUrl.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: _publicUrl));
        }
      case 'quit_antic':
        _quitNow();
    }
  }

  Future<void> _quitNow() async {
    if (_quitting) return;
    _quitting = true;
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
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
