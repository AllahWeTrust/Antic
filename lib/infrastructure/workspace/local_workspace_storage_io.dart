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
  Future<WorkspaceManifest?> readManifest(String location) async {
    if (location.trim().isEmpty) return null;
    try {
      final manifestFile = File(p.join(location, WorkspaceManifest.fileName));
      if (!await manifestFile.exists()) return null;
      final decoded = jsonDecode(await manifestFile.readAsString());
      if (decoded is Map<String, dynamic>) {
        return WorkspaceManifest.fromJson(decoded);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> initializeExisting(
    String location,
    WorkspaceManifest manifest,
  ) async {
    if (location.trim().isEmpty || !p.isAbsolute(location)) {
      throw const WorkspaceStorageException(
        'Choose an absolute folder path for the workspace.',
      );
    }
    final dir = Directory(location);
    if (!await dir.exists()) {
      throw const WorkspaceStorageException(
        'Selected folder does not exist on disk.',
      );
    }
    final manifestFile = File(p.join(dir.path, WorkspaceManifest.fileName));
    if (await manifestFile.exists()) return;
    try {
      final tmp = File('${manifestFile.path}.tmp');
      await tmp.writeAsString(
        const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
        flush: true,
      );
      await tmp.rename(manifestFile.path);
    } on FileSystemException catch (e) {
      throw WorkspaceStorageException(
        'Could not initialize workspace in folder: ${e.osError?.message ?? e.message}',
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

  @override
  Future<void> updateManifest(
    String location,
    WorkspaceManifest manifest,
  ) async {
    final dir = Directory(location);
    if (!await dir.exists()) return;
    final manifestFile = File(p.join(dir.path, WorkspaceManifest.fileName));
    try {
      final tmp = File('${manifestFile.path}.tmp');
      await tmp.writeAsString(
        const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
        flush: true,
      );
      await tmp.rename(manifestFile.path);
    } on FileSystemException catch (e) {
      throw WorkspaceStorageException(
        'Could not update the workspace manifest: ${e.osError?.message ?? e.message}',
      );
    }
  }

  @override
  Future<void> move(String from, String to) async {
    if (to.trim().isEmpty || !p.isAbsolute(to)) {
      throw const WorkspaceStorageException(
        'Choose an absolute folder path for the workspace.',
      );
    }
    final normalizedFrom = p.normalize(from);
    final normalizedTo = p.normalize(to);
    if (p.equals(normalizedFrom, normalizedTo)) return;
    if (p.isWithin(normalizedFrom, normalizedTo)) {
      throw const WorkspaceStorageException(
        'Cannot move a workspace inside its own folder.',
      );
    }

    final src = Directory(normalizedFrom);
    final dst = Directory(normalizedTo);

    try {
      if (await dst.exists() && !await dst.list().isEmpty) {
        throw const WorkspaceStorageException(
          'The destination folder is not empty. Choose an empty or new folder.',
        );
      }
      await Directory(p.dirname(normalizedTo)).create(recursive: true);

      if (!await src.exists()) {
        await dst.create(recursive: true);
        return;
      }

      // If an empty destination folder already exists, remove it so rename works.
      if (await dst.exists()) {
        await dst.delete();
      }

      try {
        await src.rename(normalizedTo);
      } on FileSystemException {
        // Cross-volume move (e.g. C:\ -> D:\): copy first, then remove source.
        await _copyDirectory(src, dst);
        await src.delete(recursive: true);
      }
    } on WorkspaceStorageException {
      rethrow;
    } on FileSystemException catch (e) {
      throw WorkspaceStorageException(
        'Could not move the workspace folder: ${e.osError?.message ?? e.message}',
      );
    }
  }

  Future<void> _copyDirectory(Directory src, Directory dst) async {
    await dst.create(recursive: true);
    await for (final entity in src.list(followLinks: false)) {
      final targetPath = p.join(dst.path, p.basename(entity.path));
      if (entity is File) {
        await entity.copy(targetPath);
      } else if (entity is Directory) {
        await _copyDirectory(entity, Directory(targetPath));
      }
    }
  }

  @override
  Future<bool> isBoilerplateOnly(String location) async {
    if (location.trim().isEmpty) return false;
    try {
      final dir = Directory(location);
      if (!await dir.exists()) return false;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          final name = p.basename(entity.path).toLowerCase();
          if (name != WorkspaceManifest.fileName.toLowerCase()) {
            return false;
          }
        }
      }
      return true;
    } on FileSystemException {
      return false;
    }
  }

  @override
  Future<void> delete(String location) async {
    final dir = Directory(location);
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } on FileSystemException catch (e) {
      throw WorkspaceStorageException(
        'Could not delete the workspace folder: ${e.osError?.message ?? e.message}',
      );
    }
  }
}
