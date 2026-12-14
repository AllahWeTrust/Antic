import '../../domain/workspace/local_workspace_storage.dart';
import 'local_workspace_storage_web.dart'
    if (dart.library.io) 'local_workspace_storage_io.dart'
    as impl;

/// Returns the platform-appropriate [LocalWorkspaceStorage].
LocalWorkspaceStorage createLocalWorkspaceStorage() =>
    impl.createPlatformStorage();

/// Filesystem-safe folder name derived from a workspace name.
String workspaceSlug(String name) {
  final cleaned = name
      .trim()
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[. ]+$'), '');
  return cleaned.isEmpty ? 'Workspace' : cleaned;
}

