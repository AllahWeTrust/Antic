import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
import '../../../application/server/host_panel_sync_controller.dart';
import '../../../application/server/workspace_bundle_service.dart';
import '../../../application/server/workspace_sync_service.dart';
import '../../../application/workspace/workspace_list_controller.dart';
import '../../../application/workspace/workspace_service.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/hover_particles.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/remote_workspace_gateway.dart';
import '../../../domain/workspace/server_address.dart';
import '../../../domain/workspace/workspace.dart';
import '../../auth/web_auth_gate.dart';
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

      // Use out-of-process Windows folder picker via nativeFilePickerProvider
      // so Win32 modal dialogs never freeze Flutter's main UI thread.
      _closeOverlay();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final path = await ref.read(nativeFilePickerProvider).pickDirectory();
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

  Future<void> _openImportBundleDialog() async {
    _closeOverlay();
    final ws = await showDialog<Workspace>(
      context: context,
      barrierColor: AnticColors.barrier,
      builder: (_) => const _ImportWorkspaceBundleDialog(),
    );
    if (ws != null && mounted) {
      await ref.read(workspaceListControllerProvider.notifier).refresh();
      if (mounted) _open(ws);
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
      final auth = ref.read(webAuthSessionProvider);
      final hostSync = ref.read(hostPanelSyncProvider);
      if (kIsWeb && auth.serverBacked && hostSync.isHostOriginWorkspace(ws)) {
        await hostSync.deleteHostWorkspace(
          ws.id,
          deleteLocalFiles: choice.deleteLocalFiles,
        );
      } else {
        await service.delete(ws.id, deleteLocalFiles: choice.deleteLocalFiles);
      }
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
      final auth = ref.read(webAuthSessionProvider);
      final hostSync = ref.read(hostPanelSyncProvider);
      for (final ws in workspaces) {
        final removeDisk =
            deleteLocalFiles &&
            ws.deployment == DeploymentType.local &&
            !ws.isDemo;
        if (kIsWeb && auth.serverBacked && hostSync.isHostOriginWorkspace(ws)) {
          await hostSync.deleteHostWorkspace(
            ws.id,
            deleteLocalFiles: removeDisk,
          );
        } else {
          await service.delete(ws.id, deleteLocalFiles: removeDisk);
        }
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
                onImportBundle: _openImportBundleDialog,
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
    required this.onImportBundle,
  });

  final WorkspaceActionForm? activeForm;
  final bool compact;
  final bool supportsOpenFolder;
  final ValueChanged<WorkspaceActionForm> onSelect;
  final VoidCallback onOpenFolder;
  final VoidCallback onImportBundle;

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
        SizedBox(width: gap),
        Expanded(
          child: _ActionTab(
            key: const ValueKey('action-import-bundle'),
            icon: Icons.file_upload_outlined,
            label: compact ? 'Import' : 'Import Workspace',
            semanticLabel: 'Import Workspace',
            selected: false,
            emphasized: false,
            compact: compact,
            onTap: onImportBundle,
          ),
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

/// Server/Container Folder Browser dialog for Web deployments (Vercel / Server
/// Panel): lets users connect to any running `antic-server` (Docker container,
/// VPS, or exposed local PC), browse its real filesystem directories via
/// `GET /api/v1/fs/dirs`, and open any folder as a synced workspace.
class _ServerFolderBrowserDialog extends ConsumerStatefulWidget {
  const _ServerFolderBrowserDialog();

  @override
  ConsumerState<_ServerFolderBrowserDialog> createState() =>
      _ServerFolderBrowserDialogState();
}

class _ServerFolderBrowserDialogState
    extends ConsumerState<_ServerFolderBrowserDialog> {
  final _serverCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  bool _obscureToken = true;
  bool _loading = false;
  bool _opening = false;
  String? _error;
  String _currentPath = '';
  String? _parentPath;
  List<({String name, String path})> _dirs = const [];

  @override
  void initState() {
    super.initState();
    if (kIsWeb && !Uri.base.host.endsWith('.vercel.app')) {
      _serverCtrl.text = Uri.base.origin;
      Future.microtask(() => _browse());
    }
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _browse({String path = ''}) async {
    final raw = _serverCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = 'Enter your ANTIC server or tunnel URL.');
      return;
    }
    Uri originUri;
    try {
      originUri = parseServerAddress(raw);
    } catch (e) {
      setState(() => _error = e.toString());
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = _tokenCtrl.text.trim();
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 10),
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      final res = await dio.get<dynamic>(
        '${originUri.origin}/api/v1/fs/dirs',
        queryParameters: {if (path.isNotEmpty) 'path': path},
        options: Options(
          headers: {
            'Accept': 'application/json',
            if (token.isNotEmpty) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (res.statusCode == 401 || res.statusCode == 403) {
        setState(() {
          _error = 'Authentication failed (${res.statusCode}). Check your Access Token.';
          _loading = false;
        });
        return;
      }
      if (res.statusCode != 200 || res.data is! Map) {
        final msg = (res.data is Map)
            ? (res.data['error']?.toString() ?? 'Failed to list directories.')
            : 'Server returned HTTP ${res.statusCode}.';
        setState(() {
          _error = msg;
          _loading = false;
        });
        return;
      }
      final data = res.data as Map;
      final rawDirs = data['directories'] is List ? data['directories'] as List : const [];
      setState(() {
        _currentPath = data['currentPath']?.toString() ?? path;
        _parentPath = data['parentPath']?.toString();
        _dirs = [
          for (final d in rawDirs.whereType<Map>())
            (
              name: d['name']?.toString() ?? '',
              path: d['path']?.toString() ?? '',
            ),
        ];
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Could not reach server (${originUri.origin}).';
        _loading = false;
      });
    }
  }

  Future<void> _openCurrentFolder() async {
    if (_opening || _currentPath.isEmpty) return;
    final originUri = parseServerAddress(_serverCtrl.text.trim());
    final token = _tokenCtrl.text.trim();
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 10),
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      final res = await dio.post<dynamic>(
        '${originUri.origin}/api/v1/workspaces/from-folder',
        data: {'path': _currentPath},
        options: Options(
          headers: {
            'Accept': 'application/json',
            if (token.isNotEmpty) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if ((res.statusCode == 200 || res.statusCode == 201) &&
          res.data is Map &&
          (res.data as Map)['workspace'] is Map) {
        final w = (res.data as Map)['workspace'] as Map;
        final info = RemoteWorkspaceInfo(
          id: w['id']?.toString() ?? '',
          name: w['name']?.toString() ?? 'Workspace',
          description: w['description']?.toString(),
          endpoint: originUri,
          apiVersion: 1,
        );
        final ws = await ref
            .read(workspaceServiceProvider)
            .connectSelectedWorkspace(info);
        if (token.isNotEmpty) {
          final prefs = ref.read(appPrefsStoreProvider);
          await prefs.write('remote_token_ws_${ws.id}', token);
          await prefs.write('remote_token_${originUri.origin}', token);
        }
        if (mounted) Navigator.of(context).pop(ws);
      } else {
        final msg = (res.data is Map)
            ? (res.data['error']?.toString() ?? 'Could not open folder.')
            : 'Server returned HTTP ${res.statusCode}.';
        setState(() {
          _error = msg;
          _opening = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Failed to open server folder: $e';
        _opening = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AnticColors.surface,
      title: const Text('Open Workspace from Server / Container Folder'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Browse folders inside your ANTIC server, Docker container, or exposed local PC.',
              style: TextStyle(fontSize: 12, color: AnticColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _serverCtrl,
              decoration: const InputDecoration(
                labelText: 'Server / Tunnel URL',
                hintText: 'https://your-server-or-tunnel.trycloudflare.com',
              ),
              onSubmitted: (_) => _browse(),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tokenCtrl,
                    obscureText: _obscureToken,
                    decoration: InputDecoration(
                      labelText: 'Access Token',
                      hintText: 'Bearer token from Desktop / Server',
                      suffixIcon: IconButton(
                        tooltip: _obscureToken
                            ? 'Show access token'
                            : 'Hide access token',
                        icon: Icon(
                          _obscureToken
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                        onPressed: () =>
                            setState(() => _obscureToken = !_obscureToken),
                      ),
                    ),
                    onSubmitted: (_) => _browse(),
                  ),
                ),
                const SizedBox(width: 8),
                AnticButton(
                  label: 'Browse',
                  icon: Icons.folder_open_rounded,
                  busy: _loading,
                  onPressed: () => _browse(),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(fontSize: 12, color: AnticColors.danger),
              ),
            ],
            if (_currentPath.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (_parentPath != null)
                    IconButton(
                      tooltip: 'Up one folder',
                      icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      onPressed: _loading
                          ? null
                          : () => _browse(path: _parentPath!),
                    ),
                  Expanded(
                    child: Text(
                      _currentPath,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        color: AnticColors.emerald,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                constraints: const BoxConstraints(maxHeight: 200),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: _dirs.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'No subdirectories here. You can open this folder directly.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AnticColors.textMuted,
                          ),
                        ),
                      )
                    : SizedBox(
                        height: (_dirs.length * 44.0).clamp(48.0, 260.0),
                        child: AnticInfiniteScrollList(
                          pageSize: 25,
                          cacheExtent: 160,
                          itemCount: _dirs.length,
                          itemBuilder: (ctx, i) {
                            final d = _dirs[i];
                            return ListTile(
                              dense: true,
                              leading: Icon(
                                Icons.folder_outlined,
                                size: 18,
                                color: AnticColors.emerald,
                              ),
                              title: Text(
                                d.name,
                                style: const TextStyle(fontSize: 13),
                              ),
                              onTap: () => _browse(path: d.path),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        AnticButton(
          label: 'Open This Folder',
          icon: Icons.check_rounded,
          busy: _opening,
          onPressed: _currentPath.isEmpty ? null : _openCurrentFolder,
        ),
      ],
    );
  }
}

/// Dialog for importing a portable `.antic.json` workspace bundle into either:
/// - The connected ANTIC Host Server (`POST /api/v1/workspaces/import`) on Web
/// - A new local workspace on Desktop (`WorkspaceService.create` + `importSnapshot`)
class _ImportWorkspaceBundleDialog extends ConsumerStatefulWidget {
  const _ImportWorkspaceBundleDialog();

  @override
  ConsumerState<_ImportWorkspaceBundleDialog> createState() =>
      _ImportWorkspaceBundleDialogState();
}

class _ImportWorkspaceBundleDialogState
    extends ConsumerState<_ImportWorkspaceBundleDialog> {
  final _nameCtrl = TextEditingController();
  final _rawCtrl = TextEditingController();
  ParsedWorkspaceBundle? _parsed;
  String? _fileName;
  String? _error;
  bool _importing = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _rawCtrl.dispose();
    super.dispose();
  }

  void _parseRaw(String raw, {String? fileName}) {
    if (raw.trim().isEmpty) {
      setState(() {
        _parsed = null;
        _error = null;
      });
      return;
    }
    try {
      final parsed = WorkspaceBundleHelper.parseBundle(raw);
      setState(() {
        _parsed = parsed;
        _fileName = fileName ?? _fileName;
        if (_nameCtrl.text.trim().isEmpty || fileName != null) {
          _nameCtrl.text = parsed.name;
        }
        _error = null;
      });
    } catch (e) {
      setState(() {
        _parsed = null;
        _error = e.toString().replaceFirst('FormatException: ', '');
      });
    }
  }

  Future<void> _pickFile() async {
    try {
      final files = await ref
          .read(nativeFilePickerProvider)
          .pickFiles(allowMultiple: false, allowedExtensions: ['json']);
      if (files.isEmpty || !mounted) return;
      final f = files.first;
      String? content;
      if (f.bytes != null) {
        content = utf8.decode(f.bytes!, allowMalformed: true);
      } else if (!kIsWeb && f.path.isNotEmpty) {
        content = await File(f.path).readAsString();
      }
      if (content == null || !mounted) return;
      _rawCtrl.text = content;
      _parseRaw(content, fileName: f.name);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _import() async {
    final parsed = _parsed;
    if (parsed == null || _importing) return;
    final targetName = _nameCtrl.text.trim().isEmpty
        ? parsed.name
        : _nameCtrl.text.trim();
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      final auth = ref.read(webAuthSessionProvider);
      if (kIsWeb && auth.serverBacked) {
        final origin = Uri.base.origin;
        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 30),
            validateStatus: (s) => s != null && s < 600,
          ),
        );
        final res = await dio.post<dynamic>(
          '$origin/api/v1/workspaces/import',
          data: {
            ...WorkspaceBundleHelper.buildBundle(
              name: targetName,
              description: parsed.description,
              snapshot: parsed.snapshot,
              filesBase64: parsed.filesBase64,
            ),
            'name': targetName,
          },
          options: Options(headers: {'Accept': 'application/json'}),
        );
        if ((res.statusCode == 200 || res.statusCode == 201) &&
            res.data is Map &&
            (res.data as Map)['workspace'] is Map) {
          final w = (res.data as Map)['workspace'] as Map;
          final info = RemoteWorkspaceInfo(
            id: w['id']?.toString() ?? '',
            name: w['name']?.toString() ?? targetName,
            description: w['description']?.toString(),
            endpoint: Uri.parse(origin),
            apiVersion: 1,
          );
          final ws = await ref
              .read(workspaceServiceProvider)
              .connectSelectedWorkspace(info);
          if (mounted) Navigator.of(context).pop(ws);
          return;
        }
        final err = (res.data is Map)
            ? (res.data['error']?.toString() ?? 'Import failed.')
            : 'Server returned HTTP ${res.statusCode}.';
        setState(() {
          _error = err;
          _importing = false;
        });
        return;
      }

      // Desktop Local OR Static Web local DB import
      final ws = await ref.read(workspaceServiceProvider).create(
            CreateWorkspaceRequest(
              name: targetName,
              deployment: DeploymentType.local,
              description: parsed.description,
            ),
          );
      final rewritten = WorkspaceBundleHelper.rewriteSnapshotWorkspaceId(
        parsed.snapshot,
        ws.id,
        newWorkspaceName: ws.name,
        newWorkspaceDescription: ws.description,
      );
      final sync = WorkspaceSyncService(
        agentRepo: ref.read(agentRepositoryProvider),
        modelRepo: ref.read(modelRepositoryProvider),
        prefsStore: ref.read(appPrefsStoreProvider),
        speechRepo: ref.read(speechRepositoryProvider),
        workspaceRepo: ref.read(workspaceRepositoryProvider),
        usageRepo: ref.read(usageRepositoryProvider),
      );
      await sync.importSnapshot(ws.id, rewritten);
      if (mounted) Navigator.of(context).pop(ws);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _importing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(webAuthSessionProvider);
    return AlertDialog(
      backgroundColor: AnticColors.surface,
      title: const Text('Import Workspace Bundle (.antic.json)'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                kIsWeb && auth.serverBacked
                    ? 'Upload an exported .antic.json bundle from your computer to import a full workspace onto this server.'
                    : 'Select an exported .antic.json workspace bundle to import agents, chats, triggers, models, and settings.',
                style: TextStyle(fontSize: 12, color: AnticColors.textSecondary),
              ),
              const SizedBox(height: Gap.md),
              Row(
                children: [
                  AnticButton(
                    key: const ValueKey('import-bundle-pick-file'),
                    label: 'Choose .antic.json File',
                    icon: Icons.folder_open_rounded,
                    variant: AnticButtonVariant.outline,
                    onPressed: _importing ? null : _pickFile,
                  ),
                  if (_fileName != null) ...[
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Text(
                        _fileName!,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AnticColors.emerald,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: Gap.sm),
              TextField(
                key: const ValueKey('import-bundle-json-input'),
                controller: _rawCtrl,
                maxLines: 4,
                onChanged: (v) => _parseRaw(v),
                decoration: const InputDecoration(
                  labelText: 'Or paste workspace bundle JSON',
                  hintText: '{"format": "antic.workspace.bundle", ...}',
                ),
              ),
              if (_parsed != null) ...[
                const SizedBox(height: Gap.md),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AnticColors.emerald.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(AnticRadii.control),
                    border: Border.all(
                      color: AnticColors.emerald.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    'Ready to import: ${_parsed!.agentCount} agents · '
                    '${_parsed!.modelCount} models · ${_parsed!.chatCount} chats',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.emerald,
                    ),
                  ),
                ),
                const SizedBox(height: Gap.sm),
                TextField(
                  key: const ValueKey('import-bundle-name-input'),
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Imported Workspace Name',
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: Gap.sm),
                InlineMessage.error(_error!),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _importing ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        AnticButton(
          key: const ValueKey('import-bundle-submit'),
          label: 'Import Workspace',
          icon: Icons.file_upload_outlined,
          busy: _importing,
          onPressed: _parsed == null || _importing ? null : _import,
        ),
      ],
    );
  }
}
