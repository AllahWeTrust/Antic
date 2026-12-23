import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';
import '../../domain/workspace/workspace_query.dart';
import '../providers.dart';
import '../server/workspace_sync_bus.dart';

/// Immutable view state for the workspace list.
class WorkspaceListState {
  const WorkspaceListState({
    this.query = const WorkspaceQuery(),
    this.items = const [],
    this.nextCursor,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.error,
    this.loadMoreError,
  });

  final WorkspaceQuery query;
  final List<Workspace> items;
  final String? nextCursor;

  /// First page of the current query is loading.
  final bool isLoading;
  final bool isLoadingMore;

  /// Failure loading the first page.
  final Object? error;

  /// Failure loading a subsequent page (items stay visible).
  final Object? loadMoreError;

  bool get hasMore => nextCursor != null;
  bool get isEmpty => !isLoading && error == null && items.isEmpty;

  WorkspaceListState copyWith({
    WorkspaceQuery? query,
    List<Workspace>? items,
    String? Function()? nextCursor,
    bool? isLoading,
    bool? isLoadingMore,
    Object? Function()? error,
    Object? Function()? loadMoreError,
  }) => WorkspaceListState(
    query: query ?? this.query,
    items: items ?? this.items,
    nextCursor: nextCursor != null ? nextCursor() : this.nextCursor,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    error: error != null ? error() : this.error,
    loadMoreError: loadMoreError != null ? loadMoreError() : this.loadMoreError,
  );
}

/// Cursor-based infinite loading of the workspace registry.
///
/// Only the batches the user has scrolled to are held in memory; widgets are
/// virtualized by the list view.
class WorkspaceListController extends Notifier<WorkspaceListState> {
  static const int pageSize = 20;
  static const Duration searchDebounce = Duration(milliseconds: 250);

  Timer? _debounce;

  /// Incremented whenever the query changes; stale responses are dropped.
  int _generation = 0;

  @override
  WorkspaceListState build() {
    final remoteSub =
        WorkspaceSyncBus.instance.remoteHostWorkspacesAppliedStream.listen((_) {
      if (ref.mounted) unawaited(_loadFirstPage());
    });
    ref.onDispose(() {
      _debounce?.cancel();
      unawaited(remoteSub.cancel());
    });
    Future.microtask(_loadFirstPage);
    return const WorkspaceListState();
  }

  void setFilter(WorkspaceFilter filter) {
    if (filter == state.query.filter) return;
    _applyQuery(state.query.copyWith(filter: filter));
  }

  void setSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(searchDebounce, () {
      if (text.trim() == state.query.search) return;
      _applyQuery(state.query.copyWith(search: text.trim()));
    });
  }

  Future<void> refresh() => _loadFirstPage();

  Future<void> loadMore() async {
    final s = state;
    if (s.isLoading || s.isLoadingMore || !s.hasMore) return;
    final generation = _generation;
    state = s.copyWith(isLoadingMore: true, loadMoreError: () => null);
    try {
      final page = await ref
          .read(workspaceServiceProvider)
          .fetchPage(query: s.query, cursor: s.nextCursor, limit: pageSize);
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(
        items: [...state.items, ...page.items],
        nextCursor: () => page.nextCursor,
        isLoadingMore: false,
      );
    } catch (e) {
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(isLoadingMore: false, loadMoreError: () => e);
    }
  }

  void _applyQuery(WorkspaceQuery query) {
    state = state.copyWith(query: query);
    unawaited(_loadFirstPage());
  }

  Future<void> _loadFirstPage() async {
    final generation = ++_generation;
    final query = state.query;
    state = WorkspaceListState(query: query, items: state.items);
    try {
      final page = await ref
          .read(workspaceServiceProvider)
          .fetchPage(query: query, limit: pageSize);
      if (!ref.mounted || generation != _generation) return;
      state = WorkspaceListState(
        query: query,
        items: page.items,
        nextCursor: page.nextCursor,
        isLoading: false,
      );
    } catch (e) {
      if (!ref.mounted || generation != _generation) return;
      state = WorkspaceListState(query: query, isLoading: false, error: e);
    }
  }
}

final workspaceListControllerProvider =
    NotifierProvider.autoDispose<WorkspaceListController, WorkspaceListState>(
      WorkspaceListController.new,
    );

