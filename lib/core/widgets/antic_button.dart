import 'package:material_ui/material_ui.dart';

import '../theme/antic_colors.dart';
import '../theme/antic_theme.dart';

enum AnticButtonVariant { primary, outline, ghost }

/// Brand button with a built-in busy state.
class AnticButton extends StatelessWidget {
  const AnticButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AnticButtonVariant.primary,
    this.busy = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AnticButtonVariant variant;
  final bool busy;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final enabled = onPressed != null && !busy;
    final (bg, fg, border) = switch (variant) {
      AnticButtonVariant.primary => (
        AnticColors.emerald,
        AnticColors.onPrimary,
        AnticColors.emerald,
      ),
      AnticButtonVariant.outline => (
        AnticColors.surfaceRaised,
        AnticColors.textPrimary,
        AnticColors.mutedEmerald,
      ),
      AnticButtonVariant.ghost => (
        Colors.transparent,
        AnticColors.textSecondary,
        Colors.transparent,
      ),
    };

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (icon != null)
          Icon(icon, size: 18, color: fg),
        if (busy || icon != null) const SizedBox(width: Gap.sm),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
      ],
    );

    return SelectionContainer.disabled(
      child: Semantics(
        button: true,
        enabled: enabled,
        child: Opacity(
          opacity: enabled || busy ? 1 : 0.45,
          child: Material(
            color: bg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AnticRadii.control),
              side: BorderSide(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onPressed : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _InlineMessageKind { error, success, info }

/// Inline status message (error / success / info).
class InlineMessage extends StatelessWidget {
  const InlineMessage.error(this.message, {super.key})
    : _kind = _InlineMessageKind.error,
      icon = Icons.error_outline_rounded;

  const InlineMessage.success(this.message, {super.key})
    : _kind = _InlineMessageKind.success,
      icon = Icons.check_circle_outline_rounded;

  const InlineMessage.info(this.message, {super.key})
    : _kind = _InlineMessageKind.info,
      icon = Icons.info_outline_rounded;

  final String message;
  final _InlineMessageKind _kind;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final color = switch (_kind) {
      _InlineMessageKind.error => AnticColors.danger,
      _InlineMessageKind.success => AnticColors.patinaBright,
      _InlineMessageKind.info => AnticColors.textSecondary,
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AnticRadii.control),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: color, fontSize: 13, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

