import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/workspace/workspace_list_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../core/widgets/deployment_style.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/workspace.dart';
import 'workspace_tile.dart';

/// Search, filters and the virtualized, cursor-paginated workspace list.
class WorkspaceBrowser extends ConsumerStatefulWidget {
  const WorkspaceBrowser({
    super.key,
    required this.compact,
    required this.listHeight,
    required this.rowExtent,
    required this.searchFocusNode,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
    this.onBulkDelete,
    required this.onCreateRequested,
  });

  final bool compact;
  final double listHeight;
  final double rowExtent;
  final FocusNode searchFocusNode;
  final ValueChanged<Workspace> onOpen;
  final ValueChanged<Workspace> onEdit;
  final ValueChanged<Workspace> onDelete;
  final Future<void> Function(List<Workspace> selected)? onBulkDelete;
  final VoidCallback onCreateRequested;

  @override
  ConsumerState<WorkspaceBrowser> createState() => _WorkspaceBrowserState();
}

class _WorkspaceBrowserState extends ConsumerState<WorkspaceBrowser> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  String? _highlightedId;
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  /// Prefetch the next batch when this close to the end.
  double get _prefetchDistance => widget.rowExtent * 5;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    final query = ref.read(workspaceListControllerProvider).query;
    _search.text = query.search;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!mounted || !_scroll.hasClients) return;
    if (_scroll.position.extentAfter < _prefetchDistance) {
      ref.read(workspaceListControllerProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspaceListControllerProvider);
    final controller = ref.read(workspaceListControllerProvider.notifier);

    // If a page doesn't fill the viewport, keep loading until it does.
    ref.listen(workspaceListControllerProvider, (prev, next) {
      if (prev?.query != next.query && _scroll.hasClients) {
        _scroll.jumpTo(0);
      }
      if (next.hasMore && !next.isLoading && next.error == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadMore());
      }
    });

    final search = _SearchField(
      controller: _search,
      focusNode: widget.searchFocusNode,
      onChanged: controller.setSearch,
      onSubmitted: () {
        final items = state.items;
        if (items.isEmpty) return;
        widget.onOpen(
          items.firstWhere(
            (w) => w.id == _highlightedId,
            orElse: () => items.first,
          ),
        );
      },
    );
    final filters = AnticSegmented<WorkspaceFilter>(
      keyPrefix: 'filter',
      semanticLabel: 'Filter workspaces',
      expand: widget.compact,
      selected: state.query.filter,
      onChanged: controller.setFilter,
      segments: [
        const AnticSegment(value: WorkspaceFilter.all, label: 'All'),
        for (final f in [
          WorkspaceFilter.local,
          WorkspaceFilter.cloud,
          WorkspaceFilter.connected,
        ])
          AnticSegment(
            value: f,
            label: f.deployment!.label,
            icon: widget.compact ? null : f.deployment!.icon,
          ),
      ],
    );

    final selectBtn =
        (!_selectionMode &&
            state.items.isNotEmpty &&
            widget.onBulkDelete != null)
        ? TextButton.icon(
            key: const ValueKey('workspace-bulk-select-btn'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AnticRadii.pill),
                side: BorderSide(color: AnticColors.hairline),
              ),
            ),
            onPressed: () => setState(() {
              _selectionMode = true;
              _selectedIds.clear();
            }),
            icon: Icon(
              Icons.checklist_rounded,
              size: 14,
              color: AnticColors.textSecondary,
            ),
            label: Text(
              'Select',
              style: TextStyle(
                fontSize: 11.5,
                color: AnticColors.textSecondary,
              ),
            ),
          )
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.compact) ...[
          search,
          const SizedBox(height: Gap.sm),
          Row(
            children: [
              Expanded(child: filters),
              if (selectBtn != null) ...[
                const SizedBox(width: Gap.sm),
                selectBtn,
              ],
            ],
          ),
        ] else
          Row(
            children: [
              Expanded(child: search),
              const SizedBox(width: Gap.md),
              filters,
              if (selectBtn != null) ...[
                const SizedBox(width: Gap.sm),
                selectBtn,
              ],
            ],
          ),
        SizedBox(height: widget.compact ? Gap.md : Gap.lg),
        SizedBox(height: widget.listHeight, child: _buildList(state)),
        const SizedBox(height: Gap.sm),
        if (_selectionMode) ...[
          Builder(
            builder: (context) {
              final visibleIds = {for (final w in state.items) w.id};
              final visibleSelected = _selectedIds.intersection(visibleIds);
              return _BulkSelectionBar(
                totalVisible: state.items.length,
                selectedCount: visibleSelected.length,
                onSelectAll: () => setState(() {
                  if (visibleSelected.length == state.items.length) {
                    _selectedIds.removeAll(visibleIds);
                  } else {
                    _selectedIds
                      ..clear()
                      ..addAll(visibleIds);
                  }
                }),
                onCancel: () => setState(() {
                  _selectionMode = false;
                  _selectedIds.clear();
                }),
                onDeleteSelected:
                    visibleSelected.isEmpty || widget.onBulkDelete == null
                    ? null
                    : () async {
                        final targets = state.items
                            .where((w) => visibleSelected.contains(w.id))
                            .toList(growable: false);
                        if (targets.isEmpty) return;
                        await widget.onBulkDelete!(targets);
                        if (mounted) {
                          setState(() {
                            _selectionMode = false;
                            _selectedIds.clear();
                          });
                        }
                      },
              );
            },
          ),
        ] else
          _Footer(state: state, onRetry: controller.loadMore),
      ],
    );
  }

  Widget _buildList(WorkspaceListState state) {
    final controller = ref.read(workspaceListControllerProvider.notifier);

    if (state.isLoading && state.items.isEmpty) {
      return _SkeletonList(rowExtent: widget.rowExtent);
    }
    if (state.error != null) {
      return _CenteredState(
        icon: Icons.error_outline_rounded,
        iconColor: AnticColors.danger,
        title: 'Could not load workspaces',
        message: '${state.error}',
        action: AnticButton(
          label: 'Retry',
          icon: Icons.refresh_rounded,
          variant: AnticButtonVariant.outline,
          onPressed: controller.refresh,
        ),
      );
    }
    if (state.isEmpty) {
      final filtered =
          state.query.search.isNotEmpty ||
          state.query.filter != WorkspaceFilter.all;
      return filtered
          ? _CenteredState(
              icon: Icons.search_off_rounded,
              title: 'No matching workspaces',
              message: 'Try a different search or filter.',
              action: AnticButton(
                label: 'Clear filters',
                variant: AnticButtonVariant.outline,
                onPressed: () {
                  _search.clear();
                  controller
                    ..setSearch('')
                    ..setFilter(WorkspaceFilter.all);
                },
              ),
            )
          : _CenteredState(
              icon: Icons.view_in_ar_outlined,
              title: 'No workspaces yet',
              message:
                  'A workspace holds your agents, memories and knowledge.',
              action: AnticButton(
                label: 'Create your first workspace',
                icon: Icons.add_rounded,
                onPressed: widget.onCreateRequested,
              ),
            );
    }

    final items = state.items;
    final highlightedId = items.any((w) => w.id == _highlightedId)
        ? _highlightedId
        : items.first.id;
    final now = DateTime.now();

    return Stack(
      children: [
        AnticKeyboardScrollScope(
          controller: _scroll,
          hasMoreForEdge: () =>
              ref.read(workspaceListControllerProvider).hasMore,
          onLoadMoreForEdge: () async {
            final cur = ref.read(workspaceListControllerProvider);
            if (!cur.hasMore) return false;
            final prevLen = cur.items.length;
            await ref.read(workspaceListControllerProvider.notifier).loadMore();
            if (!mounted) return false;
            return ref.read(workspaceListControllerProvider).items.length >
                prevLen;
          },
          builder: (context, ctrl) => Scrollbar(
            controller: ctrl,
            thumbVisibility: !widget.compact,
            child: ListView.builder(
              key: const ValueKey('workspace-list'),
              controller: ctrl,
              padding: EdgeInsets.only(right: widget.compact ? 0 : Gap.md),
              itemExtent: widget.rowExtent,
              // Render only visible rows plus a small buffer.
              scrollCacheExtent: ScrollCacheExtent.pixels(widget.rowExtent * 3),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final ws = items[i];
                return WorkspaceTile(
                  key: ValueKey(ws.id),
                  workspace: ws,
                  now: now,
                  compact: widget.compact,
                  highlighted: _selectionMode
                      ? _selectedIds.contains(ws.id)
                      : ws.id == highlightedId,
                  selectionMode: _selectionMode,
                  selected: _selectedIds.contains(ws.id),
                  onToggleSelect: () => setState(() {
                    if (_selectedIds.contains(ws.id)) {
                      _selectedIds.remove(ws.id);
                    } else {
                      _selectedIds.add(ws.id);
                    }
                  }),
                  onOpen: () => widget.onOpen(ws),
                  onEdit: () => widget.onEdit(ws),
                  onDelete: () => widget.onDelete(ws),
                  onHighlight: (on) {
                    if (on && _highlightedId != ws.id) {
                      setState(() => _highlightedId = ws.id);
                    }
                  },
                );
              },
            ),
          ),
        ),
        if (state.isLoading)
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const ValueKey('workspace-search'),
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: (_) => onSubmitted(),
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: 'Search workspaces…',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  key: const ValueKey('workspace-search-clear'),
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          borderSide: BorderSide(color: AnticColors.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          borderSide: BorderSide(color: AnticColors.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          borderSide: BorderSide(color: AnticColors.goldLine, width: 1.2),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.state, required this.onRetry});

  final WorkspaceListState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 12.5, color: AnticColors.textSecondary);
    final Widget child;
    if (state.loadMoreError != null) {
      child = Row(
        key: const ValueKey('footer-error'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, size: 15, color: AnticColors.danger),
          const SizedBox(width: 6),
          Text('Couldn’t load more.', style: style),
          TextButton(
            key: const ValueKey('footer-retry'),
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      );
    } else if (state.isLoadingMore) {
      child = Row(
        key: const ValueKey('footer-loading'),
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(
            dimension: 12,
            child: CircularProgressIndicator(strokeWidth: 1.6),
          ),
          const SizedBox(width: Gap.sm),
          Text('Loading more workspaces…', style: style),
        ],
      );
    } else if (state.hasMore) {
      child = Row(
        key: const ValueKey('footer-more'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: AnticColors.textSecondary,
          ),
          const SizedBox(width: 4),
          Text('Scroll to load more workspaces', style: style),
        ],
      );
    } else if (state.items.isNotEmpty && !state.isLoading) {
      final n = state.items.length;
      child = Text(
        key: const ValueKey('footer-end'),
        '${formatCompactCount(n)} workspace${n == 1 ? '' : 's'}',
        style: style.copyWith(color: AnticColors.textMuted),
      );
    } else {
      child = const SizedBox(key: ValueKey('footer-none'));
    }
    return SizedBox(
      height: 32,
      child: Center(
        child: AnimatedSwitcher(duration: AnticMotion.fast, child: child),
      ),
    );
  }
}

