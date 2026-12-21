// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart';

import 'desktop_tray_service.dart';

class _IoDesktopTrayService
    with TrayListener, WindowListener
    implements DesktopTrayService {
  bool _initialized = false;
  bool Function() _shouldMinimize = () => true;
  Future<void> Function() _onQuit = () async {};
  String _publicUrl = '';

  @override
  Future<void> init({
    required bool Function() shouldMinimizeToTrayOnClose,
    required Future<void> Function() onQuitRequested,
  }) async {
    if (_initialized) return;
    if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) return;
    _shouldMinimize = shouldMinimizeToTrayOnClose;
    _onQuit = onQuitRequested;

    try {
      await windowManager.ensureInitialized();
      await windowManager.setPreventClose(true);
      windowManager.addListener(this);

      final iconPath = _resolveTrayIconPath();
      if (iconPath.isNotEmpty) {
        await trayManager.setIcon(iconPath);
      }
      if (!Platform.isLinux) {
        await trayManager.setToolTip('ANTIC — AI Workspace');
      }
      trayManager.addListener(this);
      await _rebuildMenu(serverRunning: false, port: 8420, publicUrl: '');
      _initialized = true;
    } catch (_) {
      // Never block app startup if a headless CI/test host has no desktop tray.
    }
  }

  String _resolveTrayIconPath() {
    if (Platform.isWindows) {
      final devIco = p.join(
        Directory.current.path,
        'windows',
        'runner',
        'resources',
        'app_icon.ico',
      );
      if (File(devIco).existsSync()) return devIco;
      return 'assets/brand/antic_logo.png';
    }
    return 'assets/brand/antic_logo.png';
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
    if (!_initialized) return;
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
    if (_shouldMinimize()) {
      await windowManager.hide();
    } else {
      await _quitNow();
    }
  }

  @override
  void onTrayIconMouseDown() {
    windowManager.show();
    windowManager.focus();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'open_antic':
        windowManager.show();
        windowManager.focus();
      case 'copy_tunnel':
        if (_publicUrl.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: _publicUrl));
        }
      case 'quit_antic':
        _quitNow();
    }
  }

  Future<void> _quitNow() async {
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
