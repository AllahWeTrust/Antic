import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/workspace/local_workspace_storage.dart';
import '../../domain/workspace/workspace_manifest.dart';
import 'local_workspace_storage.dart';

LocalWorkspaceStorage createPlatformStorage() => IoLocalWorkspaceStorage();

/// Stores each local workspace in its own directory:
///
/// ```
/// <Documents>/ANTIC/Workspaces/<Name>/
///   antic-workspace.json   (portable manifest, schemaVersion)
/// ```
class IoLocalWorkspaceStorage implements LocalWorkspaceStorage {
  IoLocalWorkspaceStorage({Future<Directory> Function()? rootProvider})
    : _rootProvider = rootProvider ?? _defaultRoot;

  final Future<Directory> Function() _rootProvider;

  static Future<Directory> _defaultRoot() async {
    // Desktop: visible user Documents folder. Mobile: app sandbox documents.
    final base = await getApplicationDocumentsDirectory();
    return Directory(p.join(base.path, 'ANTIC', 'Workspaces'));
  }

  @override
  bool get supportsCustomLocation =>
      !(Platform.isAndroid || Platform.isIOS);

  @override
  Future<String> suggestLocation(String name) async {
    final root = await _rootProvider();
    return p.join(root.path, workspaceSlug(name));
  }

  @override
  Future<void> initialize(String location, WorkspaceManifest manifest) async {
    if (location.trim().isEmpty || !p.isAbsolute(location)) {
      throw const WorkspaceStorageException(
        'Choose an absolute folder path for the workspace.',
      );
    }
    final dir = Directory(location);
    final manifestFile = File(p.join(dir.path, WorkspaceManifest.fileName));

    try {
      if (await manifestFile.exists()) {
        throw const WorkspaceStorageException(
          'A workspace already exists in this folder.',
        );
      }
      if (await dir.exists() && !await dir.list().isEmpty) {
        throw const WorkspaceStorageException(
          'This folder is not empty. Choose an empty or new folder.',
        );
      }
      await dir.create(recursive: true);

      // Write atomically: temp file then rename.
      final tmp = File('${manifestFile.path}.tmp');
      await tmp.writeAsString(
        const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
        flush: true,
      );
      await tmp.rename(manifestFile.path);
    } on FileSystemException catch (e) {
      throw WorkspaceStorageException(
        'Could not create the workspace folder: ${e.osError?.message ?? e.message}',
      );
    }
  }

  @override
  Future<bool> exists(String location) async {
    try {
      return await File(p.join(location, WorkspaceManifest.fileName)).exists();
    } on FileSystemException {
      return false;
    }
  }
}
