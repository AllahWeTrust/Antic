import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/workspace/workspace.dart';
import '../providers.dart';

/// The workspace currently opened in the main application shell.
///
/// Workspace selection lives here, separate from agent management, so the
/// shell can switch workspaces without touching agent state directly.
final openedWorkspaceProvider = FutureProvider.autoDispose
    .family<Workspace, String>(
      (ref, id) => ref.watch(workspaceServiceProvider).open(id),
    );

