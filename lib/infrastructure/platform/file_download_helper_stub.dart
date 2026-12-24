import 'dart:io';

import 'package:path/path.dart' as p;

/// Saves text content to disk on native Desktop/Mobile and returns the path.
Future<String> saveTextFileDownload({
  required String filename,
  required String content,
  String? preferredDirectory,
}) async {
  final dirPath = (preferredDirectory != null && preferredDirectory.trim().isNotEmpty)
      ? preferredDirectory.trim()
      : Directory.systemTemp.path;
  final dir = Directory(dirPath);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final outPath = p.join(dir.path, filename);
  await File(outPath).writeAsString(content);
  return outPath;
}
