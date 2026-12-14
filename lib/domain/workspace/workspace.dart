import 'package:freezed_annotation/freezed_annotation.dart';

import 'deployment.dart';

part 'workspace.freezed.dart';
part 'workspace.g.dart';

/// A registered workspace: the persistent environment holding an entire
/// agentic system (agents, memories, conversations, skills, tools, ...).
///
/// This entity is the *registry* view of a workspace. The workspace contents
/// live at [location] and are owned by the workspace itself.
@freezed
abstract class Workspace with _$Workspace {
  const factory Workspace({
    required String id,
    required String name,
    String? description,
    required DeploymentType deployment,

    /// Filesystem path (local) or server address (cloud / custom).
    required String location,
    required ConnectionStatus status,
    required DateTime createdAt,
    required DateTime lastUsedAt,

    /// Sample entry seeded for demonstration; never backed by a real service.
    @Default(false) bool isDemo,
  }) = _Workspace;

  const Workspace._();

  factory Workspace.fromJson(Map<String, Object?> json) =>
      _$WorkspaceFromJson(json);

  bool get isRemote => deployment != DeploymentType.local;
}

