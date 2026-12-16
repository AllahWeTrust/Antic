import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/relative_time.dart';
import '../../../core/widgets/deployment_style.dart';
import '../../../core/widgets/hover_particles.dart';
import '../../../domain/workspace/workspace.dart';

/// One row of the virtualized workspace list. Fixed height per layout so the
/// list can use `itemExtent` (O(1) layout, no measuring of off-screen rows).
class WorkspaceTile extends StatelessWidget {
  const WorkspaceTile({
    super.key,
    required this.workspace,
    required this.highlighted,
    required this.compact,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
    required this.onHighlight,
    this.selectionMode = false,
    this.selected = false,
    this.onToggleSelect,
    this.now,
  });

  final Workspace workspace;
  final bool highlighted;
  final bool compact;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<bool> onHighlight;
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onToggleSelect;
  final DateTime? now;

  static const double _gap = 6;

  /// Row extent including the gap below the card.
  static double extentFor({required bool compact, required double textScale}) =>
      ((compact ? 72.0 : 54.0) * textScale.clamp(1.0, 1.6)) + _gap;

  @override
  Widget build(BuildContext context) {
    final ws = workspace;
    final lastUsed = relativeTime(ws.lastUsedAt, now: now);

    return Padding(
      padding: const EdgeInsets.only(bottom: _gap),
      child: Semantics(
        button: true,
        selected: highlighted,
        label:
            '${ws.name}, ${ws.deployment.label} workspace${ws.isDemo ? ', demo' : ''}, '
            '${ws.location}, ${ws.status.label}, last used $lastUsed',
        hint: 'Open workspace',
        excludeSemantics: true,
        child: HoverParticles(
          borderRadius: BorderRadius.circular(AnticRadii.control + 2),
          onHoverChanged: onHighlight,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: ValueKey('workspace-tile-${ws.id}'),
              onTap: selectionMode ? onToggleSelect : onOpen,
              onFocusChange: (f) {
                if (f) onHighlight(true);
              },
              borderRadius: BorderRadius.circular(AnticRadii.control + 2),
              child: AnimatedContainer(
                duration: AnticMotion.fast,
                curve: AnticMotion.curve,
                padding: EdgeInsets.symmetric(horizontal: compact ? Gap.sm : Gap.md),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AnticRadii.control + 2),
                  color: highlighted
                      ? AnticColors.gold.withValues(alpha: 0.13)
                      : AnticColors.canvasBlack.withValues(alpha: 0.55),
                  border: Border.all(
                    color: highlighted ? AnticColors.gold : AnticColors.hairline,
                    width: highlighted ? 1.2 : 1,
                  ),
                ),
                child: compact ? _compact(lastUsed) : _regular(lastUsed),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _regular(String lastUsed) {
    final ws = workspace;
    return Row(
      children: [
        if (selectionMode) ...[
          Checkbox(
            key: ValueKey('workspace-select-${ws.id}'),
            value: selected,
            onChanged: (_) => onToggleSelect?.call(),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: Gap.xs),
        ],
        _Avatar(ws, highlighted: highlighted),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Title(ws),
              const SizedBox(height: 2),
              _Subtitle('${ws.deployment.label}  ·  ${ws.location}', ws),
            ],
          ),
        ),
        const SizedBox(width: Gap.md),
        DeploymentBadge(ws.deployment),
        const SizedBox(width: Gap.lg),
        SizedBox(
          width: 118,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ConnectionIndicator(ws.status),
              const SizedBox(height: 3),
              Text(
                'Last used $lastUsed',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AnticColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: Gap.sm),
        _TileActions(
          workspaceId: ws.id,
          highlighted: highlighted,
          onEdit: onEdit,
          onDelete: onDelete,
        ),
        const SizedBox(width: Gap.xs),
        _Chevron(highlighted: highlighted),
      ],
    );
  }

  Widget _compact(String lastUsed) {
    final ws = workspace;
    return Row(
      children: [
        if (selectionMode) ...[
          Checkbox(
            key: ValueKey('workspace-select-${ws.id}'),
            value: selected,
            onChanged: (_) => onToggleSelect?.call(),
            visualDensity: VisualDensity.compact,
          ),
        ],
        _Avatar(ws, highlighted: highlighted),
        const SizedBox(width: Gap.sm),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Title(ws),
              const SizedBox(height: 2),
              _Subtitle(ws.location, ws),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(ws.deployment.icon, size: 12, color: ws.deployment.accent),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      '${ws.deployment.label} · ${ws.status.label} · $lastUsed',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 2),
        SizedBox(
          width: 28,
          height: 28,
          child: PopupMenuButton<String>(
            key: ValueKey('workspace-menu-${ws.id}'),
            tooltip: 'Workspace actions',
            padding: EdgeInsets.zero,
            color: AnticColors.obsidian,
            icon: Icon(
              Icons.more_vert_rounded,
              size: 18,
              color: AnticColors.textSecondary,
            ),
          onSelected: (v) {
            if (v == 'edit') onEdit();
            if (v == 'delete') onDelete();
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'edit',
              child: Row(
                children: [
                  Icon(Icons.edit_outlined, size: 16, color: AnticColors.marble),
                  const SizedBox(width: Gap.sm),
                  const Text('Edit'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: AnticColors.danger,
                  ),
                  const SizedBox(width: Gap.sm),
                  Text('Delete', style: TextStyle(color: AnticColors.danger)),
                ],
              ),
            ),
          ],
        ),
        ),
        _Chevron(highlighted: highlighted),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.ws, {required this.highlighted});

  final Workspace ws;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AnticColors.gold.withValues(alpha: highlighted ? 0.14 : 0.07),
        border: Border.all(color: AnticColors.gold.withValues(alpha: 0.25)),
      ),
      child: Icon(ws.deployment.avatarIcon, size: 18, color: AnticColors.gold),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.ws);

  final Workspace ws;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: Text(
            ws.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
        ),
        if (ws.isDemo) ...[
          const SizedBox(width: Gap.sm),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: AnticColors.hairline),
            ),
            child: Text(
              'DEMO',
              style: TextStyle(
                fontSize: 9.5,
                letterSpacing: 0.8,
                color: AnticColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Subtitle extends StatelessWidget {
  const _Subtitle(this.text, this.ws);

  final String text;
  final Workspace ws;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: ws.location,
      waitDuration: const Duration(milliseconds: 800),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: AnticColors.textSecondary),
      ),
    );
  }
}

class _TileActions extends StatelessWidget {
  const _TileActions({
    required this.workspaceId,
    required this.highlighted,
    required this.onEdit,
    required this.onDelete,
  });

  final String workspaceId;
  final bool highlighted;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final baseColor =
        highlighted ? AnticColors.textSecondary : AnticColors.textMuted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: 'Edit workspace',
          child: IconButton(
            key: ValueKey('workspace-edit-$workspaceId'),
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 16),
            color: baseColor,
            hoverColor: AnticColors.gold.withValues(alpha: 0.14),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
          ),
        ),
        Tooltip(
          message: 'Delete workspace',
          child: IconButton(
            key: ValueKey('workspace-delete-$workspaceId'),
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded, size: 16),
            color: baseColor,
            hoverColor: AnticColors.danger.withValues(alpha: 0.16),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron({required this.highlighted});

  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return AnimatedSlide(
      duration: AnticMotion.fast,
      offset: Offset(highlighted ? 0.12 : 0, 0),
      child: Icon(
        Icons.arrow_forward_rounded,
        size: 18,
        color: highlighted ? AnticColors.gold : AnticColors.textSecondary,
      ),
    );
  }
}
