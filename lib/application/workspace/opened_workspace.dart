import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/workspace/workspace.dart';
import '../providers.dart';
import '../server/workspace_sync_bus.dart';

/// The workspace currently opened in the main application shell.
///
/// Workspace selection lives here, separate from agent management, so the
/// shell can switch workspaces without touching agent state directly.
final openedWorkspaceProvider = FutureProvider.autoDispose
    .family<Workspace, String>((ref, id) {
      final hostSub =
          WorkspaceSyncBus.instance.remoteHostWorkspacesAppliedStream.listen((_) {
        ref.invalidateSelf();
      });
      final wsSub = WorkspaceSyncBus.instance.remoteAppliedStream.listen((wsId) {
        if (wsId == id) ref.invalidateSelf();
      });
      ref.onDispose(() {
        unawaited(hostSub.cancel());
        unawaited(wsSub.cancel());
      });
      return ref.watch(workspaceServiceProvider).open(id);
    });

