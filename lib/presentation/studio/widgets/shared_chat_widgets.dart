import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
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
/// body (tables, code blocks, callouts, antic-cards, antic-charts, and
/// interactive `antic-action` Flutter cards).
/// Used identically across Model Playground, Unified Agent Panel Chat, and
/// Floating Agent Chat Windows.
class AnticAssistantReplyBody extends StatelessWidget {
  const AnticAssistantReplyBody({
    super.key,
    required this.content,
    this.explicitThinking = '',
    this.isThinkingLive = false,
    this.thinkingStartedAt,
    this.onAction,
  });

  final String content;
  final String explicitThinking;
  final bool isThinkingLive;
  final DateTime? thinkingStartedAt;
  final AnticChatActionCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final split = splitThinkTags(content);
    final thinking = explicitThinking.trim().isNotEmpty
        ? explicitThinking.trim()
        : split.thinking;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (thinking.isNotEmpty || isThinkingLive) ...[
          AnticThinkingAccordion(
            thinkingText: thinking,
            isStreaming: isThinkingLive,
            startedAt: thinkingStartedAt,
          ),
          const SizedBox(height: 6),
        ],
        if (split.body.isNotEmpty)
          RichMessageRenderer(content: split.body, onAction: onAction),
      ],
    );
  }
}

/// Shared DRY assistant message header (`✦ modelName` on the left, Copy / Speak
/// / optional extra actions on the right) used identically in Model Chat and
/// Agent Chat so both views have the exact same visual structure.
class AnticAssistantMessageHeader extends StatelessWidget {
  const AnticAssistantMessageHeader({
    super.key,
    required this.modelLabel,
    required this.onCopy,
    required this.isSpeaking,
    required this.ttsTooltip,
    this.onSpeak,
    required this.onStopSpeaking,
    this.trailingActions = const [],
  });

  final String modelLabel;
  final VoidCallback onCopy;
  final bool isSpeaking;
  final String ttsTooltip;
  final VoidCallback? onSpeak;
  final VoidCallback onStopSpeaking;
  final List<Widget> trailingActions;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Row(
      children: [
        if (modelLabel.isNotEmpty) ...[
          Icon(
            Icons.auto_awesome_rounded,
            size: 12.5,
            color: AnticColors.emerald,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              modelLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AnticColors.emerald,
              ),
            ),
          ),
        ],
        const Spacer(),
        Tooltip(
          message: 'Copy message',
          child: InkWell(
            onTap: onCopy,
            borderRadius: BorderRadius.circular(5),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.copy_rounded,
                size: 14,
                color: AnticColors.textMuted,
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        if (isSpeaking)
          Tooltip(
            message: 'Stop speaking',
            child: InkWell(
              onTap: onStopSpeaking,
              borderRadius: BorderRadius.circular(5),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.stop_rounded,
                  size: 14.5,
                  color: AnticColors.danger,
                ),
              ),
            ),
          )
        else if (onSpeak != null)
          Tooltip(
            message: ttsTooltip,
            child: InkWell(
              onTap: onSpeak,
              borderRadius: BorderRadius.circular(5),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.volume_up_outlined,
                  size: 14.5,
                  color: AnticColors.textMuted,
                ),
              ),
            ),
          )
        else
          Tooltip(
            message: 'Voice output disabled (enable in Voice & Speech)',
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.volume_off_outlined,
                size: 14.5,
                color: AnticColors.textMuted.withValues(alpha: 0.45),
              ),
            ),
          ),
        ...trailingActions,
      ],
    );
  }
}

