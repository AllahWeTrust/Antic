import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;

import '../../domain/platform/native_file_picker.dart';

/// Native cross-platform file & folder picker adapter.
///
/// On Windows desktop, spawns an out-of-process STA PowerShell native
/// `OpenFileDialog` / `FolderBrowserDialog` so Win32 `IFileDialog::Show` never
/// stalls Flutter's main UI thread (`ANTIC (Ne répond pas)`).
/// On Web/macOS/Linux/mobile, uses Flutter's official `file_selector` plugin
/// with a re-entrancy mutex and 25 MB Web byte-read cap.
class FileSelectorAdapter implements NativeFilePicker {
  const FileSelectorAdapter();

  static const int _maxWebReadBytes = 25 * 1024 * 1024;
  static bool _inFlight = false;

  static String _encodePsUtf16Le(String script) {
    final units = script.codeUnits;
    final bytes = Uint8List(units.length * 2);
    for (var i = 0; i < units.length; i++) {
      bytes[i * 2] = units[i] & 0xFF;
      bytes[i * 2 + 1] = (units[i] >> 8) & 0xFF;
    }
    return base64Encode(bytes);
  }

  Future<List<PickedFileRef>> _pickFilesWindows({
    required bool allowMultiple,
    List<String>? allowedExtensions,
  }) async {
    final cleanExts = (allowedExtensions ?? const <String>[])
        .map((e) => e.replaceFirst(RegExp(r'^\.+'), '').trim())
        .where((e) => RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(e))
        .toList(growable: false);
    final filter = cleanExts.isEmpty
        ? 'All files (*.*)|*.*'
        : 'Supported files (${cleanExts.map((e) => '*.$e').join('; ')})|${cleanExts.map((e) => '*.$e').join(';')}|All files (*.*)|*.*';
    final safeFilter = filter.replaceAll("'", "''");
    final multiFlag = allowMultiple ? r'$true' : r'$false';
    final script = '''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.OpenFileDialog
\$dlg.AutoUpgradeEnabled = \$true
\$dlg.Multiselect = $multiFlag
\$dlg.Filter = '$safeFilter'
\$dlg.RestoreDirectory = \$true
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  @(\$dlg.FileNames) | ConvertTo-Json -Compress
}
''';
    final proc = await Process.start('powershell.exe', [
      '-STA',
      '-NoProfile',
      '-NonInteractive',
      '-WindowStyle',
      'Hidden',
      '-EncodedCommand',
      _encodePsUtf16Le(script),
    ]);
    unawaited(proc.stderr.drain<void>());
    final out = await utf8.decoder.bind(proc.stdout).join();
    await proc.exitCode;
    final trimmed = out.trim();
    if (trimmed.isEmpty) return const [];
    final decoded = jsonDecode(trimmed);
    final paths = decoded is List
        ? decoded.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : (decoded is String && decoded.isNotEmpty ? [decoded] : <String>[]);
    final results = <PickedFileRef>[];
    for (final filePath in paths) {
      int size = 0;
      try {
        size = await File(filePath).length();
      } catch (_) {}
      results.add(
        PickedFileRef(
          name: p.basename(filePath),
          path: filePath,
          sizeBytes: size,
        ),
      );
    }
    return results;
  }

  Future<String?> _pickDirectoryWindows({String? initialDirectory}) async {
    final safeInit = (initialDirectory ?? '').replaceAll("'", "''");
    final initLine = safeInit.isNotEmpty
        ? "\$dlg.SelectedPath = '$safeInit'"
        : '';
    final script = '''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.FolderBrowserDialog
\$dlg.ShowNewFolderButton = \$true
$initLine
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  Write-Output \$dlg.SelectedPath
}
''';
    final proc = await Process.start('powershell.exe', [
      '-STA',
      '-NoProfile',
      '-NonInteractive',
      '-WindowStyle',
      'Hidden',
      '-EncodedCommand',
      _encodePsUtf16Le(script),
    ]);
    unawaited(proc.stderr.drain<void>());
    final out = await utf8.decoder.bind(proc.stdout).join();
    await proc.exitCode;
    final trimmed = out.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<List<PickedFileRef>> pickFiles({
    bool allowMultiple = true,
    List<String>? allowedExtensions,
  }) async {
    if (_inFlight) return const [];
    _inFlight = true;
    try {
      if (!kIsWeb && Platform.isWindows) {
        return await _pickFilesWindows(
          allowMultiple: allowMultiple,
          allowedExtensions: allowedExtensions,
        );
      }
      final groups = allowedExtensions != null && allowedExtensions.isNotEmpty
          ? [XTypeGroup(label: 'Files', extensions: allowedExtensions)]
          : const <XTypeGroup>[];

      final List<XFile> picked;
      if (allowMultiple) {
        picked = await openFiles(acceptedTypeGroups: groups);
      } else {
        final one = await openFile(acceptedTypeGroups: groups);
        picked = one == null ? const [] : [one];
      }

      final results = <PickedFileRef>[];
      for (final f in picked) {
        int size = 0;
        Uint8List? data;
        try {
          size = await f.length();
          if (kIsWeb && size <= _maxWebReadBytes) {
            data = await f.readAsBytes();
            size = data.length;
          }
        } catch (_) {}
        results.add(
          PickedFileRef(
            name: f.name,
            path: f.path.isNotEmpty ? f.path : f.name,
            sizeBytes: size,
            bytes: data,
          ),
        );
      }
      return results;
    } finally {
      _inFlight = false;
    }
  }

  Future<String?> _pickSaveFileWindows({
    required String suggestedName,
    String? initialDirectory,
  }) async {
    final safeName = suggestedName.replaceAll("'", "''");
    final safeInit = (initialDirectory ?? '').replaceAll("'", "''");
    final initLine = safeInit.isNotEmpty
        ? "\$dlg.InitialDirectory = '$safeInit'"
        : '';
    final script = '''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.SaveFileDialog
\$dlg.AutoUpgradeEnabled = \$true
\$dlg.FileName = '$safeName'
\$dlg.Filter = 'All files (*.*)|*.*'
\$dlg.RestoreDirectory = \$true
$initLine
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  Write-Output \$dlg.FileName
}
''';
    final proc = await Process.start('powershell.exe', [
      '-STA',
      '-NoProfile',
      '-NonInteractive',
      '-WindowStyle',
      'Hidden',
      '-EncodedCommand',
      _encodePsUtf16Le(script),
    ]);
    unawaited(proc.stderr.drain<void>());
    final out = await utf8.decoder.bind(proc.stdout).join();
    await proc.exitCode;
    final trimmed = out.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<String?> pickDirectory({String? initialDirectory}) async {
    if (_inFlight) return null;
    _inFlight = true;
    try {
      if (!kIsWeb && Platform.isWindows) {
        return await _pickDirectoryWindows(initialDirectory: initialDirectory);
      }
      return await getDirectoryPath(initialDirectory: initialDirectory);
    } finally {
      _inFlight = false;
    }
  }

  @override
  Future<String?> pickSaveFile({
    required String suggestedName,
    String? initialDirectory,
  }) async {
    if (_inFlight) return null;
    _inFlight = true;
    try {
      if (!kIsWeb && Platform.isWindows) {
        return await _pickSaveFileWindows(
          suggestedName: suggestedName,
          initialDirectory: initialDirectory,
        );
      }
      final loc = await getSaveLocation(
        suggestedName: suggestedName,
        initialDirectory: initialDirectory,
      );
      return loc?.path;
    } finally {
      _inFlight = false;
    }
  }
}
