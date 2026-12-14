import 'package:freezed_annotation/freezed_annotation.dart';

import 'deployment.dart';

part 'workspace_manifest.freezed.dart';
part 'workspace_manifest.g.dart';

/// Portable, versioned description of a workspace.
///
/// Written as `antic-workspace.json` at the root of every local workspace and
/// used as the header of the export/import format. It deliberately contains
/// no storage-engine specifics so a workspace can move between SQLite,
/// a remote server or any future backend.
@freezed
abstract class WorkspaceManifest with _$WorkspaceManifest {
  static const String formatId = 'antic.workspace';
  static const int currentSchemaVersion = 1;
  static const String fileName = 'antic-workspace.json';

  const factory WorkspaceManifest({
    @Default(WorkspaceManifest.formatId) String format,
    @Default(WorkspaceManifest.currentSchemaVersion) int schemaVersion,
    required String id,
    required String name,
    String? description,
    required DeploymentType deployment,
    required DateTime createdAt,
  }) = _WorkspaceManifest;

  factory WorkspaceManifest.fromJson(Map<String, Object?> json) =>
      _$WorkspaceManifestFromJson(json);
}

