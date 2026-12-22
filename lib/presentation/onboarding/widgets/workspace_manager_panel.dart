import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
import '../../../application/workspace/workspace_list_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/hover_particles.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/remote_workspace_gateway.dart';
import '../../../domain/workspace/server_address.dart';
import '../../../domain/workspace/workspace.dart';
import 'connect_workspace_form.dart';
import 'create_workspace_form.dart';
import 'delete_workspace_dialog.dart';
import 'edit_workspace_form.dart';
import 'workspace_browser.dart';

/// The two primary onboarding actions: Create Workspace and Connect to Workspace.
enum WorkspaceActionForm { create, connect }

/// The single central workspace manager:
/// - Default: two-action header + unified workspace list.
/// - When Create / Connect or Edit is selected: spawns an opaque overlay on
///   top of the entire list area with a Close (`×`) button to return to the list.
class WorkspaceManagerPanel extends ConsumerStatefulWidget {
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
  ConsumerState<WorkspaceManagerPanel> createState() =>
      _WorkspaceManagerPanelState();
}

class _WorkspaceManagerPanelState extends ConsumerState<WorkspaceManagerPanel> {
  WorkspaceActionForm? _activeForm;
  Workspace? _editingWorkspace;
  final FocusNode _searchFocus = FocusNode(debugLabel: 'workspace-search');

  bool get _hasOverlay => _activeForm != null || _editingWorkspace != null;

  @override
  void dispose() {
    _searchFocus.dispose();
    super.dispose();
  }

  void _toggleForm(WorkspaceActionForm target) => setState(() {
    _editingWorkspace = null;
    _activeForm = _activeForm == target ? null : target;
  });

  void _openEdit(Workspace ws) => setState(() {
    _activeForm = null;
    _editingWorkspace = ws;
  });

  void _closeOverlay() {
    if (_hasOverlay) {
      setState(() {
        _activeForm = null;
        _editingWorkspace = null;
      });
    }
  }

  void _open(Workspace ws) => context.go(AppRoutes.workspace(ws.id));

  bool _pickingFolder = false;

