import '../../domain/workspace/local_workspace_storage.dart';
import '../../domain/workspace/workspace_manifest.dart';
import 'local_workspace_storage.dart';

LocalWorkspaceStorage createPlatformStorage() => BrowserLocalWorkspaceStorage();

/// Web has no user filesystem: local workspaces live in browser storage
/// alongside the registry database (OPFS / IndexedDB via Drift).
class BrowserLocalWorkspaceStorage implements LocalWorkspaceStorage {
  static const String scheme = 'browser';

  @override
  bool get supportsCustomLocation => false;

  @override
  Future<String> suggestLocation(String name) async =>
      '$scheme://antic/${Uri.encodeComponent(workspaceSlug(name))}';

  @override
  Future<void> initialize(String location, WorkspaceManifest manifest) async {
    // The registry entry is the manifest on web; nothing else to create yet.
  }

  @override
  Future<WorkspaceManifest?> readManifest(String location) async => null;

  @override
  Future<void> initializeExisting(
    String location,
    WorkspaceManifest manifest,
  ) async {}

  @override
  Future<bool> exists(String location) async => true;

  @override
  Future<void> updateManifest(
    String location,
    WorkspaceManifest manifest,
  ) async {}

  @override
  Future<void> move(String from, String to) async {}

  @override
  Future<bool> isBoilerplateOnly(String location) async => false;

  @override
  Future<void> delete(String location) async {}
}