/// Shared DRY chat composer written ONCE and used identically in both
/// Model Playground and Agent Studio Chat.
///
/// Renders the rounded floating input box (`surfaceRaised`, `hairline` border,
/// 14px radius), optional top slot (attachment errors / chips), borderless
/// multi-line [TextField], bottom-left `+` attach button + customisable
/// [leadingTrigger] (e.g. `[ProviderLogo] modelName  effort ⌄`), and
/// bottom-right mic, circular Stop (`■`), and circular Send/Queue (`→`).
class AnticChatComposer extends StatelessWidget {
  const AnticChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.onSend,
    this.inputKey,
    this.attachKey,
    this.micKey,
    this.stopKey,
    this.sendKey,
    this.queueKey,
    this.enabled = true,
    this.isSending = false,
    this.isTranscribing = false,
    this.isRecording = false,
    this.showAttach = true,
    this.attachTooltip = 'Attach files',
    this.onAttach,
    this.leadingTrigger,
    this.onMicPressed,
    this.onStopPressed,
    this.topSlot,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final VoidCallback? onSend;
  final Key? inputKey;
  final Key? attachKey;
  final Key? micKey;
  final Key? stopKey;
  final Key? sendKey;
  final Key? queueKey;
  final bool enabled;
  final bool isSending;
  final bool isTranscribing;
  final bool isRecording;
  final bool showAttach;
  final String attachTooltip;
  final VoidCallback? onAttach;
  final Widget? leadingTrigger;
  final VoidCallback? onMicPressed;
  final VoidCallback? onStopPressed;
  final Widget? topSlot;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 10, 8),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ?topSlot,
          TextField(
            key: inputKey,
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            onSubmitted: (_) => onSend?.call(),
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 8,
              ),
              hintText: hintText,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (showAttach)
                IconButton(
                  key: attachKey,
                  tooltip: attachTooltip,
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(6),
                  icon: Icon(
                    Icons.add_rounded,
                    size: 19,
                    color: AnticColors.textSecondary,
                  ),
                  onPressed: onAttach,
                ),
              if (showAttach && leadingTrigger != null)
                const SizedBox(width: 4),
              ?leadingTrigger,
              const Spacer(),
              IconButton(
                key: micKey,
                tooltip: isTranscribing
                    ? 'Transcribing speech…'
                    : (isRecording
                          ? 'Stop recording & transcribe'
                          : 'Voice input'),
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.all(6),
                icon: isTranscribing
                    ? SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AnticColors.emerald,
                        ),
                      )
                    : Icon(
                        isRecording
                            ? Icons.stop_circle_rounded
                            : Icons.mic_none_rounded,
                        size: 18,
                        color: isRecording
                            ? AnticColors.danger
                            : AnticColors.textSecondary,
                      ),
                onPressed: onMicPressed,
              ),
              const SizedBox(width: 6),
              if (isSending) ...[
                InkWell(
                  key: stopKey,
                  onTap: onStopPressed,
                  borderRadius: BorderRadius.circular(AnticRadii.pill),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AnticColors.surfaceInput,
                      shape: BoxShape.circle,
                      border: Border.all(color: AnticColors.emeraldLine),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.stop_rounded,
                      size: 16,
                      color: AnticColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Queue message (Enter)',
                  child: InkWell(
                    key: queueKey,
                    onTap: onSend,
                    borderRadius: BorderRadius.circular(AnticRadii.pill),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AnticColors.emerald,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 17,
                        color: AnticColors.onPrimary,
                      ),
                    ),
                  ),
                ),
              ] else
                InkWell(
                  key: sendKey,
                  onTap: onSend,
                  borderRadius: BorderRadius.circular(AnticRadii.pill),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: onSend == null
                          ? AnticColors.hairline
                          : AnticColors.emerald,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 17,
                      color: AnticColors.onPrimary,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Canonical DRY message item rendered identically by [AnticChatConversationView]
/// in both Model Playground and Agent Chat.
class AnticChatMessageItem {
  const AnticChatMessageItem({
    required this.id,
    required this.role, // 'user' | 'assistant' | 'delegator' | 'error'
    required this.content,
    this.modelLabel = '',
    this.explicitThinking = '',
    this.isSpeaking = false,
    this.ttsTooltip = 'Read aloud',
    this.onSpeak,
    this.onStopSpeaking,
    this.trailingActions = const [],
    this.userFooter,
    this.assistantTopWidget,
    this.assistantBottomWidget,
  });

  final String id;
  final String role;
  final String content;
  final String modelLabel;
  final String explicitThinking;
  final bool isSpeaking;
  final String ttsTooltip;
  final VoidCallback? onSpeak;
  final VoidCallback? onStopSpeaking;
  final List<Widget> trailingActions;

  /// Optional extra widget rendered below the user text (e.g. image/file chips).
  final Widget? userFooter;

  /// Optional widget rendered above the assistant markdown body (e.g. Tool Activity card).
  final Widget? assistantTopWidget;

  /// Optional widget rendered below the assistant markdown body (e.g. generated images).
  final Widget? assistantBottomWidget;
}

/// Single unified DRY conversation message container used identically by both
/// **Model Playground** and **Agent Chat**.
///
/// Owns:
/// - Responsive centered column width (`contentMaxW` & 77% human bubble cap)
/// - Keyboard PageUp/PageDown/Home/End scrolling (`AnticKeyboardScrollScope`)
/// - `SelectionArea` + `ListView.builder`
/// - Human bubbles, Error bubbles, Assistant bubbles (`AnticAssistantMessageHeader`
///   + `AnticAssistantReplyBody`), and live Streaming/Thinking bubbles.
class AnticChatConversationView extends StatelessWidget {
  const AnticChatConversationView({
    super.key,
    required this.scrollController,
    required this.messages,
    required this.emptyText,
    this.emptyWidget,
    this.isStreaming = false,
    this.streamingModelLabel = '',
    this.streamingText = '',
    this.streamingThinking = '',
    this.streamingStartedAt,
    this.customStreamingBody,
    this.onAction,
  });

  final ScrollController scrollController;
  final List<AnticChatMessageItem> messages;
  final String emptyText;
  final Widget? emptyWidget;
  final bool isStreaming;
  final String streamingModelLabel;
  final String streamingText;
  final String streamingThinking;
  final DateTime? streamingStartedAt;
  final Widget? customStreamingBody;
  final AnticChatActionCallback? onAction;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final contentMaxW = box.maxWidth >= 900
            ? (box.maxWidth * 0.80).clamp(680.0, 960.0)
            : box.maxWidth;
        final minHumanW = contentMaxW < 220.0 ? contentMaxW : 220.0;
        final maxHumanW = (contentMaxW * 0.77).clamp(minHumanW, contentMaxW);

        if (messages.isEmpty && !isStreaming) {
          if (emptyWidget != null) return emptyWidget!;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: Text(
                emptyText,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AnticColors.textMuted),
              ),
            ),
          );
        }

        return AnticKeyboardScrollScope(
          controller: scrollController,
          builder: (context, ctrl) => SelectionArea(
            child: ListView.builder(
              controller: ctrl,
              padding: const EdgeInsets.symmetric(
                horizontal: Gap.lg,
                vertical: Gap.lg,
              ),
              scrollCacheExtent: const ScrollCacheExtent.pixels(220),
              itemCount: messages.length + (isStreaming ? 1 : 0),
              itemBuilder: (context, i) {
                final Widget item;
                if (i == messages.length && isStreaming) {
                  item = _buildStreamingBubble();
                } else {
                  final m = messages[i];
                  if (m.role == 'user') {
                    item = _buildHumanBubble(m, maxHumanW);
                  } else if (m.role == 'error') {
                    item = _buildErrorBubble(m);
                  } else {
                    item = _buildAssistantBubble(m);
                  }
                }
                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: contentMaxW),
                    child: item,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildHumanBubble(AnticChatMessageItem m, double maxWidth) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: AnticColors.mutedEmerald.withValues(alpha: 0.38),
                  border: Border.all(color: AnticColors.emeraldLine),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (m.content.isNotEmpty)
                      Text(
                        m.content,
                        style: TextStyle(
                          fontSize: 13,
                          color: AnticColors.textPrimary,
                          height: 1.45,
                        ),
                      ),
                    if (m.userFooter != null) ...[
                      if (m.content.isNotEmpty) const SizedBox(height: 6),
                      m.userFooter!,
                    ],
                  ],
                ),
              ),
              if (m.content.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, right: 4),
                  child: Tooltip(
                    message: 'Copy message',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(5),
                      onTap: () =>
                          Clipboard.setData(ClipboardData(text: m.content)),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          Icons.copy_rounded,
                          size: 13,
                          color: AnticColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBubble(AnticChatMessageItem m) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: AnticColors.danger.withValues(alpha: 0.10),
          border: Border.all(color: AnticColors.danger.withValues(alpha: 0.50)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.error_outline_rounded,
                size: 15,
                color: AnticColors.danger,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                m.content,
                style: TextStyle(
                  fontSize: 13,
                  color: AnticColors.danger,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: 'Copy error',
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => Clipboard.setData(ClipboardData(text: m.content)),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.copy_rounded,
                    size: 13.5,
                    color: AnticColors.danger.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssistantBubble(AnticChatMessageItem m) {
    final isDelegator = m.role == 'delegator';
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        width: double.infinity,
        padding: isDelegator
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
            : const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        decoration: isDelegator
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: AnticColors.heritageGold.withValues(alpha: 0.10),
                border: Border.all(
                  color: AnticColors.heritageGold.withValues(alpha: 0.45),
                ),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnticAssistantMessageHeader(
              modelLabel: m.modelLabel,
              onCopy: () {
                final clean = splitThinkTags(m.content).body.trim();
                Clipboard.setData(ClipboardData(text: clean));
              },
              isSpeaking: m.isSpeaking,
              ttsTooltip: m.ttsTooltip,
              onSpeak: m.onSpeak,
              onStopSpeaking: m.onStopSpeaking ?? () {},
              trailingActions: m.trailingActions,
            ),
            if (m.assistantTopWidget != null) ...[
              const SizedBox(height: 8),
              m.assistantTopWidget!,
            ],
            const SizedBox(height: 6),
            AnticAssistantReplyBody(
              content: m.content,
              explicitThinking: m.explicitThinking,
              onAction: onAction,
            ),
            if (m.assistantBottomWidget != null) ...[
              const SizedBox(height: 8),
              m.assistantBottomWidget!,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStreamingBubble() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (streamingModelLabel.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 12.5,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      streamingModelLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ],
                ),
              ),
            if (customStreamingBody != null)
              customStreamingBody!
            else
              AnticAssistantReplyBody(
                content: streamingText,
                explicitThinking: streamingThinking,
                isThinkingLive: splitThinkTags(streamingText).body.trim().isEmpty,
                thinkingStartedAt: streamingStartedAt,
                onAction: onAction,
              ),
          ],
        ),
      ),
    );
  }
}