  Future<void> _openExistingFolder() async {
    if (_pickingFolder) return;
    _pickingFolder = true;
    try {
      if (kIsWeb ||
          !ref.read(workspaceServiceProvider).supportsCustomLocalPath) {
        final ws = await showDialog<Workspace>(
          context: context,
          barrierColor: AnticColors.barrier,
          builder: (_) => const _ServerFolderBrowserDialog(),
        );
        if (ws != null && mounted) {
          _closeOverlay();
          await ref.read(workspaceListControllerProvider.notifier).refresh();
          if (mounted) _open(ws);
        }
        return;
      }

      // Close any active overlay before opening the native modal folder picker
      // to avoid Win32 modal focus deadlocks.
      _closeOverlay();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final path = await getDirectoryPath(
        confirmButtonText: 'Open Workspace Folder',
      );
      if (path == null || path.trim().isEmpty || !mounted) return;
      final service = ref.read(workspaceServiceProvider);
      try {
        final ws = await service.openExistingLocalFolder(location: path);
        if (!mounted) return;
        _closeOverlay();
        await ref.read(workspaceListControllerProvider.notifier).refresh();
        if (mounted) _open(ws);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not open folder as workspace: '
              '${e.toString().replaceFirst("Exception: ", "")}',
            ),
          ),
        );
      }
    } finally {
      _pickingFolder = false;
    }
  }

  void _focusSearch() {
    _closeOverlay();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _searchFocus.requestFocus(),
    );
  }

  Future<void> _onEdited(Workspace updated) async {
    _closeOverlay();
    await ref.read(workspaceListControllerProvider.notifier).refresh();
  }

  Future<void> _confirmDelete(Workspace ws) async {
    final service = ref.read(workspaceServiceProvider);
    final choice = await showDeleteWorkspaceDialog(
      context,
      workspace: ws,
      supportsLocalFiles: service.supportsCustomLocalPath,
    );
    if (choice == null || !mounted) return;
    try {
      await service.delete(ws.id, deleteLocalFiles: choice.deleteLocalFiles);
      if (!mounted) return;
      if (_editingWorkspace?.id == ws.id) _closeOverlay();
      await ref.read(workspaceListControllerProvider.notifier).refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not delete workspace: $e')));
    }
  }

  Future<void> _confirmBulkDelete(List<Workspace> workspaces) async {
    if (workspaces.isEmpty) return;
    final service = ref.read(workspaceServiceProvider);
    final hasLocalFiles =
        service.supportsCustomLocalPath &&
        workspaces.any(
          (w) => w.deployment == DeploymentType.local && !w.isDemo,
        );
    var deleteLocalFiles = false;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AnticColors.barrier,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          backgroundColor: AnticColors.obsidian,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AnticRadii.panel),
            side: BorderSide(color: AnticColors.danger.withValues(alpha: 0.55)),
          ),
          title: Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 19,
                color: AnticColors.danger,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Delete ${workspaces.length} Workspace${workspaces.length == 1 ? '' : 's'}?',
                  style: const TextStyle(fontSize: 15),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Remove ${workspaces.length} selected workspace(s) from ANTIC? This cannot be undone.',
                style: TextStyle(
                  fontSize: 13,
                  color: AnticColors.textSecondary,
                ),
              ),
              if (hasLocalFiles) ...[
                const SizedBox(height: Gap.sm),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: deleteLocalFiles,
                  onChanged: (v) =>
                      setModal(() => deleteLocalFiles = v ?? false),
                  title: const Text(
                    'Also delete local workspace folders on disk',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              key: const ValueKey('confirm-bulk-delete-btn'),
              style: FilledButton.styleFrom(
                backgroundColor: AnticColors.danger,
                foregroundColor: AnticColors.onPrimary,
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: Text('Delete (${workspaces.length})'),
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      for (final ws in workspaces) {
        final removeDisk =
            deleteLocalFiles &&
            ws.deployment == DeploymentType.local &&
            !ws.isDemo;
        await service.delete(ws.id, deleteLocalFiles: removeDisk);
        if (_editingWorkspace?.id == ws.id) _closeOverlay();
      }
      if (!mounted) return;
      await ref.read(workspaceListControllerProvider.notifier).refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete workspaces: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = _activeForm;
    final editing = _editingWorkspace;
    final hasOverlay = _hasOverlay;

    final Widget? overlayContent = editing != null
        ? EditWorkspaceForm(
            key: ValueKey('edit-${editing.id}'),
            workspace: editing,
            onSaved: _onEdited,
            onDeleteRequested: () => _confirmDelete(editing),
          )
        : switch (form) {
            null => null,
            WorkspaceActionForm.create => CreateWorkspaceForm(
              key: const ValueKey('create'),
              onCreated: _open,
            ),
            WorkspaceActionForm.connect => ConnectWorkspaceForm(
              key: const ValueKey('connect'),
              onConnected: _open,
            ),
          };

    final overlayKey = editing != null
        ? ValueKey('overlay-edit-${editing.id}')
        : form != null
        ? ValueKey('overlay-${form.name}')
        : const ValueKey('no-overlay');

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _closeOverlay,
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
                activeForm: form,
                compact: widget.compact,
                supportsOpenFolder: true,
                onSelect: _toggleForm,
                onOpenFolder: _openExistingFolder,
              ),
              SizedBox(height: widget.compact ? Gap.md : Gap.xl),
              Stack(
                children: [
                  IgnorePointer(
                    ignoring: hasOverlay,
                    child: ExcludeSemantics(
                      excluding: hasOverlay,
                      child: Visibility(
                        visible: !hasOverlay,
                        maintainState: true,
                        maintainAnimation: true,
                        maintainSize: true,
                        child: WorkspaceBrowser(
                          key: const ValueKey('browser'),
                          compact: widget.compact,
                          listHeight: widget.listHeight,
                          rowExtent: widget.rowExtent,
                          searchFocusNode: _searchFocus,
                          onOpen: _open,
                          onEdit: _openEdit,
                          onDelete: _confirmDelete,
                          onBulkDelete: _confirmBulkDelete,
                          onCreateRequested: () =>
                              _toggleForm(WorkspaceActionForm.create),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: !hasOverlay,
                      child: AnimatedSwitcher(
                        duration: AnticMotion.medium,
                        switchInCurve: AnticMotion.curve,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, -0.04),
                              end: Offset.zero,
                            ).animate(anim),
                            child: child,
                          ),
                        ),
                        child: overlayContent == null
                            ? const SizedBox.shrink(key: ValueKey('no-overlay'))
                            : _FormOverlay(
                                key: overlayKey,
                                compact: widget.compact,
                                onClose: _closeOverlay,
                                child: overlayContent,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FormOverlay extends StatelessWidget {
  const _FormOverlay({
    super.key,
    required this.compact,
    required this.onClose,
    required this.child,
  });

  final bool compact;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AnticRadii.control + 2),
        color: AnticColors.obsidian,
        border: Border.all(color: AnticColors.goldLine.withValues(alpha: 0.7)),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(compact ? Gap.md : Gap.lg),
              child: child,
            ),
          ),
          Positioned(
            top: Gap.sm,
            right: Gap.sm,
            child: Tooltip(
              message: 'Close (Esc)',
              child: IconButton(
                key: const ValueKey('overlay-close'),
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, size: 20),
                color: AnticColors.marble,
                hoverColor: AnticColors.gold.withValues(alpha: 0.14),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.activeForm,
    required this.compact,
    required this.supportsOpenFolder,
    required this.onSelect,
    required this.onOpenFolder,
  });

  final WorkspaceActionForm? activeForm;
  final bool compact;
  final bool supportsOpenFolder;
  final ValueChanged<WorkspaceActionForm> onSelect;
  final VoidCallback onOpenFolder;

  @override
  Widget build(BuildContext context) {
    final gap = compact ? Gap.sm : Gap.md;

    Widget tab(
      WorkspaceActionForm action,
      IconData icon,
      String label,
      String short,
    ) => Expanded(
      child: _ActionTab(
        key: ValueKey('action-${action.name}'),
        icon: icon,
        label: compact ? short : label,
        semanticLabel: label,
        selected: activeForm == action,
        emphasized: activeForm == null && action == WorkspaceActionForm.create,
        compact: compact,
        onTap: () => onSelect(action),
      ),
    );

    return Row(
      children: [
        tab(
          WorkspaceActionForm.create,
          Icons.add_rounded,
          'Create Workspace',
          'Create',
        ),
        if (supportsOpenFolder) ...[
          SizedBox(width: gap),
          Expanded(
            child: _ActionTab(
              key: const ValueKey('action-open-folder'),
              icon: Icons.folder_open_rounded,
              label: compact ? 'Open' : 'Open Workspace from Folder',
              semanticLabel: 'Open Existing Folder',
              selected: false,
              emphasized: false,
              compact: compact,
              onTap: onOpenFolder,
            ),
          ),
        ],
        SizedBox(width: gap),
        tab(
          WorkspaceActionForm.connect,
          Icons.link_rounded,
          'Connect to Workspace',
          'Connect',
        ),
      ],
    );
  }
}

class _ActionTab extends StatefulWidget {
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
  State<_ActionTab> createState() => _ActionTabState();
}

class _ActionTabState extends State<_ActionTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected || widget.emphasized;
    final lit = active || _hovered;
    final fg = lit ? AnticColors.marble : AnticColors.textSecondary;
    final iconColor = lit ? AnticColors.gold : AnticColors.textSecondary;
    final radius = BorderRadius.circular(AnticRadii.control + 2);

    final bg = widget.selected
        ? AnticColors.gold.withValues(alpha: _hovered ? 0.22 : 0.16)
        : widget.emphasized
        ? AnticColors.gold.withValues(alpha: _hovered ? 0.18 : 0.10)
        : _hovered
        ? AnticColors.gold.withValues(alpha: 0.11)
        : AnticColors.canvasBlack.withValues(alpha: 0.55);

    final borderColor = widget.selected || _hovered
        ? AnticColors.gold
        : widget.emphasized
        ? AnticColors.goldLine
        : AnticColors.hairline;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.semanticLabel,
      excludeSemantics: true,
      child: HoverParticles(
        borderRadius: radius,
        onHoverChanged: (h) => setState(() => _hovered = h),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: radius,
            child: AnimatedContainer(
              duration: AnticMotion.fast,
              curve: AnticMotion.curve,
              height: widget.compact ? 44 : 46,
              padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
              decoration: BoxDecoration(
                borderRadius: radius,
                color: bg,
                border: Border.all(
                  color: borderColor,
                  width: widget.selected ? 1.3 : 1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    widget.icon,
                    size: widget.compact ? 16 : 20,
                    color: iconColor,
                  ),
                  SizedBox(width: widget.compact ? 4 : Gap.sm),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        style: TextStyle(
                          color: fg,
                          fontSize: widget.compact ? 12.5 : 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
