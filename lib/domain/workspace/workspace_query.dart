import 'deployment.dart';
import 'workspace.dart';

/// Search + filter criteria for listing workspaces.
class WorkspaceQuery {
  const WorkspaceQuery({this.search = '', this.filter = WorkspaceFilter.all});

  final String search;
  final WorkspaceFilter filter;

  WorkspaceQuery copyWith({String? search, WorkspaceFilter? filter}) =>
      WorkspaceQuery(
        search: search ?? this.search,
        filter: filter ?? this.filter,
      );

  @override
  bool operator ==(Object other) =>
      other is WorkspaceQuery &&
      other.search == search &&
      other.filter == filter;

  @override
  int get hashCode => Object.hash(search, filter);
}

/// One batch of a cursor-paginated workspace listing.
///
/// [nextCursor] is opaque to callers; `null` means the end was reached.
class WorkspacePage {
  const WorkspacePage({required this.items, this.nextCursor});

  final List<Workspace> items;
  final String? nextCursor;

  bool get hasMore => nextCursor != null;
}