/// Shared DRY "Copy Chat" button used by both Agent Chat and Model Playground.
class AnticCopyChatButton extends StatefulWidget {
  const AnticCopyChatButton({
    super.key,
    required this.buildTranscript,
    this.enabled = true,
    this.compact = false,
  });

  final String Function() buildTranscript;
  final bool enabled;
  final bool compact;

  @override
  State<AnticCopyChatButton> createState() => _AnticCopyChatButtonState();
}

class _AnticCopyChatButtonState extends State<AnticCopyChatButton> {
  bool _copied = false;

  Future<void> _copy() async {
    final text = widget.buildTranscript().trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Tooltip(
      message: _copied ? 'Copied chat!' : 'Copy full chat',
      child: InkWell(
        key: const ValueKey('antic-copy-chat-btn'),
        onTap: widget.enabled ? _copy : null,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: _copied ? AnticColors.emerald : AnticColors.hairline,
            ),
            color: _copied
                ? AnticColors.emerald.withValues(alpha: 0.14)
                : AnticColors.surfaceRaised,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _copied ? Icons.check_rounded : Icons.copy_all_rounded,
                size: 13,
                color: _copied
                    ? AnticColors.emerald
                    : (widget.enabled
                          ? AnticColors.textSecondary
                          : AnticColors.textMuted),
              ),
              if (!widget.compact) ...[
                const SizedBox(width: 4),
                Text(
                  _copied ? 'Copied' : 'Copy Chat',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: _copied
                        ? AnticColors.emerald
                        : (widget.enabled
                              ? AnticColors.textSecondary
                              : AnticColors.textMuted),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared Antigravity / ChatGPT-style pre-conversation welcome state displayed
/// before any messages are sent (only when at least one model is available).
///
/// Renders the trimmed ANTIC emblem (`assets/brand/antic_mark.png`, without text)
/// plus a greeting tailored to the current time of day, the user's name, and
/// recent conversation context. When [onGenerateGreeting] is provided, asks the
/// active model to generate a fresh 1-line greeting and animates it typing out
/// smoothly (with automatic cancellation if the user starts chatting).
class AnticChatWelcomeView extends StatefulWidget {
  const AnticChatWelcomeView({
    super.key,
    required this.userName,
    this.subjectName,
    this.recentConversationTitles = const [],
    this.cacheKey,
    this.onGenerateGreeting,
    this.now,
  });

  final String userName;
  final String? subjectName;
  final List<String> recentConversationTitles;
  final String? cacheKey;
  final Future<String?> Function(CancelToken cancel)? onGenerateGreeting;
  final DateTime? now;

  @override
  State<AnticChatWelcomeView> createState() => _AnticChatWelcomeViewState();
}

class _AnticChatWelcomeViewState extends State<AnticChatWelcomeView>
    with SingleTickerProviderStateMixin {
  static final Map<String, String> _greetingCache = {};

  CancelToken? _cancel;
  Timer? _typeTimer;
  late final AnimationController _pulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  bool _generating = false;
  String _fullHeadline = '';
  int _visibleChars = 0;

  static bool _isGenericTitle(String t) {
    final low = t.trim().toLowerCase();
    return low.isEmpty ||
        low == 'new chat' ||
        low == 'new model chat' ||
        low == 'new conversation' ||
        low == 'chat';
  }

  String _fallbackHeadline(DateTime dt, String name) {
    final h = dt.hour;
    final hasName = name.isNotEmpty;
    final who = hasName ? ', $name' : '';
    final subj = (widget.subjectName ?? '').trim();
    if (subj.isNotEmpty) {
      if (h >= 5 && h < 12) return 'Good morning$who — $subj is ready.';
      if (h >= 12 && h < 18) return 'Good afternoon$who — $subj is ready.';
      if (h >= 18 && h < 23) return 'Good evening$who — $subj is ready.';
      return 'Working late$who — $subj is ready.';
    }
    if (h >= 5 && h < 12) {
      return 'Good morning$who, what should we build today?';
    }
    if (h >= 12 && h < 18) {
      return 'Good afternoon$who, what\'s on your mind?';
    }
    if (h >= 18 && h < 23) {
      return 'Good evening$who, ready to dive in?';
    }
    return 'Working late$who — what are we tackling?';
  }

  String _buildSubtitle() {
    final recent = widget.recentConversationTitles
        .map((t) => t.trim())
        .where((t) => !_isGenericTitle(t))
        .firstOrNull;
    if (recent != null) {
      final clipped =
          recent.length > 44 ? '${recent.substring(0, 44)}…' : recent;
      return 'Picking up after "$clipped", or starting something new?';
    }
    final subj = (widget.subjectName ?? '').trim();
    if (subj.isNotEmpty) {
      return 'Ask $subj anything or delegate a task below.';
    }
    return 'Switch models anytime — your conversation history stays preserved.';
  }

  String get _effectiveCacheKey {
    final dt = widget.now ?? DateTime.now();
    final bucket = dt.hour ~/ 3;
    return '${widget.cacheKey ?? ''}|${widget.userName.trim()}|${widget.subjectName ?? ''}|$bucket';
  }

  @override
  void initState() {
    super.initState();
    _initGreeting();
  }

  @override
  void didUpdateWidget(covariant AnticChatWelcomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cacheKey != widget.cacheKey ||
        oldWidget.subjectName != widget.subjectName ||
        oldWidget.userName != widget.userName) {
      _cancel?.cancel('Welcome view updated');
      _typeTimer?.cancel();
      _initGreeting();
    }
  }

  void _initGreeting() {
    final dt = widget.now ?? DateTime.now();
    final fallback = _fallbackHeadline(dt, widget.userName.trim());
    final key = _effectiveCacheKey;
    final cached = _greetingCache[key];
    if (cached != null && cached.isNotEmpty) {
      _generating = false;
      _fullHeadline = cached;
      _visibleChars = cached.length;
      return;
    }
    final gen = widget.onGenerateGreeting;
    if (gen == null) {
      _generating = false;
      _startTypewriter(fallback);
      return;
    }
    _generating = true;
    _fullHeadline = '';
    _visibleChars = 0;
    final token = CancelToken();
    _cancel = token;
    unawaited(() async {
      final produced = await gen(token);
      if (!mounted || token.isCancelled) return;
      final finalText =
          (produced != null && produced.trim().isNotEmpty) ? produced.trim() : fallback;
      if (produced != null && produced.trim().isNotEmpty) {
        _greetingCache[key] = finalText;
      }
      setState(() => _generating = false);
      _startTypewriter(finalText);
    }());
  }

  void _startTypewriter(String text) {
    _typeTimer?.cancel();
    _fullHeadline = text;
    _visibleChars = 0;
    if (text.isEmpty) return;
    _typeTimer = Timer.periodic(const Duration(milliseconds: 22), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_visibleChars >= _fullHeadline.length) {
        t.cancel();
        return;
      }
      setState(() => _visibleChars++);
    });
  }

  @override
  void dispose() {
    _cancel?.cancel('Disposed');
    _typeTimer?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final subtitle = _buildSubtitle();
    final shown = _fullHeadline.isEmpty
        ? ''
        : _fullHeadline.substring(0, _visibleChars.clamp(0, _fullHeadline.length));
    final isTyping = !_generating && _visibleChars < _fullHeadline.length;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: Gap.xl, vertical: Gap.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(
                opacity: 0.88,
                child: Image.asset(
                  'assets/brand/antic_mark.png',
                  height: 54,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: 0.715,
                      child: Image.asset(
                        'assets/brand/antic_logo.png',
                        height: 76,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Gap.md),
              if (_generating)
                AnimatedBuilder(
                  animation: _pulseCtrl,
                  builder: (_, _) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (i) {
                      final phase = (_pulseCtrl.value + i * 0.25) % 1.0;
                      final alpha = 0.28 + 0.65 * (1.0 - (phase - 0.5).abs() * 2);
                      return Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AnticColors.emerald.withValues(alpha: alpha),
                        ),
                      );
                    }),
                  ),
                )
              else
                RichText(
                  key: const ValueKey('antic-chat-welcome-headline'),
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.2,
                      color: AnticColors.textPrimary,
                    ),
                    children: [
                      TextSpan(text: shown),
                      if (isTyping)
                        TextSpan(
                          text: '▍',
                          style: TextStyle(
                            color: AnticColors.emerald.withValues(alpha: 0.8),
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: Gap.xs),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AnticColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
