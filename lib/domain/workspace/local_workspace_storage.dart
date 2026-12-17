import 'workspace_manifest.dart';

/// Platform adapter that owns the on-device storage of *local* workspaces.
///
/// Native platforms use a directory per workspace; the web uses browser
/// storage. Business logic never touches `dart:io` directly.
abstract interface class LocalWorkspaceStorage {
  /// Whether locations are user-visible filesystem paths that can be edited.
  bool get supportsCustomLocation;

  /// Suggested location for a new workspace named [name].
  Future<String> suggestLocation(String name);

  /// Creates the workspace at [location] and writes its manifest.
  ///
  /// Throws [WorkspaceStorageException] if the location is unusable.
  Future<void> initialize(String location, WorkspaceManifest manifest);

  /// Reads an existing `antic-workspace.json` manifest at [location], or
  /// returns `null` if none exists yet.
  Future<WorkspaceManifest?> readManifest(String location);

  /// Ensures `antic-workspace.json` exists inside an existing (possibly
  /// non-empty) directory [location] without overwriting existing files.
  Future<void> initializeExisting(String location, WorkspaceManifest manifest);

  /// Whether a workspace still exists at [location].
  Future<bool> exists(String location);

  /// Updates the manifest file at [location] if present.
  Future<void> updateManifest(String location, WorkspaceManifest manifest);

  /// Moves a local workspace folder from [from] to [to], removing [from] only
  /// after [to] is safely written.
  Future<void> move(String from, String to);

  /// Returns `true` when [location] contains only ANTIC boilerplate
  /// (`antic-workspace.json` and/or empty folders) with no user files or models.
  Future<bool> isBoilerplateOnly(String location);

  /// Deletes the workspace folder at [location] from local storage.
  Future<void> delete(String location);
}

class WorkspaceStorageException implements Exception {
  const WorkspaceStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

