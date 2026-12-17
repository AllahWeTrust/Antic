import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import 'rich_message_renderer.dart';

/// Lightweight view-model for a queued follow-up message shared between
/// Model Playground and Agent Chat (DRY).
class AnticQueuedChatItem {
  const AnticQueuedChatItem({
    required this.id,
    required this.prompt,
    this.attachmentCount = 0,
  });

  final String id;
  final String prompt;
  final int attachmentCount;
}

/// Shared Antigravity-style **Queued Messages** panel used by both Model Chat
/// and Agent Chat. Supports collapsing, drag-and-drop reordering, steering
/// (`->`), inline editing, and deletion.
class AnticQueuedMessagesPanel extends StatelessWidget {
  const AnticQueuedMessagesPanel({
    super.key,
    required this.items,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onReorder,
    required this.onSteer,
    required this.onEdit,
    required this.onDelete,
    this.subtitle = 'Sends after current response finishes',
  });

  final List<AnticQueuedChatItem> items;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final void Function(int oldIndex, int newIndex) onReorder;
  final ValueChanged<String> onSteer;
  final ValueChanged<AnticQueuedChatItem> onEdit;
  final ValueChanged<String> onDelete;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Container(
      key: const ValueKey('antic-queued-messages-panel'),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AnticColors.emeraldLine),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            onTap: onToggleExpanded,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  Text(
                    'Queued Messages',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AnticColors.emerald.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${items.length}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_up_rounded,
                    size: 16,
                    color: AnticColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Divider(height: 1, color: AnticColors.hairline),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: items.length,
                onReorderItem: onReorder,
                itemBuilder: (ctx, i) {
                  final item = items[i];
                  return Container(
                    key: ValueKey('queued-msg-${item.id}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      border: i == items.length - 1
                          ? null
                          : Border(
                              bottom: BorderSide(
                                color: AnticColors.hairline.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                            ),
                    ),
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: i,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.grab,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Icon(
                                Icons.drag_indicator_rounded,
                                size: 15,
                                color: AnticColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            item.prompt.isNotEmpty
                                ? item.prompt
                                : '[${item.attachmentCount} attachment(s)]',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: AnticColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Tooltip(
                          message: 'Steer now (run this next)',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(5),
                            onTap: () => onSteer(item.id),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.arrow_forward_rounded,
                                size: 14,
                                color: AnticColors.emerald,
                              ),
                            ),
                          ),
                        ),
                        Tooltip(
                          message: 'Edit queued message',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(5),
                            onTap: () => onEdit(item),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.edit_outlined,
                                size: 14,
                                color: AnticColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                        Tooltip(
                          message: 'Remove from queue',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(5),
                            onTap: () => onDelete(item.id),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.delete_outline_rounded,
                                size: 14,
                                color: AnticColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shared DRY renderer for an assistant message's Thinking trace + Rich Markdown
/// body (tables, code blocks, callouts, antic-cards, antic-charts).
/// Used identically across Model Playground, Unified Agent Panel Chat, and
/// Floating Agent Chat Windows.
class AnticAssistantReplyBody extends StatelessWidget {
  const AnticAssistantReplyBody({
    super.key,
    required this.content,
    this.explicitThinking = '',
    this.isThinkingLive = false,
  });

  final String content;
  final String explicitThinking;
  final bool isThinkingLive;

  @override
  Widget build(BuildContext context) {
    final split = splitThinkTags(content);
    final thinking = explicitThinking.trim().isNotEmpty
        ? explicitThinking.trim()
        : split.thinking;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (thinking.isNotEmpty) ...[
          AnticThinkingAccordion(
            thinkingText: thinking,
            isStreaming: isThinkingLive,
          ),
          const SizedBox(height: 6),
        ],
        if (split.body.isNotEmpty) RichMessageRenderer(content: split.body),
      ],
    );
  }
}