class _BulkSelectionBar extends StatelessWidget {
  const _BulkSelectionBar({
    required this.totalVisible,
    required this.selectedCount,
    required this.onSelectAll,
    required this.onCancel,
    required this.onDeleteSelected,
  });

  final int totalVisible;
  final int selectedCount;
  final VoidCallback onSelectAll;
  final VoidCallback onCancel;
  final VoidCallback? onDeleteSelected;

  @override
  Widget build(BuildContext context) {
    final allSelected = totalVisible > 0 && selectedCount == totalVisible;
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          TextButton(
            key: const ValueKey('workspace-bulk-select-all'),
            onPressed: onSelectAll,
            child: Text(
              allSelected ? 'Clear All' : 'Select All (${formatCompactCount(totalVisible)})',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              '${formatCompactCount(selectedCount)} selected',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: AnticColors.textMuted,
              ),
            ),
          ),
          TextButton(
            key: const ValueKey('workspace-bulk-cancel'),
            onPressed: onCancel,
            child: const Text('Cancel', style: TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 6),
          FilledButton.icon(
            key: const ValueKey('workspace-bulk-delete-btn'),
            style: FilledButton.styleFrom(
              backgroundColor: AnticColors.danger,
              foregroundColor: AnticColors.onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 30),
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 15),
            label: Text(
              'Delete (${formatCompactCount(selectedCount)})',
              style: const TextStyle(fontSize: 12),
            ),
            onPressed: onDeleteSelected,
          ),
        ],
      ),
    );
  }
}

class _CenteredState extends StatelessWidget {
  const _CenteredState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.iconColor,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Gap.lg),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 30, color: iconColor ?? AnticColors.gold),
            const SizedBox(height: Gap.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AnticColors.marble,
              ),
            ),
            const SizedBox(height: Gap.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AnticColors.textSecondary),
            ),
            if (action != null) ...[const SizedBox(height: Gap.lg), action!],
          ],
        ),
      ),
    );
  }
}

/// Static placeholders while the first page loads.
class _SkeletonList extends StatelessWidget {
  const _SkeletonList({required this.rowExtent});

  final double rowExtent;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading workspaces',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var i = 0; i < 4; i++)
            Container(
              height: rowExtent - 6,
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AnticRadii.control + 2),
                color: AnticColors.marble.withValues(alpha: 0.03 - i * 0.005),
                border: Border.all(color: AnticColors.hairline),
              ),
            ),
        ],
      ),
    );
  }
}
