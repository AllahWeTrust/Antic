import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Reads an image (screenshot, copied bitmap, or copied image file) from the
/// OS clipboard and writes/returns a local file path ready for attachment.
/// Returns `null` if the clipboard does not currently contain an image.
class ClipboardImageService {
  const ClipboardImageService._();

  static const _imageExts = {'.png', '.jpg', '.jpeg', '.webp'};

  static Future<String?> readImageToTempFile() async {
    if (kIsWeb) return null;
    // Fast-path: if the clipboard has text, never spawn PowerShell or contend
    // for the Windows OpenClipboard lock during Ctrl+V text paste.
    try {
      if (await Clipboard.hasStrings()) return null;
    } catch (_) {}
    final ts = DateTime.now().millisecondsSinceEpoch;
    final outPath = p.join(
      Directory.systemTemp.path,
      'antic_paste_$ts.png',
    );

    if (Platform.isWindows) {
      return _readWindows(outPath);
    }
    if (Platform.isMacOS) {
      return _readMacOS(outPath);
    }
    if (Platform.isLinux) {
      return _readLinux(outPath);
    }
    return null;
  }

  static String _encodePs(String script) {
    final units = script.codeUnits;
    final bytes = <int>[];
    for (final u in units) {
      bytes.add(u & 0xFF);
      bytes.add((u >> 8) & 0xFF);
    }
    return base64Encode(bytes);
  }

  static Future<String?> _readWindows(String outPath) async {
    final escaped = outPath.replaceAll("'", "''");
    // Check both bitmap image (Win+Shift+S / PrintScreen / browser Copy Image)
    // and copied image files in File Explorer (FileDropList).
    final script = '''
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
if ([System.Windows.Forms.Clipboard]::ContainsImage()) {
  \$img = [System.Windows.Forms.Clipboard]::GetImage()
  if (\$null -ne \$img) {
    \$img.Save('$escaped', [System.Drawing.Imaging.ImageFormat]::Png)
    \$img.Dispose()
    Write-Output 'SAVED:$escaped'
  }
} elseif ([System.Windows.Forms.Clipboard]::ContainsFileDropList()) {
  \$files = [System.Windows.Forms.Clipboard]::GetFileDropList()
  foreach (\$f in \$files) {
    \$ext = [System.IO.Path]::GetExtension(\$f).ToLowerInvariant()
    if (\$ext -in @('.png','.jpg','.jpeg','.webp')) {
      Write-Output "FILE:\$f"
      break
    }
  }
}
''';
    try {
      final res = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-STA',
          '-NonInteractive',
          '-EncodedCommand',
          _encodePs(script),
        ],
      );
      if (res.exitCode != 0) return null;
      final out = (res.stdout as String).trim();
      if (out.startsWith('SAVED:')) {
        final path = out.substring(6).trim();
        if (await File(path).exists()) return path;
      } else if (out.startsWith('FILE:')) {
        final path = out.substring(5).trim();
        if (await File(path).exists() &&
            _imageExts.contains(p.extension(path).toLowerCase())) {
          return path;
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _readMacOS(String outPath) async {
    final escaped = outPath.replaceAll('"', '\\"');
    try {
      final res = await Process.run('osascript', [
        '-e',
        'try',
        '-e',
        'set imgData to the clipboard as «class PNGf»',
        '-e',
        'set fp to open for access POSIX file "$escaped" with write permission',
        '-e',
        'write imgData to fp',
        '-e',
        'close access fp',
        '-e',
        'return "OK"',
        '-e',
        'on error',
        '-e',
        'return "NONE"',
        '-e',
        'end try',
      ]);
      if (res.exitCode == 0 && (res.stdout as String).trim() == 'OK') {
        if (await File(outPath).exists()) return outPath;
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _readLinux(String outPath) async {
    try {
      final res = await Process.run(
        'sh',
        [
          '-c',
          'if command -v wl-paste >/dev/null 2>&1; then wl-paste --type image/png > "$outPath" 2>/dev/null; '
              'elif command -v xclip >/dev/null 2>&1; then xclip -selection clipboard -t image/png -o > "$outPath" 2>/dev/null; fi',
        ],
      );
      if (res.exitCode == 0) {
        final f = File(outPath);
        if (await f.exists() && await f.length() > 0) return outPath;
      }
    } catch (_) {}
    return null;
  }
}
