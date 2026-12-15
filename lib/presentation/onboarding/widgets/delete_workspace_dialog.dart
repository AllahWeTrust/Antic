import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/workspace.dart';

class DeleteWorkspaceChoice {
  const DeleteWorkspaceChoice({required this.deleteLocalFiles});

  final bool deleteLocalFiles;
}

/// Shows a confirmation dialog before deleting a workspace.
///
/// Returns `null` if the user cancels.
Future<DeleteWorkspaceChoice?> showDeleteWorkspaceDialog(
  BuildContext context, {
  required Workspace workspace,
  required bool supportsLocalFiles,
}) => showDialog<DeleteWorkspaceChoice>(
  context: context,
  barrierColor: AnticColors.barrier,
  builder: (_) => _DeleteWorkspaceDialog(
    workspace: workspace,
    canDeleteFolder:
        supportsLocalFiles &&
        workspace.deployment == DeploymentType.local &&
        !workspace.isDemo,
  ),
);

class _DeleteWorkspaceDialog extends StatefulWidget {
  const _DeleteWorkspaceDialog({
    required this.workspace,
    required this.canDeleteFolder,
  });

  final Workspace workspace;
  final bool canDeleteFolder;

  @override
  State<_DeleteWorkspaceDialog> createState() => _DeleteWorkspaceDialogState();
}

class _DeleteWorkspaceDialogState extends State<_DeleteWorkspaceDialog> {
  bool _deleteFiles = false;

  @override
  Widget build(BuildContext context) {
    final ws = widget.workspace;
    return Dialog(
      backgroundColor: AnticColors.obsidian,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AnticRadii.panel),
        side: BorderSide(color: AnticColors.danger.withValues(alpha: 0.55)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.delete_outline_rounded,
                    color: AnticColors.danger,
                    size: 22,
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Text(
                      'Delete “${ws.name}”?',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.marble,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.md),
              Text(
                ws.isRemote
                    ? 'This removes the workspace from ANTIC on this device. '
                          'The remote server data will not be touched.'
                    : 'This removes the workspace from your ANTIC list.',
                style: TextStyle(
                  fontSize: 13.5,
                  color: AnticColors.textSecondary,
                  height: 1.4,
                ),
              ),
              if (widget.canDeleteFolder) ...[
                const SizedBox(height: Gap.md),
                InkWell(
                  onTap: () => setState(() => _deleteFiles = !_deleteFiles),
                  borderRadius: BorderRadius.circular(AnticRadii.control),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Gap.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: Checkbox(
                            key: const ValueKey('delete-local-files'),
                            value: _deleteFiles,
                            activeColor: AnticColors.danger,
                            checkColor: AnticColors.obsidian,
                            side: BorderSide(
                              color: AnticColors.textSecondary,
                            ),
                            onChanged: (v) =>
                                setState(() => _deleteFiles = v ?? false),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Also delete workspace folder on disk',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AnticColors.marble,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                ws.location,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AnticColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: Gap.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AnticButton(
                    key: const ValueKey('delete-cancel'),
                    label: 'Cancel',
                    variant: AnticButtonVariant.ghost,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: Gap.sm),
                  _DangerButton(
                    key: const ValueKey('delete-confirm'),
                    label: 'Delete',
                    onPressed: () => Navigator.of(context).pop(
                      DeleteWorkspaceChoice(deleteLocalFiles: _deleteFiles),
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

class _DangerButton extends StatelessWidget {
  const _DangerButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AnticColors.danger,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AnticRadii.control),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 42),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: AnticColors.obsidian,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
