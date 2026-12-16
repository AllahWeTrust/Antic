import 'package:material_ui/material_ui.dart';

import '../theme/antic_colors.dart';
import '../theme/antic_theme.dart';

/// Shows a themed confirmation popup before any destructive delete action.
/// Returns `true` only if the user explicitly confirms deletion.
Future<bool> confirmAnticDelete(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: AnticColors.barrier,
    builder: (ctx) => AlertDialog(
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
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AnticColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: TextStyle(
          fontSize: 13,
          color: AnticColors.textSecondary,
          height: 1.45,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          key: const ValueKey('confirm-delete-btn'),
          style: FilledButton.styleFrom(
            backgroundColor: AnticColors.danger,
            foregroundColor: AnticColors.onPrimary,
          ),
          icon: const Icon(Icons.delete_outline_rounded, size: 16),
          label: Text(confirmLabel),
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
  return result == true;
}
