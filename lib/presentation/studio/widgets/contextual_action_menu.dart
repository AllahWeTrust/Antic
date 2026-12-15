import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';

enum ContextualAgentAction {
  open,
  chat,
  addChild,
  addSibling,
  edit,
  connect,
  duplicate,
  configure,
  delete,
}

/// Floating contextual action toolbar spawned near the selected agent node
/// (never permanently shown on unselected nodes).
///
/// Displays clear titles beside icons with a compact/expanded toggle and
/// automatically clamps inside canvas boundaries with zero overflow.
class ContextualActionMenu extends StatefulWidget {
  const ContextualActionMenu({
    super.key,
    required this.anchor,
    required this.canvasSize,
    required this.canAddSibling,
    required this.onAction,
  });

  /// Screen-space center above the selected node.
  final Offset anchor;
  final Size canvasSize;
  final bool canAddSibling;
  final ValueChanged<ContextualAgentAction> onAction;

  @override
  State<ContextualActionMenu> createState() => _ContextualActionMenuState();
}

class _ContextualActionMenuState extends State<ContextualActionMenu> {
  bool? _userExpanded;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final actions = <(ContextualAgentAction, IconData, String, String, bool)>[
      (
        ContextualAgentAction.chat,
        Icons.chat_bubble_outline_rounded,
        'Chat',
        'Open Chat',
        false,
      ),
      (
        ContextualAgentAction.configure,
        Icons.tune_rounded,
        'Configure',
        'Configure Agent',
        false,
      ),
      (
        ContextualAgentAction.open,
        Icons.open_in_new_rounded,
        'Open',
        'Open Dedicated Agent Workspace',
        false,
      ),
      (
        ContextualAgentAction.addChild,
        Icons.account_tree_outlined,
        'Child',
        'Add Child Agent',
        false,
      ),
      if (widget.canAddSibling)
        (
          ContextualAgentAction.addSibling,
          Icons.add_circle_outline_rounded,
          'Sibling',
          'Add Sibling Agent',
          false,
        ),
      (
        ContextualAgentAction.edit,
        Icons.edit_outlined,
        'Edit',
        'Edit Agent',
        false,
      ),
      (
        ContextualAgentAction.connect,
        Icons.link_rounded,
        'Connect',
        'Connect Agent',
        false,
      ),
      (
        ContextualAgentAction.duplicate,
        Icons.copy_outlined,
        'Copy',
        'Duplicate Agent',
        false,
      ),
      (
        ContextualAgentAction.delete,
        Icons.delete_outline_rounded,
        'Delete',
        'Delete Agent',
        true,
      ),
    ];

    final autoExpanded = widget.canvasSize.width >= 600;
    final showLabels = _userExpanded ?? autoExpanded;
    const pad = 10.0;
    final maxAllowedW = (widget.canvasSize.width - pad * 2).clamp(160.0, 900.0);
    final estWidth = showLabels
        ? (actions.length * 76.0 + 44.0).clamp(160.0, maxAllowedW)
        : (actions.length * 34.0 + 44.0).clamp(160.0, maxAllowedW);
    final estHeight = showLabels && estWidth >= maxAllowedW ? 76.0 : 40.0;

    final left = (widget.anchor.dx - estWidth / 2).clamp(
      pad,
      (widget.canvasSize.width - estWidth - pad).clamp(pad, double.infinity),
    );
    var top = widget.anchor.dy - estHeight - 12;
    if (top < pad) {
      top = (widget.anchor.dy + 26).clamp(
        pad,
        (widget.canvasSize.height - estHeight - pad).clamp(pad, double.infinity),
      );
    }

    return Positioned(
      left: left,
      top: top,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.90, end: 1.0),
        duration: AnticMotion.fast,
        curve: AnticMotion.curve,
        builder: (context, scale, child) => Transform.scale(
          scale: scale,
          child: Opacity(
            opacity: ((scale - 0.90) / 0.10).clamp(0, 1),
            child: child,
          ),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxAllowedW),
          child: Container(
            key: const ValueKey('contextual-action-menu'),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: AnticColors.obsidian.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(showLabels ? 14 : AnticRadii.pill),
              border: Border.all(color: AnticColors.goldLine),
              boxShadow: [
                BoxShadow(
                  color: AnticColors.shadow,
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Wrap(
              spacing: 2,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final (action, icon, shortLabel, tooltip, isDanger)
                    in actions)
                  _CtxActionButton(
                    key: ValueKey('ctx-${action.name}'),
                    icon: icon,
                    label: shortLabel,
                    tooltip: tooltip,
                    showLabel: showLabels,
                    isDanger: isDanger,
                    onTap: () => widget.onAction(action),
                  ),
                Tooltip(
                  message: showLabels ? 'Compact icons' : 'Show action titles',
                  child: InkWell(
                    key: const ValueKey('ctx-toggle-labels'),
                    onTap: () => setState(() => _userExpanded = !showLabels),
                    borderRadius: BorderRadius.circular(AnticRadii.pill),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        showLabels
                            ? Icons.chevron_left_rounded
                            : Icons.chevron_right_rounded,
                        size: 16,
                        color: AnticColors.textSecondary,
                      ),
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

class _CtxActionButton extends StatefulWidget {
  const _CtxActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.showLabel,
    required this.isDanger,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final bool showLabel;
  final bool isDanger;
  final VoidCallback onTap;

  @override
  State<_CtxActionButton> createState() => _CtxActionButtonState();
}

class _CtxActionButtonState extends State<_CtxActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final baseColor = widget.isDanger
        ? AnticColors.danger
        : _hovered
        ? AnticColors.emerald
        : AnticColors.marble;

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          child: AnimatedContainer(
            duration: AnticMotion.fast,
            padding: EdgeInsets.symmetric(
              horizontal: widget.showLabel ? 8 : 7,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AnticRadii.pill),
              color: _hovered
                  ? (widget.isDanger
                      ? AnticColors.danger.withValues(alpha: 0.14)
                      : AnticColors.emerald.withValues(alpha: 0.14))
                  : Colors.transparent,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: 15.5, color: baseColor),
                if (widget.showLabel) ...[
                  const SizedBox(width: 5),
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: baseColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
