import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../domain/workspace/workspace.dart';
import 'connect_workspace_form.dart';
import 'create_workspace_form.dart';
import 'join_workspace_form.dart';
import 'workspace_browser.dart';

/// What the central rectangle currently shows.
enum PanelMode { list, collapsed, create, join, connect }

/// The single central workspace manager: action header + list or form.
///
/// Create / Join / Connect replace the list in place; the header stays
/// visible and the toggle returns to the list.
class WorkspaceManagerPanel extends StatefulWidget {
  const WorkspaceManagerPanel({
    super.key,
    required this.compact,
    required this.listHeight,
    required this.rowExtent,
  });

  final bool compact;
  final double listHeight;
  final double rowExtent;

  @override
  State<WorkspaceManagerPanel> createState() => _WorkspaceManagerPanelState();
}

class _WorkspaceManagerPanelState extends State<WorkspaceManagerPanel> {
  PanelMode _mode = PanelMode.list;
  final FocusNode _searchFocus = FocusNode(debugLabel: 'workspace-search');

  @override
  void dispose() {
    _searchFocus.dispose();
    super.dispose();
  }

  bool get _isForm =>
      _mode == PanelMode.create ||
      _mode == PanelMode.join ||
      _mode == PanelMode.connect;

  void _select(PanelMode mode) =>
      setState(() => _mode = _mode == mode ? PanelMode.list : mode);

  void _toggle() => setState(
    () => _mode = _mode == PanelMode.list ? PanelMode.collapsed : PanelMode.list,
  );

  void _open(Workspace ws) => context.go(AppRoutes.workspace(ws.id));

  void _focusSearch() {
    if (_mode != PanelMode.list) setState(() => _mode = PanelMode.list);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _searchFocus.requestFocus(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_mode) {
      PanelMode.list => WorkspaceBrowser(
        key: const ValueKey('browser'),
        compact: widget.compact,
        listHeight: widget.listHeight,
        rowExtent: widget.rowExtent,
        searchFocusNode: _searchFocus,
        onOpen: _open,
        onCreateRequested: () => _select(PanelMode.create),
      ),
      PanelMode.collapsed => const SizedBox(
        key: ValueKey('collapsed'),
        width: double.infinity,
      ),
      PanelMode.create => CreateWorkspaceForm(
        key: const ValueKey('create'),
        onCreated: _open,
      ),
      PanelMode.join => JoinWorkspaceForm(
        key: const ValueKey('join'),
        onJoined: _open,
      ),
      PanelMode.connect => ConnectWorkspaceForm(
        key: const ValueKey('connect'),
        onConnected: _open,
      ),
    };

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_isForm) setState(() => _mode = PanelMode.list);
        },
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _focusSearch,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
            _focusSearch,
      },
      child: FocusTraversalGroup(
        child: AnticPanel(
          padding: EdgeInsets.all(widget.compact ? Gap.md : Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ActionRow(
                mode: _mode,
                compact: widget.compact,
                onSelect: _select,
                onToggle: _toggle,
              ),
              AnimatedSize(
                duration: AnticMotion.medium,
                curve: AnticMotion.curve,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: AnticMotion.medium,
                  switchInCurve: AnticMotion.curve,
                  switchOutCurve: Curves.easeIn,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.topCenter,
                    children: [...previous, ?current],
                  ),
                  transitionBuilder: (child, anim) =>
                      FadeTransition(opacity: anim, child: child),
                  child: _mode == PanelMode.collapsed
                      ? body
                      : Padding(
                          key: ValueKey('body-$_mode'),
                          padding: EdgeInsets.only(
                            top: widget.compact ? Gap.md : Gap.xl,
                          ),
                          child: body,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.mode,
    required this.compact,
    required this.onSelect,
    required this.onToggle,
  });

  final PanelMode mode;
  final bool compact;
  final ValueChanged<PanelMode> onSelect;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final showingList = mode == PanelMode.list;
    final noForm = mode == PanelMode.list || mode == PanelMode.collapsed;
    final gap = compact ? Gap.sm : Gap.md;

    Widget tab(PanelMode m, IconData icon, String label, String short) =>
        Expanded(
          child: _ActionTab(
            key: ValueKey('action-${m.name}'),
            icon: icon,
            label: compact ? short : label,
            semanticLabel: label,
            selected: mode == m,
            // Create is the primary call-to-action while no form is open.
            emphasized: noForm && m == PanelMode.create,
            compact: compact,
            onTap: () => onSelect(m),
          ),
        );

    return Row(
      children: [
        tab(PanelMode.create, Icons.add_rounded, 'Create Workspace', 'Create'),
        SizedBox(width: gap),
        tab(PanelMode.join, Icons.group_outlined, 'Join Workspace', 'Join'),
        SizedBox(width: gap),
        tab(PanelMode.connect, Icons.link_rounded, 'Connect Workspace', 'Connect'),
        SizedBox(width: gap),
        _ToggleButton(
          expanded: showingList,
          tooltip: switch (mode) {
            PanelMode.list => 'Collapse workspace list',
            PanelMode.collapsed => 'Show workspaces',
            _ => 'Back to workspaces',
          },
          onTap: onToggle,
          size: compact ? 44 : 46,
        ),
      ],
    );
  }
}

class _ActionTab extends StatelessWidget {
  const _ActionTab({
    super.key,
    required this.icon,
    required this.label,
    required this.semanticLabel,
    required this.selected,
    required this.emphasized,
    required this.compact,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String semanticLabel;
  final bool selected;
  final bool emphasized;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = selected || emphasized;
    final fg = active ? AnticColors.marble : AnticColors.textSecondary;
    final iconColor = active ? AnticColors.gold : AnticColors.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AnticRadii.control + 2),
          child: AnimatedContainer(
            duration: AnticMotion.fast,
            curve: AnticMotion.curve,
            height: compact ? 44 : 46,
            padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AnticRadii.control + 2),
              color: active
                  ? AnticColors.gold.withValues(alpha: selected ? 0.16 : 0.11)
                  : AnticColors.obsidian.withValues(alpha: 0.45),
              border: Border.all(
                color: active ? AnticColors.goldLine : AnticColors.hairline,
                width: selected ? 1.3 : 1,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: compact ? 18 : 20, color: iconColor),
                SizedBox(width: compact ? 6 : Gap.sm),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: compact ? 13 : 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToggleButton extends StatelessWidget {
  const _ToggleButton({
    required this.expanded,
    required this.tooltip,
    required this.onTap,
    required this.size,
  });

  final bool expanded;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        expanded: expanded,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const ValueKey('panel-toggle'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(AnticRadii.control),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AnticRadii.control),
                color: AnticColors.obsidian.withValues(alpha: 0.45),
                border: Border.all(color: AnticColors.hairline),
              ),
              child: AnimatedRotation(
                turns: expanded ? 0 : 0.5,
                duration: AnticMotion.medium,
                curve: AnticMotion.curve,
                child: const Icon(
                  Icons.keyboard_arrow_up_rounded,
                  color: AnticColors.marble,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

