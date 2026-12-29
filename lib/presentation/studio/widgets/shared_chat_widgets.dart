import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/chat/slash_command_expander.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/speech_provider_logo.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/platform/native_file_picker.dart';
import '../../../domain/speech/speech_routing.dart';
import '../../../domain/workspace/workspace.dart';
import 'remote_aware_image.dart';
import 'rich_message_renderer.dart';

/// Opens an Antigravity-style fullscreen zoomable lightbox (`- / 100% / +`)
/// for any image [PlaygroundAttachment] (local file, remote workspace image,
/// or data-URI pasted image).
Future<void> showAnticAttachmentImageLightbox(
  BuildContext context, {
  required PlaygroundAttachment attachment,
  Workspace? workspace,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.84),
    builder: (ctx) => _AnticAttachmentImageLightboxDialog(
      attachment: attachment,
      workspace: workspace,
    ),
  );
}

// Bounded LRU cache for decoded `data:` URI image bytes so `Image.memory`
// keeps a stable Uint8List reference across rebuilds (zero per-token base64
// re-decoding or ImageCache misses).
final Map<String, Uint8List> _decodedDataUriCache = <String, Uint8List>{};
const int _maxDecodedDataUriCacheEntries = 32;

Uint8List? _decodeDataUriCached(String dataUri) {
  final existing = _decodedDataUriCache.remove(dataUri);
  if (existing != null) {
    _decodedDataUriCache[dataUri] = existing;
    return existing;
  }
  final comma = dataUri.indexOf(',');
  if (comma <= 0) return null;
  try {
    final bytes = base64Decode(dataUri.substring(comma + 1));
    _decodedDataUriCache[dataUri] = bytes;
    if (_decodedDataUriCache.length > _maxDecodedDataUriCacheEntries) {
      _decodedDataUriCache.remove(_decodedDataUriCache.keys.first);
    }
    return bytes;
  } catch (_) {
    return null;
  }
}

Widget? _buildAttachmentImageWidget(
  PlaygroundAttachment attachment, {
  Workspace? workspace,
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
}) {
  if (attachment.path.startsWith('data:')) {
    final bytes = _decodeDataUriCached(attachment.path);
    if (bytes != null) {
      return Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => Icon(
          Icons.image_outlined,
          size: 22,
          color: AnticColors.emerald,
        ),
      );
    }
  }
  if (workspace != null &&
      RemoteAwareImage.canDisplay(attachment.path, workspace)) {
    return RemoteAwareImage(
      path: attachment.path,
      workspace: workspace,
      width: width,
      height: height,
      fit: fit,
      fallbackHeight: height ?? 48,
      fallbackIconSize: 20,
    );
  }
  if (!kIsWeb && attachment.path.isNotEmpty) {
    return Image.file(
      File(attachment.path),
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, _, _) => Icon(
        Icons.image_outlined,
        size: 22,
        color: AnticColors.emerald,
      ),
    );
  }
  return null;
}

class _AnticAttachmentImageLightboxDialog extends StatefulWidget {
  const _AnticAttachmentImageLightboxDialog({
    required this.attachment,
    this.workspace,
  });

  final PlaygroundAttachment attachment;
  final Workspace? workspace;

  @override
  State<_AnticAttachmentImageLightboxDialog> createState() =>
      _AnticAttachmentImageLightboxDialogState();
}

class _AnticAttachmentImageLightboxDialogState
    extends State<_AnticAttachmentImageLightboxDialog> {
  final TransformationController _transformCtrl = TransformationController();
  double _zoom = 1.0;

  void _setZoom(double next) {
    final clamped = next.clamp(0.5, 4.0);
    setState(() {
      _zoom = clamped;
      _transformCtrl.value = Matrix4.diagonal3Values(clamped, clamped, 1.0);
    });
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final img = _buildAttachmentImageWidget(
      widget.attachment,
      workspace: widget.workspace,
      fit: BoxFit.contain,
    );

    return Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: const ColoredBox(color: Colors.transparent),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 64, 32, 84),
              child: InteractiveViewer(
                transformationController: _transformCtrl,
                minScale: 0.5,
                maxScale: 4.0,
                onInteractionUpdate: (_) {
                  final s = _transformCtrl.value.getMaxScaleOnAxis();
                  if ((s - _zoom).abs() > 0.02) {
                    setState(() => _zoom = s.clamp(0.5, 4.0));
                  }
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: img ??
                      Container(
                        width: 240,
                        height: 180,
                        color: AnticColors.obsidian,
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.image_outlined,
                          size: 40,
                          color: AnticColors.textMuted,
                        ),
                      ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 16,
            right: 20,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.attachment.name.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AnticColors.obsidian.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AnticColors.hairline),
                    ),
                    child: Text(
                      widget.attachment.name,
                      style: TextStyle(
                        fontSize: 12,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ),
                Tooltip(
                  message: 'Close preview (Esc)',
                  child: InkWell(
                    key: const ValueKey('attachment-lightbox-close'),
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AnticColors.obsidian.withValues(alpha: 0.92),
                        shape: BoxShape.circle,
                        border: Border.all(color: AnticColors.hairline),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 24,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: AnticColors.obsidian.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AnticColors.emeraldLine),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: const ValueKey('attachment-lightbox-zoom-out'),
                      tooltip: 'Zoom out',
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(6),
                      icon: Icon(
                        Icons.remove_rounded,
                        size: 16,
                        color: AnticColors.textPrimary,
                      ),
                      onPressed: () => _setZoom(_zoom - 0.25),
                    ),
                    Tooltip(
                      message: 'Reset to 100%',
                      child: InkWell(
                        key: const ValueKey('attachment-lightbox-zoom-reset'),
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => _setZoom(1.0),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text(
                            '${(_zoom * 100).round()}%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('attachment-lightbox-zoom-in'),
                      tooltip: 'Zoom in',
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(6),
                      icon: Icon(
                        Icons.add_rounded,
                        size: 16,
                        color: AnticColors.textPrimary,
                      ),
                      onPressed: () => _setZoom(_zoom + 0.25),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared DRY Antigravity-style attachment thumbnail / chip used in BOTH
/// Model Playground and Agent Overview Chat composers.
class AnticAttachmentChip extends StatelessWidget {
  const AnticAttachmentChip({
    super.key,
    required this.attachment,
    this.workspace,
    this.onRemove,
    this.roleBadgeLabel,
    this.isRoleUnsupported = false,
  });

  final PlaygroundAttachment attachment;
  final Workspace? workspace;
  final VoidCallback? onRemove;
  final String? roleBadgeLabel;
  final bool isRoleUnsupported;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    if (attachment.kind == PlaygroundAttachmentKind.image) {
      final thumb = _buildAttachmentImageWidget(
        attachment,
        workspace: workspace,
        width: 48,
        height: 48,
        fit: BoxFit.cover,
      );
      final tip = roleBadgeLabel != null
          ? '${attachment.name} (${attachment.formattedSize}) · $roleBadgeLabel — Click to enlarge'
          : '${attachment.name} (${attachment.formattedSize}) — Click to enlarge';
      return Tooltip(
        message: tip,
        child: SizedBox(
          width: 52,
          height: 52,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                bottom: 0,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => showAnticAttachmentImageLightbox(
                      context,
                      attachment: attachment,
                      workspace: workspace,
                    ),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AnticColors.surfaceRaised,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isRoleUnsupported
                              ? AnticColors.warning
                              : AnticColors.emeraldLine,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      child: thumb ??
                          Icon(
                            Icons.image_outlined,
                            size: 20,
                            color: AnticColors.emerald,
                          ),
                    ),
                  ),
                ),
              ),
              if (onRemove != null)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Tooltip(
                    message: 'Remove attachment',
                    child: InkWell(
                      onTap: onRemove,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AnticColors.obsidian,
                          shape: BoxShape.circle,
                          border: Border.all(color: AnticColors.hairline),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.close_rounded,
                          size: 11,
                          color: AnticColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isRoleUnsupported
              ? AnticColors.warning.withValues(alpha: 0.7)
              : AnticColors.hairline,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            attachment.kind == PlaygroundAttachmentKind.audio
                ? Icons.audiotrack_rounded
                : Icons.description_outlined,
            size: 16,
            color: AnticColors.emerald,
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  attachment.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
                Text(
                  roleBadgeLabel != null
                      ? '${attachment.formattedSize} · $roleBadgeLabel'
                      : attachment.formattedSize,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: isRoleUnsupported
                        ? AnticColors.warning
                        : roleBadgeLabel != null
                            ? AnticColors.emerald
                            : AnticColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            Tooltip(
              message: 'Remove attachment',
              child: InkWell(
                onTap: onRemove,
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: AnticColors.textMuted,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shared Antigravity-style floating Thinking Effort menu used identically in
/// Model Playground (hover flyout) and Agent Overview Chat (anchored popover).
class AnticThinkingEffortMenu extends StatelessWidget {
  const AnticThinkingEffortMenu({
    super.key,
    required this.options,
    required this.selectedOption,
    required this.onSelected,
    this.tooltipMessage =
        'Controls how deeply the model reasons before answering.',
    this.itemKeyBuilder,
    this.width = 172,
  });

  final List<String> options;
  final String selectedOption;
  final ValueChanged<String> onSelected;
  final String tooltipMessage;
  final Key Function(String option)? itemKeyBuilder;
  final double width;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Material(
      color: AnticColors.obsidian,
      elevation: 14,
      shadowColor: Colors.black.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        key: const ValueKey('thinking-effort-flyout'),
        width: width,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AnticColors.emeraldLine),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Thinking effort',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: tooltipMessage,
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 13,
                      color: AnticColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            for (final level in options)
              Builder(
                builder: (context) {
                  final isCurrent =
                      selectedOption.toLowerCase() == level.toLowerCase();
                  return InkWell(
                    key: itemKeyBuilder?.call(level) ??
                        ValueKey('effort-option-${level.toLowerCase()}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onSelected(level),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: isCurrent
                            ? AnticColors.mutedEmerald.withValues(alpha: 0.28)
                            : null,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              level,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isCurrent
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                                color: AnticColors.textPrimary,
                              ),
                            ),
                          ),
                          if (isCurrent)
                            Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: AnticColors.emerald,
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Shared DRY Antigravity-style sent-message attachment thumbnails strip used
/// across BOTH Model Playground and Agent Overview Chat. Clicking any image
/// thumbnail opens the fullscreen zoomable lightbox (`- / 100% / +`).
class AnticMessageAttachmentsStrip extends StatelessWidget {
  const AnticMessageAttachmentsStrip({
    super.key,
    required this.attachments,
    this.workspace,
    this.onTapFile,
  });

  final List<PlaygroundAttachment> attachments;
  final Workspace? workspace;
  final ValueChanged<PlaygroundAttachment>? onTapFile;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final a in attachments)
          if (a.kind == PlaygroundAttachmentKind.image)
            _buildImagePreview(context, a)
          else
            ActionChip(
              tooltip: onTapFile != null ? 'Download ${a.name}' : a.name,
              visualDensity: VisualDensity.compact,
              avatar: Icon(
                a.kind == PlaygroundAttachmentKind.audio
                    ? Icons.audiotrack_rounded
                    : (a.mimeType.startsWith('video/')
                          ? Icons.movie_outlined
                          : Icons.attach_file_rounded),
                size: 13,
              ),
              label: Text(a.name, style: const TextStyle(fontSize: 11)),
              onPressed: onTapFile != null ? () => onTapFile!(a) : () {},
            ),
      ],
    );
  }

  Widget _buildImagePreview(BuildContext context, PlaygroundAttachment a) {
    final img = _buildAttachmentImageWidget(
      a,
      workspace: workspace,
      width: 68,
      height: 68,
      fit: BoxFit.cover,
    );
    if (img == null) {
      return Chip(
        visualDensity: VisualDensity.compact,
        avatar: const Icon(Icons.image_outlined, size: 14),
        label: Text(a.name, style: const TextStyle(fontSize: 11)),
      );
    }
    return Tooltip(
      message: '${a.name} — Click to enlarge',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => showAnticAttachmentImageLightbox(
            context,
            attachment: a,
            workspace: workspace,
          ),
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AnticColors.emeraldLine),
            ),
            clipBehavior: Clip.antiAlias,
            child: img,
          ),
        ),
      ),
    );
  }
}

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
                      formatCompactCount(items.length),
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
    this.highlightQuery = '',
    this.onAction,
  });

  final String content;
  final String explicitThinking;
  final bool isThinkingLive;
  final DateTime? thinkingStartedAt;
  final String highlightQuery;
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
            highlightQuery: highlightQuery,
          ),
          const SizedBox(height: 6),
        ],
        if (split.body.isNotEmpty)
          RichMessageRenderer(
            content: split.body,
            highlightQuery: highlightQuery,
            onAction: onAction,
          ),
      ],
    );
  }
}

/// Shared DRY assistant message header (`✦ modelName`) used identically in
/// Model Chat and Agent Chat. Action controls (Copy / Speak / trailing actions)
/// live in [AnticAssistantMessageFooter] at the bottom of the message.
class AnticAssistantMessageHeader extends StatelessWidget {
  const AnticAssistantMessageHeader({
    super.key,
    required this.modelLabel,
  });

  final String modelLabel;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    if (modelLabel.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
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
    );
  }
}

/// Small, unobtrusive optional debug pill showing the actual TTS provider,
/// model, and voice used for playback (Requirements 5 & 10).
class AnticTtsPlaybackDebugTag extends StatelessWidget {
  const AnticTtsPlaybackDebugTag({
    super.key,
    required this.meta,
    this.isActive = false,
  });

  final ActiveTtsPlaybackMeta meta;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final tooltipLines = <String>[
      'TTS Provider: ${meta.providerName}',
      if (meta.modelName.isNotEmpty) 'Model: ${meta.modelName}',
      if (meta.voiceName.isNotEmpty) 'Voice: ${meta.voiceName}',
      if (meta.dialectCode.isNotEmpty)
        'Locale: ${meta.dialectCode}'
      else if (meta.languageCode.isNotEmpty)
        'Language: ${meta.languageCode}',
      if (meta.wasFallback)
        'Fallback triggered${meta.fallbackReason.isNotEmpty ? ': ${meta.fallbackReason}' : ''}',
    ].join('\n');

    return Tooltip(
      message: tooltipLines,
      child: Container(
        key: ValueKey('tts-playback-debug-tag-${meta.messageId}'),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: isActive
              ? AnticColors.emerald.withValues(alpha: 0.10)
              : AnticColors.surfaceInput.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          border: Border.all(
            color: isActive
                ? AnticColors.emerald.withValues(alpha: 0.35)
                : AnticColors.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isActive) ...[
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AnticColors.emerald,
                ),
              ),
              const SizedBox(width: 5),
            ],
            SpeechBrandLogo(brandId: meta.brandId, size: 11),
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Text(
                meta.compactLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: isActive
                      ? AnticColors.textPrimary
                      : AnticColors.textMuted,
                ),
              ),
            ),
            if (meta.wasFallback) ...[
              const SizedBox(width: 4),
              Text(
                'fallback',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.heritageGold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small, unobtrusive optional debug pill showing the actual STT provider,
/// model, detected language, and compute device used for transcription
/// across Workspace Settings, Model Playground Chat, and Agent Overview Chat.
class AnticSttDebugTag extends StatelessWidget {
  const AnticSttDebugTag({
    super.key,
    required this.meta,
    this.isActive = false,
  });

  final ActiveSttTranscriptionMeta meta;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final tooltipLines = <String>[
      'STT Provider: ${meta.providerName}',
      if (meta.modelName.isNotEmpty) 'Model: ${meta.modelName}',
      if (meta.dialectCode.isNotEmpty)
        'Locale: ${meta.dialectCode}'
      else if (meta.languageCode.isNotEmpty)
        'Language: ${meta.languageCode}',
      if (meta.device.isNotEmpty) 'Device: ${meta.device}',
      if (meta.wasAiCorrected) 'Post-transcription AI correction applied',
      if (meta.wasFallback) 'Fallback engine used',
    ].join('\n');

    return Tooltip(
      message: tooltipLines,
      child: Container(
        key: const ValueKey('stt-transcription-debug-tag'),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: isActive
              ? AnticColors.emerald.withValues(alpha: 0.10)
              : AnticColors.surfaceInput.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          border: Border.all(
            color: isActive
                ? AnticColors.emerald.withValues(alpha: 0.35)
                : AnticColors.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isActive) ...[
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AnticColors.emerald,
                ),
              ),
              const SizedBox(width: 5),
            ],
            SpeechBrandLogo(brandId: meta.brandId, size: 11),
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Text(
                meta.compactLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: isActive
                      ? AnticColors.textPrimary
                      : AnticColors.textMuted,
                ),
              ),
            ),
            if (meta.wasFallback) ...[
              const SizedBox(width: 4),
              Text(
                'fallback',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.heritageGold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Instant-feedback copy icon button: flashes an emerald checkmark (`Copied`)
/// for 1.8s on every click so the user always gets clear confirmation.
class _AnticCopyIconButton extends StatefulWidget {
  const _AnticCopyIconButton({
    required this.onCopy,
    this.size = 14,
    this.padding = const EdgeInsets.all(4),
  });

  final VoidCallback onCopy;
  final double size;
  final EdgeInsets padding;

  @override
  State<_AnticCopyIconButton> createState() => _AnticCopyIconButtonState();
}

class _AnticCopyIconButtonState extends State<_AnticCopyIconButton> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  void _handleTap() {
    widget.onCopy();
    _resetTimer?.cancel();
    setState(() => _copied = true);
    _resetTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: _copied ? 'Copied!' : 'Copy message',
      child: InkWell(
        onTap: _handleTap,
        borderRadius: BorderRadius.circular(5),
        child: Padding(
          padding: widget.padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _copied ? Icons.check_rounded : Icons.copy_rounded,
                size: widget.size,
                color: _copied ? AnticColors.emerald : AnticColors.textMuted,
              ),
              if (_copied) ...[
                const SizedBox(width: 3),
                Text(
                  'Copied',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.emerald,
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

/// Shared DRY assistant message footer (`Copy`, `Play / Stop Speak`, and
/// optional trailing actions) placed cleanly at the end of every assistant
/// message across Model Chat and Agent Chat.
class AnticAssistantMessageFooter extends StatelessWidget {
  const AnticAssistantMessageFooter({
    super.key,
    required this.onCopy,
    required this.isSpeaking,
    this.isSynthesizing = false,
    required this.ttsTooltip,
    this.onSpeak,
    required this.onStopSpeaking,
    this.playbackDebugMeta,
    this.trailingActions = const [],
  });

  final VoidCallback onCopy;
  final bool isSpeaking;
  final bool isSynthesizing;
  final String ttsTooltip;
  final VoidCallback? onSpeak;
  final VoidCallback onStopSpeaking;
  final ActiveTtsPlaybackMeta? playbackDebugMeta;
  final List<Widget> trailingActions;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _AnticCopyIconButton(onCopy: onCopy),
        if (isSynthesizing)
          Tooltip(
            message: 'Preparing voice… (click to cancel)',
            child: InkWell(
              onTap: onStopSpeaking,
              borderRadius: BorderRadius.circular(5),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: AnticColors.emerald,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Speaking…',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (isSpeaking)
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
        if (playbackDebugMeta != null)
          AnticTtsPlaybackDebugTag(
            meta: playbackDebugMeta!,
            isActive: isSpeaking,
          ),
        ...trailingActions,
      ],
    );
  }
}

/// Trigger prefix for floating chat autocomplete menus:
/// - `/` — Antigravity workflow actions & Agent Skills
/// - `@` — Live Workspace Mentions (Agents, Models, Knowledge, MCP Servers)
enum AnticChatTriggerKind { slash, mention }

/// Antigravity-style [TextEditingController] that highlights `/skill-slug`,
/// `/action`, and `@mention` tokens live inside the composer without altering
/// string offsets (so cursor movement, selection, IME, and Backspace stay native).
class AnticSlashTextEditingController extends TextEditingController {
  AnticSlashTextEditingController({
    super.text,
    Set<String> skillSlugs = const {},
    Set<String>? commandSlugs,
    Set<String> mentionSlugs = const {},
  }) : _skillSlugs = Set<String>.from(skillSlugs),
       _commandSlugs = Set<String>.from(
         commandSlugs ?? AnticSlashCommandExpander.builtinDirectives.keys,
       ),
       _mentionSlugs = Set<String>.from(mentionSlugs);

  Set<String> _skillSlugs;
  final Set<String> _commandSlugs;
  Set<String>? _mentionSlugs;
  bool? _enabled;

  void setEnabled(bool enabled) {
    if ((_enabled ?? true) == enabled) return;
    _enabled = enabled;
    notifyListeners();
  }

  void updateSkillSlugs(Iterable<String> slugs) {
    final next = slugs
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet();
    if (next.length == _skillSlugs.length && _skillSlugs.containsAll(next)) {
      return;
    }
    _skillSlugs = next;
  }

  void updateMentionSlugs(Iterable<String> slugs) {
    final next = slugs.map((s) => s.trim().toLowerCase()).where((s) => s.isNotEmpty).toSet();
    final cur = _mentionSlugs ?? const <String>{};
    if (next.length == cur.length && cur.containsAll(next)) {
      return;
    }
    _mentionSlugs = next;
  }

  static Color get skillAccent => AnticColors.heritageGold;
  static Color get mentionAccent => AnticColors.steelBright;

  static final _richHeadingRe = RegExp(r'^(#{1,3})(\s+.*)$', multiLine: true);
  static final _richBulletRe =
      RegExp(r'^(\s*(?:[-*•]|\d+\.)\s+)', multiLine: true);
  static final _richInlineRe = RegExp(
    r'(\*\*[^*\n]+\*\*|\*[^*\n]+\*|`[^`\n]+`|#[0-9A-Fa-f]{6}\b)',
  );

  static void appendRichFormatted(
    List<InlineSpan> out,
    String segment,
    TextStyle? baseStyle,
  ) {
    if (segment.isEmpty) return;
    final base = baseStyle ?? const TextStyle();
    final baseSize = base.fontSize ?? 13.0;
    final lines = segment.split('\n');
    for (var li = 0; li < lines.length; li++) {
      if (li > 0) out.add(const TextSpan(text: '\n'));
      final line = lines[li];
      if (line.isEmpty) continue;

      final hMatch = _richHeadingRe.firstMatch(line);
      if (hMatch != null) {
        final hashes = hMatch.group(1)!;
        final rest = hMatch.group(2)!;
        final boost = hashes.length == 1
            ? 3.5
            : (hashes.length == 2 ? 2.2 : 1.2);
        out.add(
          TextSpan(
            text: hashes,
            style: base.copyWith(
              fontSize: baseSize + boost,
              fontWeight: FontWeight.w700,
              color: AnticColors.emerald.withValues(alpha: 0.75),
            ),
          ),
        );
        out.add(
          TextSpan(
            text: rest,
            style: base.copyWith(
              fontSize: baseSize + boost,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
        continue;
      }

      var lineStart = 0;
      final bMatch = _richBulletRe.firstMatch(line);
      if (bMatch != null) {
        out.add(
          TextSpan(
            text: bMatch.group(1),
            style: base.copyWith(
              color: AnticColors.emerald,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
        lineStart = bMatch.end;
      }

      final body = line.substring(lineStart);
      var pos = 0;
      for (final m in _richInlineRe.allMatches(body)) {
        if (m.start > pos) {
          out.add(TextSpan(text: body.substring(pos, m.start)));
        }
        final tok = m.group(0)!;
        if (tok.startsWith('**') && tok.endsWith('**') && tok.length > 4) {
          out.add(
            TextSpan(
              text: tok,
              style: base.copyWith(fontWeight: FontWeight.w700),
            ),
          );
        } else if (tok.startsWith('*') && tok.endsWith('*') && tok.length > 2) {
          out.add(
            TextSpan(
              text: tok,
              style: base.copyWith(fontStyle: FontStyle.italic),
            ),
          );
        } else if (tok.startsWith('`') && tok.endsWith('`') && tok.length > 2) {
          out.add(
            TextSpan(
              text: tok,
              style: base.copyWith(
                fontFamily: 'monospace',
                fontSize: (baseSize - 0.8).clamp(10.5, 13.0),
                color: AnticColors.emerald,
                background: Paint()
                  ..color = AnticColors.emerald.withValues(alpha: 0.12),
              ),
            ),
          );
        } else if (tok.startsWith('#') && tok.length == 7) {
          final parsed = int.tryParse(tok.substring(1), radix: 16);
          out.add(
            TextSpan(
              text: tok,
              style: parsed != null
                  ? base.copyWith(
                      color: Color(0xFF000000 | parsed),
                      fontWeight: FontWeight.w600,
                    )
                  : base,
            ),
          );
        } else {
          out.add(TextSpan(text: tok));
        }
        pos = m.end;
      }
      if (pos < body.length) {
        out.add(TextSpan(text: body.substring(pos)));
      }
    }
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final raw = value.text;
    if (raw.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final combined = <({int start, int end, String token, Color accent})>[];
    if (_enabled ?? true) {
      final mentions = _mentionSlugs ?? const <String>{};
      final slashMatches = AnticSlashCommandExpander.tokenPattern.allMatches(
        raw,
      );
      final mentionMatches = mentions.isEmpty
          ? const <RegExpMatch>[]
          : AnticSlashCommandExpander.mentionPattern.allMatches(raw);
      for (final m in slashMatches) {
        final token = m.group(2);
        if (token == null) continue;
        final slug = token.substring(1).toLowerCase();
        final isSkill = _skillSlugs.contains(slug);
        final isCmd = _commandSlugs.contains(slug);
        if (!isSkill && !isCmd) continue;
        combined.add((
          start: m.end - token.length,
          end: m.end,
          token: token,
          accent: isSkill ? skillAccent : AnticColors.emerald,
        ));
      }
      for (final m in mentionMatches) {
        final token = m.group(2);
        if (token == null) continue;
        final slug = token.substring(1).toLowerCase();
        if (!mentions.contains(slug) &&
            !mentions.contains(AnticSlashCommandExpander.slugify(slug))) {
          continue;
        }
        combined.add((
          start: m.end - token.length,
          end: m.end,
          token: token,
          accent: mentionAccent,
        ));
      }
      combined.sort((a, b) => a.start.compareTo(b.start));
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    final baseSize = style?.fontSize ?? 13.0;
    for (final hit in combined) {
      if (hit.start < cursor) continue;
      if (hit.start > cursor) {
        appendRichFormatted(spans, raw.substring(cursor, hit.start), style);
      }
      spans.add(
        TextSpan(
          text: hit.token,
          style: (style ?? const TextStyle()).copyWith(
            fontSize: (baseSize - 0.8).clamp(10.5, 13.0),
            color: hit.accent,
            fontWeight: FontWeight.w500,
            background: Paint()..color = hit.accent.withValues(alpha: 0.13),
          ),
        ),
      );
      cursor = hit.end;
    }
    if (cursor < raw.length) {
      appendRichFormatted(spans, raw.substring(cursor), style);
    }
    return TextSpan(style: style, children: spans);
  }
}

/// Single selectable action, skill, or mention rendered in the floating
/// Antigravity-style popup above [AnticChatComposer].
class AnticChatCommandItem {
  const AnticChatCommandItem({
    required this.id,
    required this.trigger,
    required this.name,
    required this.description,
    required this.icon,
    this.badge,
    this.insertText,
    this.onExecute,
    this.searchKeywords = const [],
  });

  final String id;
  final AnticChatTriggerKind trigger;
  final String name;
  final String description;
  final IconData icon;
  final String? badge;

  /// Text inserted to replace the active `/...` or `@...` token when selected.
  /// If [onExecute] is also supplied, [onExecute] runs immediately afterward.
  final String? insertText;
  final VoidCallback? onExecute;
  final List<String> searchKeywords;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (name.toLowerCase().contains(q)) return true;
    if (description.toLowerCase().contains(q)) return true;
    if (badge != null && badge!.toLowerCase().contains(q)) return true;
    return searchKeywords.any((k) => k.toLowerCase().contains(q));
  }
}

/// Shared DRY chat composer written ONCE and used identically in both
/// Model Playground and Agent Studio Chat.
///
/// Renders:
/// - Floating Antigravity-style `/` (actions & agent skills) and `@` (agents &
///   models) command popup above the composer with live filtering & keyboard nav
/// - Rounded floating input box (`surfaceRaised`, `hairline` border, 14px radius)
/// - Optional top slot (attachment errors / chips)
/// - Borderless multi-line [TextField]
/// - Bottom-left `+` attach button, `/` command launcher, and customisable
///   [leadingTrigger]
/// - Bottom-right mic, circular Stop (`■`), and circular Send/Queue (`→`).
class AnticChatComposer extends StatefulWidget {
  const AnticChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.onSend,
    this.inputKey,
    this.attachKey,
    this.micKey,
    this.voiceSessionKey,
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
    this.onAttachFolder,
    this.onOpenWebContext,
    this.onOpenMcpSetup,
    this.mcpStatusLabel,
    this.leadingTrigger,
    this.onMicPressed,
    this.onVoiceSessionPressed,
    this.onStopPressed,
    this.topSlot,
    this.commandItems = const [],
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final VoidCallback? onSend;
  final Key? inputKey;
  final Key? attachKey;
  final Key? micKey;
  final Key? voiceSessionKey;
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
  final VoidCallback? onAttachFolder;
  final VoidCallback? onOpenWebContext;
  final VoidCallback? onOpenMcpSetup;
  final String? mcpStatusLabel;
  final Widget? leadingTrigger;
  final VoidCallback? onMicPressed;
  final VoidCallback? onVoiceSessionPressed;
  final VoidCallback? onStopPressed;
  final Widget? topSlot;
  final List<AnticChatCommandItem> commandItems;

  @override
  State<AnticChatComposer> createState() => _AnticChatComposerState();
}

class _AnticChatComposerState extends State<AnticChatComposer> {
  final ScrollController _popupScrollCtrl = ScrollController();
  AnticChatTriggerKind? _activeTrigger;
  int _tokenStart = -1;
  int _tokenEnd = -1;
  String _query = '';
  int _selectedIdx = 0;
  String? _dismissedTokenSignature;
  bool _showAddContextMenu = false;
  FocusOnKeyEventCallback? _originalOnKeyEvent;

  void _attachKeyHook(FocusNode node) {
    _originalOnKeyEvent = node.onKeyEvent;
    node.onKeyEvent = (n, event) {
      final res = _handleKeyEvent(n, event);
      if (res != KeyEventResult.ignored) return res;
      return _originalOnKeyEvent?.call(n, event) ?? KeyEventResult.ignored;
    };
  }

  void _detachKeyHook(FocusNode node) {
    node.onKeyEvent = _originalOnKeyEvent;
    _originalOnKeyEvent = null;
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_syncTriggerState);
    widget.focusNode.addListener(_onFocusChanged);
    _attachKeyHook(widget.focusNode);
  }

  @override
  void didUpdateWidget(covariant AnticChatComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncTriggerState);
      widget.controller.addListener(_syncTriggerState);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocusChanged);
      _detachKeyHook(oldWidget.focusNode);
      widget.focusNode.addListener(_onFocusChanged);
      _attachKeyHook(widget.focusNode);
    }
    if (oldWidget.commandItems.length != widget.commandItems.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncTriggerState();
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncTriggerState);
    widget.focusNode.removeListener(_onFocusChanged);
    _detachKeyHook(widget.focusNode);
    _popupScrollCtrl.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!widget.focusNode.hasFocus && _activeTrigger != null && mounted) {
      // Delay briefly so tapping a popup item completes before closing.
      Future.delayed(const Duration(milliseconds: 140), () {
        if (mounted && !widget.focusNode.hasFocus && _activeTrigger != null) {
          setState(() {
            _activeTrigger = null;
            _tokenStart = -1;
            _tokenEnd = -1;
            _query = '';
          });
        }
      });
    }
  }

  void _syncTriggerState() {
    if (!mounted) return;
    if (widget.commandItems.isEmpty || !widget.enabled) {
      if (_activeTrigger != null) {
        setState(() {
          _activeTrigger = null;
          _tokenStart = -1;
          _tokenEnd = -1;
          _query = '';
        });
      }
      return;
    }

    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final cursor = sel.isValid && sel.baseOffset >= 0
        ? sel.baseOffset.clamp(0, text.length)
        : text.length;

    // Scan backward from cursor to the start of the current whitespace-delimited token.
    var start = cursor;
    while (start > 0) {
      final ch = text.codeUnitAt(start - 1);
      if (ch == 0x20 || ch == 0x0A || ch == 0x0D || ch == 0x09) break;
      start--;
    }

    AnticChatTriggerKind? foundTrigger;
    String foundQuery = '';
    if (start < cursor) {
      final first = text[start];
      if (first == '/') {
        foundTrigger = AnticChatTriggerKind.slash;
        foundQuery = text.substring(start + 1, cursor);
      } else if (first == '@') {
        foundTrigger = AnticChatTriggerKind.mention;
        foundQuery = text.substring(start + 1, cursor);
      }
    }

    final sig = foundTrigger == null
        ? null
        : '$start:${foundTrigger.name}:$foundQuery';
    if (sig != null && sig == _dismissedTokenSignature) {
      return;
    }
    if (foundTrigger == null) {
      _dismissedTokenSignature = null;
    }

    if (foundTrigger != _activeTrigger ||
        foundQuery != _query ||
        start != _tokenStart ||
        cursor != _tokenEnd) {
      setState(() {
        _activeTrigger = foundTrigger;
        _tokenStart = foundTrigger == null ? -1 : start;
        _tokenEnd = foundTrigger == null ? -1 : cursor;
        _query = foundQuery;
        _selectedIdx = 0;
      });
    }
  }

  List<AnticChatCommandItem> get _filteredItems {
    final trig = _activeTrigger;
    if (trig == null) return const [];
    return widget.commandItems
        .where((item) => item.trigger == trig && item.matches(_query))
        .toList(growable: false);
  }

  void _selectItem(AnticChatCommandItem item) {
    final text = widget.controller.text;
    final start = _tokenStart.clamp(0, text.length);
    final end = _tokenEnd.clamp(start, text.length);
    final replacement = item.insertText ?? '';
    final nextText = text.replaceRange(start, end, replacement);
    final nextOffset = (start + replacement.length).clamp(0, nextText.length);
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
    setState(() {
      _activeTrigger = null;
      _tokenStart = -1;
      _tokenEnd = -1;
      _query = '';
      _selectedIdx = 0;
    });
    item.onExecute?.call();
    widget.focusNode.requestFocus();
  }

  void _openTriggerFromButton(String prefixChar) {
    if (!widget.enabled) return;
    final text = widget.controller.text;
    final needsSpace =
        text.isNotEmpty && !text.endsWith(' ') && !text.endsWith('\n');
    final next = needsSpace ? '$text $prefixChar' : '$text$prefixChar';
    widget.controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _dismissedTokenSignature = null;
    widget.focusNode.requestFocus();
    _syncTriggerState();
  }

  void _openSlashPickerFromButton() => _openTriggerFromButton('/');

  void _openMentionPickerFromButton() => _openTriggerFromButton('@');

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (_showAddContextMenu && key == LogicalKeyboardKey.escape) {
      setState(() => _showAddContextMenu = false);
      return KeyEventResult.handled;
    }
    final items = _filteredItems;
    if (_activeTrigger == null || items.isEmpty) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _selectedIdx = (_selectedIdx + 1) % items.length);
      _scrollToSelected();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _selectedIdx = (_selectedIdx - 1 + items.length) % items.length,
      );
      _scrollToSelected();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      setState(() {
        _dismissedTokenSignature =
            '$_tokenStart:${_activeTrigger!.name}:$_query';
        _activeTrigger = null;
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final chosen = items[_selectedIdx.clamp(0, items.length - 1)];
      _selectItem(chosen);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _scrollToSelected() {
    if (!_popupScrollCtrl.hasClients) return;
    final target = (_selectedIdx * 36.0).clamp(
      0.0,
      _popupScrollCtrl.position.maxScrollExtent,
    );
    _popupScrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
    );
  }

  Widget _buildCommandPopup(List<AnticChatCommandItem> items) {
    return Container(
      key: const ValueKey('antic-slash-command-popup'),
      margin: const EdgeInsets.only(bottom: 8),
      constraints: const BoxConstraints(maxHeight: 264),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AnticColors.emeraldLine),
        boxShadow: [
          BoxShadow(
            color: AnticColors.shadow.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: ListView.builder(
          controller: _popupScrollCtrl,
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 5),
          shrinkWrap: true,
          itemCount: items.length,
          itemBuilder: (ctx, i) {
            final item = items[i];
            final selected = i == _selectedIdx.clamp(0, items.length - 1);
            final isSkill = item.badge == 'Skill';
            return MouseRegion(
              onEnter: (_) {
                if (_selectedIdx != i) setState(() => _selectedIdx = i);
              },
              child: InkWell(
                key: ValueKey('chat-cmd-${item.id}'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => _selectItem(item),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    color: selected
                        ? AnticColors.surfaceHover.withValues(alpha: 0.45)
                        : Colors.transparent,
                  ),
                  child: Row(
                    children: [
                      if (isSkill)
                        Container(
                          width: 16,
                          height: 14,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3.5),
                            border: Border.all(
                              color: AnticSlashTextEditingController.skillAccent
                                  .withValues(alpha: 0.78),
                              width: 1.0,
                            ),
                            color: AnticSlashTextEditingController.skillAccent
                                .withValues(alpha: 0.14),
                          ),
                          child: Icon(
                            Icons.code_rounded,
                            size: 9.5,
                            color: AnticSlashTextEditingController.skillAccent,
                          ),
                        )
                      else
                        Icon(
                          item.icon,
                          size: 14,
                          color: selected
                              ? AnticColors.textPrimary
                              : AnticColors.textSecondary,
                        ),
                      const SizedBox(width: 8),
                      Container(
                        padding: selected
                            ? const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              )
                            : EdgeInsets.zero,
                        decoration: selected
                            ? BoxDecoration(
                                color: isSkill
                                    ? AnticSlashTextEditingController
                                          .skillAccent
                                    : AnticColors.emerald,
                                borderRadius: BorderRadius.circular(4),
                              )
                            : null,
                        child: Text(
                          item.name,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? AnticColors.onPrimary
                                : (isSkill
                                      ? AnticSlashTextEditingController
                                            .skillAccent
                                      : AnticColors.textPrimary),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          item.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: AnticColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildAddContextMenu({
    required bool hasSlashCommands,
    required bool hasMentions,
  }) {
    Widget menuRow({
      required Key key,
      required Widget leading,
      required String label,
      String? trailing,
      Color? trailingColor,
      required VoidCallback onTap,
    }) {
      return InkWell(
        key: key,
        borderRadius: BorderRadius.circular(7),
        onTap: () {
          setState(() => _showAddContextMenu = false);
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              SizedBox(width: 16, child: Center(child: leading)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: AnticColors.textPrimary,
                  ),
                ),
              ),
              if (trailing != null && trailing.isNotEmpty)
                Text(
                  trailing,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: trailingColor ?? AnticColors.emerald,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const ValueKey('antic-add-context-menu'),
        width: 210,
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        decoration: BoxDecoration(
          color: AnticColors.obsidian,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AnticColors.hairline),
          boxShadow: [
            BoxShadow(
              color: AnticColors.shadow.withValues(alpha: 0.30),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SelectionContainer.disabled(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                child: Text(
                  'Add Context',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AnticColors.textMuted,
                  ),
                ),
              ),
              if (widget.showAttach && widget.onAttach != null)
                menuRow(
                  key: const ValueKey('antic-add-context-files'),
                  leading: Icon(
                    Icons.attach_file_rounded,
                    size: 14,
                    color: AnticColors.textSecondary,
                  ),
                  label: 'Files',
                  onTap: widget.onAttach!,
                ),
              if (widget.onAttachFolder != null)
                menuRow(
                  key: const ValueKey('antic-add-context-folder'),
                  leading: Icon(
                    Icons.folder_outlined,
                    size: 14,
                    color: AnticColors.textSecondary,
                  ),
                  label: 'Folder',
                  onTap: widget.onAttachFolder!,
                ),
              if (hasMentions)
                menuRow(
                  key: const ValueKey('antic-add-context-mentions'),
                  leading: Icon(
                    Icons.alternate_email_rounded,
                    size: 14,
                    color: AnticColors.textSecondary,
                  ),
                  label: 'Mentions',
                  onTap: _openMentionPickerFromButton,
                ),
              if (hasSlashCommands)
                menuRow(
                  key: const ValueKey('antic-add-context-actions'),
                  leading: Container(
                    width: 14,
                    height: 14,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3.5),
                      border: Border.all(
                        color: AnticColors.textSecondary,
                        width: 1.1,
                      ),
                    ),
                    child: Text(
                      '/',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ),
                  label: 'Actions',
                  onTap: _openSlashPickerFromButton,
                ),
              if (widget.onOpenWebContext != null)
                menuRow(
                  key: const ValueKey('antic-add-context-web'),
                  leading: Icon(
                    Icons.public_rounded,
                    size: 14,
                    color: AnticColors.textSecondary,
                  ),
                  label: 'Web',
                  onTap: widget.onOpenWebContext!,
                ),
              if (widget.onOpenMcpSetup != null)
                menuRow(
                  key: const ValueKey('antic-add-context-mcp'),
                  leading: Icon(
                    Icons.hub_outlined,
                    size: 14,
                    color: AnticColors.textSecondary,
                  ),
                  label: 'MCP',
                  trailing: widget.mcpStatusLabel ?? 'Set up',
                  trailingColor: (widget.mcpStatusLabel ?? 'Set up') == 'Set up'
                      ? AnticColors.heritageGold
                      : AnticColors.emerald,
                  onTap: widget.onOpenMcpSetup!,
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final popupItems = _filteredItems;
    final hasSlashCommands = widget.commandItems.any(
      (i) => i.trigger == AnticChatTriggerKind.slash,
    );
    final hasMentions = widget.commandItems.any(
      (i) => i.trigger == AnticChatTriggerKind.mention,
    );
    final hasRichAddContext =
        hasSlashCommands ||
        hasMentions ||
        widget.onAttachFolder != null ||
        widget.onOpenWebContext != null ||
        widget.onOpenMcpSetup != null;
    if (!hasRichAddContext && _showAddContextMenu) {
      _showAddContextMenu = false;
    }

    return TapRegion(
      onTapOutside: (_) {
        if (_showAddContextMenu && mounted) {
          setState(() => _showAddContextMenu = false);
        }
      },
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (popupItems.isNotEmpty) _buildCommandPopup(popupItems),
        if (_showAddContextMenu && hasRichAddContext)
          _buildAddContextMenu(
            hasSlashCommands: hasSlashCommands,
            hasMentions: hasMentions,
          ),
        Container(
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
              if (widget.topSlot != null) widget.topSlot!,
              SelectionContainer.disabled(
                child: TextField(
                  key: widget.inputKey,
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  enabled: widget.enabled,
                  onSubmitted: (_) {
                    if (_filteredItems.isNotEmpty) {
                      final chosen =
                          _filteredItems[_selectedIdx.clamp(
                            0,
                            _filteredItems.length - 1,
                          )];
                      _selectItem(chosen);
                      return;
                    }
                    widget.onSend?.call();
                  },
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
                    hintText: widget.hintText,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  if (widget.showAttach || hasRichAddContext)
                    IconButton(
                      key: widget.attachKey,
                      tooltip: hasRichAddContext
                          ? 'Add Context'
                          : widget.attachTooltip,
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(6),
                      icon: Icon(
                        Icons.add_rounded,
                        size: 18,
                        color: _showAddContextMenu
                            ? AnticColors.emerald
                            : AnticColors.textSecondary,
                      ),
                      onPressed: (!widget.enabled ||
                              (!hasRichAddContext && widget.onAttach == null))
                          ? null
                          : () {
                              if (hasRichAddContext) {
                                setState(
                                  () => _showAddContextMenu =
                                      !_showAddContextMenu,
                                );
                              } else {
                                widget.onAttach?.call();
                              }
                            },
                    ),
                  if ((widget.showAttach || hasRichAddContext) &&
                      widget.leadingTrigger != null)
                    const SizedBox(width: 4),
                  if (widget.leadingTrigger != null) widget.leadingTrigger!,
                  const Spacer(),
                  IconButton(
                    key: widget.micKey,
                    tooltip: widget.isTranscribing
                        ? 'Transcribing speech…'
                        : (widget.isRecording
                              ? 'Stop recording & transcribe'
                              : 'Dictate (Voice to text)'),
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(6),
                    icon: widget.isTranscribing
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AnticColors.emerald,
                            ),
                          )
                        : Icon(
                            widget.isRecording
                                ? Icons.stop_circle_rounded
                                : Icons.mic_none_rounded,
                            size: 18,
                            color: widget.isRecording
                                ? AnticColors.danger
                                : AnticColors.textSecondary,
                          ),
                    onPressed: widget.onMicPressed,
                  ),
                  if (widget.onVoiceSessionPressed != null) ...[
                    const SizedBox(width: 2),
                    Tooltip(
                      message: 'Start live voice mode',
                      child: InkWell(
                        key: widget.voiceSessionKey,
                        onTap: widget.onVoiceSessionPressed,
                        borderRadius: BorderRadius.circular(AnticRadii.pill),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: AnticColors.surfaceInput,
                            shape: BoxShape.circle,
                            border: Border.all(color: AnticColors.hairline),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.graphic_eq_rounded,
                            size: 16,
                            color: AnticColors.emerald,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  if (widget.isSending) ...[
                    Tooltip(
                      message: 'Stop generating',
                      child: InkWell(
                        key: widget.stopKey,
                        onTap: widget.onStopPressed,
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
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'Queue message (Enter)',
                      child: InkWell(
                        key: widget.queueKey,
                        onTap: widget.onSend,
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
                    Tooltip(
                      message: 'Send message (Enter)',
                      child: InkWell(
                        key: widget.sendKey,
                        onTap: widget.onSend,
                        borderRadius: BorderRadius.circular(AnticRadii.pill),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: widget.onSend == null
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
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
    );
  }
}

/// Shared DRY builder for Antigravity-style `/` slash commands:
/// Agent Skills (`/<skill-slug>`), ANTIC platform actions (`/discover`,
/// `/agents`, `/capabilities`, `/models`, `/settings`, `/workspaces`, `/speech`,
/// `/host`, `/history`, `/files`), and instant UI shortcuts.
List<AnticChatCommandItem> buildAnticChatCommands({
  List<({String id, String name, String description})> skills = const [],
  VoidCallback? onEnsureAgenticMode,
  VoidCallback? onNewChat,
  VoidCallback? onToggleMode,
  String? toggleModeDescription,
  VoidCallback? onOpenPermissions,
  VoidCallback? onOpenConfigure,
}) {
  return [
    // 1. Agent Skills — Antigravity-style `/skill-slug` syntax
    for (final s in skills)
      () {
        final slug = AnticSlashCommandExpander.slugify(s.name);
        final cleanSlug = slug.isNotEmpty ? slug : s.name.trim().toLowerCase();
        return AnticChatCommandItem(
          id: 'skill-${s.id}',
          trigger: AnticChatTriggerKind.slash,
          name: cleanSlug,
          description: s.description.trim().isNotEmpty
              ? s.description.trim()
              : 'Use agent skill "${s.name}"',
          icon: Icons.code_rounded,
          badge: 'Skill',
          insertText: '/$cleanSlug ',
          searchKeywords: [s.name, cleanSlug, 'skill'],
        );
      }(),

    // 2. Antigravity-style Workflow Actions (never redundant API mirrors —
    //    the model already discovers & calls ANTIC APIs autonomously!)
    AnticChatCommandItem(
      id: 'learn',
      trigger: AnticChatTriggerKind.slash,
      name: 'learn',
      description: 'Persist lessons, skills, knowledge, memory, tools, MCP, or triggers.',
      icon: Icons.school_outlined,
      insertText: '/learn ',
      onExecute: onEnsureAgenticMode,
      searchKeywords: const [
        'skill',
        'knowledge',
        'memory',
        'mcp',
        'remember',
        'save',
      ],
    ),
    AnticChatCommandItem(
      id: 'plan',
      trigger: AnticChatTriggerKind.slash,
      name: 'plan',
      description:
          'Plan carefully step-by-step before executing a complex task.',
      icon: Icons.checklist_rounded,
      insertText: '/plan ',
      onExecute: onEnsureAgenticMode,
      searchKeywords: const ['steps', 'checklist', 'design', 'strategy'],
    ),
    AnticChatCommandItem(
      id: 'goal',
      trigger: AnticChatTriggerKind.slash,
      name: 'goal',
      description:
          'Run autonomously until the specified goal is completely achieved.',
      icon: Icons.timer_outlined,
      insertText: '/goal ',
      onExecute: onEnsureAgenticMode,
      searchKeywords: const ['autonomous', 'loop', 'finish', 'verify'],
    ),
    AnticChatCommandItem(
      id: 'schedule',
      trigger: AnticChatTriggerKind.slash,
      name: 'schedule',
      description:
          'Create a recurring scheduled or event-driven agent trigger.',
      icon: Icons.schedule_rounded,
      insertText: '/schedule ',
      onExecute: onEnsureAgenticMode,
      searchKeywords: const ['cron', 'trigger', 'timer', 'daily', 'recurring'],
    ),
    AnticChatCommandItem(
      id: 'compact',
      trigger: AnticChatTriggerKind.slash,
      name: 'compact',
      description:
          'Summarize the conversation now to keep context clean and focused.',
      icon: Icons.compress_rounded,
      insertText: '/compact ',
      onExecute: onEnsureAgenticMode,
      searchKeywords: const ['summarize', 'context', 'shorten'],
    ),
    AnticChatCommandItem(
      id: 'btw',
      trigger: AnticChatTriggerKind.slash,
      name: 'btw',
      description:
          'Ask a quick side question without interrupting the main task.',
      icon: Icons.chat_bubble_outline_rounded,
      insertText: '/btw ',
      onExecute: onEnsureAgenticMode,
      searchKeywords: const ['aside', 'quick', 'question'],
    ),
    AnticChatCommandItem(
      id: 'grill-me',
      trigger: AnticChatTriggerKind.slash,
      name: 'grill-me',
      description: 'Interview me with clarifying questions to align on a plan.',
      icon: Icons.quiz_outlined,
      insertText: '/grill-me ',
      onExecute: onEnsureAgenticMode,
      searchKeywords: const ['interview', 'clarify', 'requirements'],
    ),
    AnticChatCommandItem(
      id: 'boost',
      trigger: AnticChatTriggerKind.slash,
      name: 'boost',
      description:
          'Deep reasoning, multi-angle review, and thorough verification.',
      icon: Icons.bolt_rounded,
      insertText: '/boost ',
      onExecute: onEnsureAgenticMode,
      searchKeywords: const ['deep', 'thorough', 'verify', 'audit'],
    ),
    AnticChatCommandItem(
      id: 'web',
      trigger: AnticChatTriggerKind.slash,
      name: 'web',
      description: 'Search the web or fetch live URLs with citations.',
      icon: Icons.public_rounded,
      insertText: '/web ',
      onExecute: onEnsureAgenticMode,
      searchKeywords: const ['search', 'internet', 'url', 'browse', 'fetch'],
    ),
    AnticChatCommandItem(
      id: 'history',
      trigger: AnticChatTriggerKind.slash,
      name: 'history',
      description: 'Search and analyze all past conversations chronologically.',
      icon: Icons.history_rounded,
      insertText: '/history ',
      onExecute: onEnsureAgenticMode,
      searchKeywords: const ['recall', 'past', 'conversations', 'memory'],
    ),

    // 3. Instant UI Shortcuts
    if (onNewChat != null)
      AnticChatCommandItem(
        id: 'new',
        trigger: AnticChatTriggerKind.slash,
        name: 'new',
        description: 'Start a fresh conversation.',
        icon: Icons.add_comment_outlined,
        badge: 'Shortcut',
        insertText: '',
        onExecute: onNewChat,
        searchKeywords: const ['chat', 'reset', 'clear'],
      ),
    if (onToggleMode != null)
      AnticChatCommandItem(
        id: 'mode',
        trigger: AnticChatTriggerKind.slash,
        name: 'mode',
        description:
            toggleModeDescription ??
            'Switch between Raw Model and Agentic Mode.',
        icon: Icons.terminal_rounded,
        badge: 'Shortcut',
        insertText: '',
        onExecute: onToggleMode,
        searchKeywords: const ['raw', 'agentic', 'switch'],
      ),
    if (onOpenPermissions != null)
      AnticChatCommandItem(
        id: 'permissions',
        trigger: AnticChatTriggerKind.slash,
        name: 'permissions',
        description: 'Open tool & execution permissions.',
        icon: Icons.shield_outlined,
        badge: 'Shortcut',
        insertText: '',
        onExecute: onOpenPermissions,
        searchKeywords: const ['security', 'policy', 'approval'],
      ),
    if (onOpenConfigure != null)
      AnticChatCommandItem(
        id: 'configure',
        trigger: AnticChatTriggerKind.slash,
        name: 'configure',
        description: 'Open this agent\'s configuration panel.',
        icon: Icons.settings_outlined,
        badge: 'Shortcut',
        insertText: '',
        onExecute: onOpenConfigure,
        searchKeywords: const ['edit', 'soul', 'brain', 'skills'],
      ),
  ];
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
    this.isSynthesizing = false,
    this.ttsTooltip = 'Read aloud',
    this.onSpeak,
    this.onStopSpeaking,
    this.playbackDebugMeta,
    this.trailingActions = const [],
    this.userTopWidget,
    this.userFooter,
    this.assistantTopWidget,
    this.assistantBottomWidget,
    this.usageWidget,
  });

  final String id;
  final String role;
  final String content;
  final String modelLabel;
  final String explicitThinking;
  final bool isSpeaking;
  final bool isSynthesizing;
  final String ttsTooltip;
  final VoidCallback? onSpeak;
  final VoidCallback? onStopSpeaking;
  final ActiveTtsPlaybackMeta? playbackDebugMeta;
  final List<Widget> trailingActions;

  /// Optional extra widget rendered right above the user bubble (e.g. Antigravity-style image thumbnails).
  final Widget? userTopWidget;

  /// Optional extra widget rendered below the user text (e.g. file chips).
  final Widget? userFooter;

  /// Optional widget rendered above the assistant markdown body (e.g. Tool Activity card).
  final Widget? assistantTopWidget;

  /// Optional widget rendered below the assistant markdown body (e.g. generated images).
  final Widget? assistantBottomWidget;

  /// Optional compact expandable per-message AI usage summary widget.
  final Widget? usageWidget;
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
class AnticChatConversationView extends StatefulWidget {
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
    this.knownSkillSlugs = const {},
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
  final Set<String> knownSkillSlugs;

  @override
  State<AnticChatConversationView> createState() =>
      _AnticChatConversationViewState();
}

class _AnticChatConversationViewState extends State<AnticChatConversationView> {
  final FocusNode _selectionFocusNode = FocusNode(
    debugLabel: 'AnticChatSelection',
  );
  BuildContext? _selectionChildCtx;
  FocusNode? _previousEmptyEditableFocus;
  bool _selectedAllChat = false;
  bool _selectingAllInFlight = false;
  String _lastSelectedText = '';

  // User-respecting sticky-bottom scroll state (DRY across Agent Chat & Playground).
  bool _followBottom = true;
  bool _pointerDown = false;
  bool _showJumpToBottom = false;

  // In-app Ctrl+F find bar state (works identically on Desktop & Web CanvasKit).
  bool _findBarOpen = false;
  final TextEditingController _findCtrl = TextEditingController();
  late final FocusNode _findFocusNode = FocusNode(
    debugLabel: 'AnticChatFindInput',
    onKeyEvent: (node, event) {
      if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
        return KeyEventResult.ignored;
      }
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        _closeFindBar();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.numpadEnter) {
        final back = HardwareKeyboard.instance.isShiftPressed;
        _stepFindMatch(back ? -1 : 1);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
  );
  List<int> _findMatchItemIndices = const [];
  int _activeMatchIdx = 0;
  final Map<int, GlobalKey> _itemGlobalKeys = {};

  String get _activeFindQuery => _findBarOpen ? _findCtrl.text.trim() : '';

  GlobalKey _keyForItemIndex(int idx) =>
      _itemGlobalKeys.putIfAbsent(idx, GlobalKey.new);

  void _openFindBar() {
    setState(() {
      _findBarOpen = true;
      _recomputeFindMatches(jump: false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _findFocusNode.requestFocus();
      if (_findCtrl.text.isNotEmpty) {
        _findCtrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _findCtrl.text.length,
        );
      }
    });
  }

  void _closeFindBar() {
    if (!_findBarOpen) return;
    setState(() {
      _findBarOpen = false;
      _findMatchItemIndices = const [];
      _activeMatchIdx = 0;
    });
  }

  String _searchableTextForIndex(int index) {
    if (index == widget.messages.length && widget.isStreaming) {
      return '${widget.streamingThinking}\n${widget.streamingText}';
    }
    if (index < 0 || index >= widget.messages.length) return '';
    final m = widget.messages[index];
    if (m.explicitThinking.trim().isNotEmpty) {
      return '${m.explicitThinking}\n${m.content}';
    }
    return m.content;
  }

  void _recomputeFindMatches({bool jump = true}) {
    final q = _activeFindQuery.toLowerCase();
    if (q.isEmpty) {
      _findMatchItemIndices = const [];
      _activeMatchIdx = 0;
      return;
    }
    final totalItems = widget.messages.length + (widget.isStreaming ? 1 : 0);
    final hits = <int>[];
    for (var i = 0; i < totalItems; i++) {
      final lower = _searchableTextForIndex(i).toLowerCase();
      var pos = 0;
      while (pos < lower.length) {
        final idx = lower.indexOf(q, pos);
        if (idx < 0) break;
        hits.add(i);
        pos = idx + q.length;
      }
    }
    _findMatchItemIndices = hits;
    if (hits.isEmpty) {
      _activeMatchIdx = 0;
    } else if (_activeMatchIdx >= hits.length) {
      _activeMatchIdx = 0;
    }
    if (jump && hits.isNotEmpty) {
      _scrollToMatchItem(hits[_activeMatchIdx]);
    }
  }

  void _stepFindMatch(int delta) {
    if (_findMatchItemIndices.isEmpty) return;
    final len = _findMatchItemIndices.length;
    setState(() {
      _activeMatchIdx = (_activeMatchIdx + delta) % len;
      if (_activeMatchIdx < 0) _activeMatchIdx += len;
    });
    _scrollToMatchItem(_findMatchItemIndices[_activeMatchIdx]);
  }

  void _scrollToMatchItem(int itemIndex) {
    _setFollowBottom(false);
    final key = _itemGlobalKeys[itemIndex];
    final ctx = key?.currentContext;
    if (ctx != null && ctx.mounted) {
      unawaited(
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.35,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
        ),
      );
      return;
    }
    if (!widget.scrollController.hasClients) return;
    final total = widget.messages.length + (widget.isStreaming ? 1 : 0);
    if (total <= 1) return;
    final pos = widget.scrollController.position;
    final approx = ((itemIndex / (total - 1)) * pos.maxScrollExtent).clamp(
      0.0,
      pos.maxScrollExtent,
    );
    widget.scrollController.jumpTo(approx);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final retryCtx = _itemGlobalKeys[itemIndex]?.currentContext;
      if (retryCtx != null && retryCtx.mounted) {
        unawaited(
          Scrollable.ensureVisible(
            retryCtx,
            alignment: 0.35,
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    });
  }

  void _setFollowBottom(bool value) {
    final shouldShowJump =
        !value &&
        widget.scrollController.hasClients &&
        widget.scrollController.position.maxScrollExtent > 24;
    if (_followBottom == value && _showJumpToBottom == shouldShowJump) return;
    _followBottom = value;
    if (_showJumpToBottom != shouldShowJump && mounted) {
      setState(() => _showJumpToBottom = shouldShowJump);
    }
  }

  void _jumpToBottomNow() {
    _followBottom = true;
    if (_showJumpToBottom && mounted) {
      setState(() => _showJumpToBottom = false);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.scrollController.hasClients) return;
      final pos = widget.scrollController.position;
      if (pos.maxScrollExtent > 0) {
        widget.scrollController.jumpTo(pos.maxScrollExtent);
      }
    });
  }

  @override
  void didUpdateWidget(covariant AnticChatConversationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldFirstId =
        oldWidget.messages.isNotEmpty ? oldWidget.messages.first.id : null;
    final newFirstId =
        widget.messages.isNotEmpty ? widget.messages.first.id : null;
    final switchedConversation = oldFirstId != newFirstId &&
        widget.messages.isNotEmpty &&
        oldWidget.messages.isNotEmpty;
    final userJustSentMessage = widget.messages.length >
            oldWidget.messages.length &&
        widget.messages.isNotEmpty &&
        widget.messages.last.role == 'user';
    if (switchedConversation || userJustSentMessage) {
      _itemGlobalKeys.clear();
      if (_findBarOpen) _recomputeFindMatches(jump: false);
      _jumpToBottomNow();
      return;
    }
    final streamContentChanged =
        widget.messages.length > oldWidget.messages.length ||
        (widget.isStreaming &&
            (!oldWidget.isStreaming ||
                widget.streamingText.length != oldWidget.streamingText.length ||
                widget.streamingThinking.length !=
                    oldWidget.streamingThinking.length ||
                widget.customStreamingBody != oldWidget.customStreamingBody));
    if (streamContentChanged && _findBarOpen && _activeFindQuery.isNotEmpty) {
      _recomputeFindMatches(jump: false);
    }
    if (streamContentChanged && _followBottom && !_pointerDown) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !_followBottom ||
            _pointerDown ||
            !widget.scrollController.hasClients) {
          return;
        }
        final pos = widget.scrollController.position;
        if (pos.maxScrollExtent > 0 &&
            (pos.maxScrollExtent - pos.pixels).abs() > 0.5) {
          widget.scrollController.jumpTo(pos.maxScrollExtent);
        }
      });
    }
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    AnticWheelScrollArbiter.releaseIfOwner(widget.scrollController);
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _findCtrl.dispose();
    _findFocusNode.dispose();
    _selectionFocusNode.dispose();
    super.dispose();
  }

  String _buildFullTranscript() {
    final parts = <String>[];
    for (final m in widget.messages) {
      if (m.role == 'error') continue;
      final body = m.role == 'user'
          ? m.content.trim()
          : splitThinkTags(m.content).body.trim();
      if (body.isEmpty) continue;
      final speaker = m.role == 'user'
          ? 'USER'
          : (m.modelLabel.trim().isNotEmpty
                ? m.modelLabel.trim().toUpperCase()
                : m.role.toUpperCase());
      parts.add('$speaker:\n$body');
    }
    if (widget.isStreaming) {
      final live = splitThinkTags(widget.streamingText).body.trim();
      if (live.isNotEmpty) {
        final speaker = widget.streamingModelLabel.trim().isNotEmpty
            ? widget.streamingModelLabel.trim().toUpperCase()
            : 'ASSISTANT';
        parts.add('$speaker:\n$live');
      }
    }
    return parts.join('\n\n');
  }

  bool _isEditableWithNonEmptyTextFocused() {
    final primary = FocusManager.instance.primaryFocus;
    final ctx = primary?.context;
    if (ctx == null) return false;
    final editable = ctx.findAncestorStateOfType<EditableTextState>();
    if (editable == null) return false;
    return editable.textEditingValue.text.isNotEmpty;
  }

  FocusNode? _focusedEmptyEditableNode() {
    final primary = FocusManager.instance.primaryFocus;
    final ctx = primary?.context;
    if (ctx == null) return null;
    final editable = ctx.findAncestorStateOfType<EditableTextState>();
    if (editable == null || editable.textEditingValue.text.isNotEmpty) {
      return null;
    }
    return primary;
  }

  bool _isVisibleOnActiveRoute() {
    if (!mounted) return false;
    if (widget.messages.isEmpty && !widget.isStreaming) return false;
    // Reject hidden IndexedStack / Offstage / inactive route subtrees without
    // calling dependOnInheritedWidgetOfExactType inside a keyboard handler.
    var visible = true;
    context.visitAncestorElements((el) {
      final w = el.widget;
      if (w is Offstage && w.offstage) {
        visible = false;
        return false;
      }
      if (w is TickerMode && !w.enabled) {
        visible = false;
        return false;
      }
      return true;
    });
    if (!visible) return false;
    final ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize || ro.size.width <= 0 || ro.size.height <= 0) {
      return false;
    }
    return true;
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (!_isVisibleOnActiveRoute()) return false;
    final hw = HardwareKeyboard.instance;
    final hasPrimaryMod = (hw.isControlPressed || hw.isMetaPressed) &&
        !hw.isAltPressed;

    // If Ctrl+A selected the chat while an empty input field was focused,
    // immediately restore focus back to that input field when the user starts
    // deleting or typing (Backspace / Delete / Escape / printable character)
    // so typing into chat composers or search inputs is never lost!
    if (_selectedAllChat && !hasPrimaryMod) {
      final prevNode = _previousEmptyEditableFocus;
      final isTypingOrClear =
          event.logicalKey == LogicalKeyboardKey.backspace ||
          event.logicalKey == LogicalKeyboardKey.delete ||
          event.logicalKey == LogicalKeyboardKey.escape ||
          (event.character != null && event.character!.isNotEmpty);
      if (isTypingOrClear) {
        _selectedAllChat = false;
        _previousEmptyEditableFocus = null;
        final childCtx = _selectionChildCtx;
        final region = childCtx != null && childCtx.mounted
            ? childCtx.findAncestorStateOfType<SelectableRegionState>()
            : null;
        region?.clearSelection();
        if (prevNode != null && prevNode.canRequestFocus && prevNode.context != null) {
          prevNode.requestFocus();
        }
        return false;
      }
    }

    if (!hasPrimaryMod) {
      if (_findBarOpen && event.logicalKey == LogicalKeyboardKey.escape) {
        _closeFindBar();
        return true;
      }
      return false;
    }

    if (event.logicalKey == LogicalKeyboardKey.keyF) {
      _openFindBar();
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.keyA) {
      // Preserve normal Ctrl+A inside any text field that currently has text.
      if (_isEditableWithNonEmptyTextFocused()) return false;
      final childCtx = _selectionChildCtx;
      final region = childCtx != null && childCtx.mounted
          ? childCtx.findAncestorStateOfType<SelectableRegionState>()
          : null;
      if (region == null) return false;
      _previousEmptyEditableFocus = _focusedEmptyEditableNode();
      _selectingAllInFlight = true;
      _selectedAllChat = true;
      _selectionFocusNode.requestFocus();
      region.selectAll();
      scheduleMicrotask(() => _selectingAllInFlight = false);
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.keyC) {
      if (_isEditableWithNonEmptyTextFocused()) return false;
      if (_selectedAllChat) {
        final full = _buildFullTranscript();
        if (full.isNotEmpty) {
          unawaited(Clipboard.setData(ClipboardData(text: full)));
          return true;
        }
      }
      if (_lastSelectedText.isNotEmpty) {
        unawaited(Clipboard.setData(ClipboardData(text: _lastSelectedText)));
        return true;
      }
    }
    return false;
  }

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

        if (widget.messages.isEmpty && !widget.isStreaming) {
          _selectionChildCtx = null;
          _selectedAllChat = false;
          if (widget.emptyWidget != null) return widget.emptyWidget!;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: Text(
                widget.emptyText,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AnticColors.textMuted),
              ),
            ),
          );
        }

        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            _pointerDown = true;
            if (_selectedAllChat) _selectedAllChat = false;
          },
          onPointerUp: (_) => _pointerDown = false,
          onPointerCancel: (_) => _pointerDown = false,
          onPointerHover: (e) =>
              AnticWheelScrollArbiter.onPointerMoved(e.position),
          onPointerMove: (e) =>
              AnticWheelScrollArbiter.onPointerMoved(e.position),
          onPointerSignal: (event) {
            if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
              return;
            }
            // If a nested scrollable (Plan / Thinking / WorkPhase) owns the
            // wheel right now, don't hijack or alter parent follow-state.
            if (AnticWheelScrollArbiter.otherOwnerAt(
                  widget.scrollController,
                  event.position,
                ) !=
                null) {
              return;
            }
            // Parent claims wheel ownership so nested boxes scrolling under
            // the stationary cursor won't snag until the cursor moves >= 14px.
            AnticWheelScrollArbiter.claim(
              widget.scrollController,
              event.position,
            );
            if (event.scrollDelta.dy < 0) {
              // Any upward mouse-wheel scroll immediately detaches auto-scroll
              // even on short chats where maxScrollExtent < 180px.
              _setFollowBottom(false);
            } else if (event.scrollDelta.dy > 0 &&
                widget.scrollController.hasClients) {
              final pos = widget.scrollController.position;
              final projected = (pos.pixels + event.scrollDelta.dy)
                  .clamp(0.0, pos.maxScrollExtent);
              if (pos.maxScrollExtent - projected <= 12.0) {
                _setFollowBottom(true);
              }
            }
          },
          child: Stack(
            children: [
              NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  // Ignore nested scrollables (thinking / work-phase accordions).
                  if (n.depth != 0) return false;
                  final m = n.metrics;
                  if (n is UserScrollNotification) {
                    if (n.direction == ScrollDirection.forward) {
                      _setFollowBottom(false);
                    } else if (n.direction == ScrollDirection.reverse &&
                        m.maxScrollExtent > 0 &&
                        (m.maxScrollExtent - m.pixels) <= 12.0) {
                      _setFollowBottom(true);
                    }
                  } else if (n is ScrollUpdateNotification) {
                    final delta = n.scrollDelta ?? 0.0;
                    if (delta < -0.5) {
                      _setFollowBottom(false);
                    } else if (delta > 0.5 &&
                        m.maxScrollExtent > 0 &&
                        (m.maxScrollExtent - m.pixels) <= 12.0) {
                      _setFollowBottom(true);
                    }
                  }
                  return false;
                },
                child: AnticKeyboardScrollScope(
                  controller: widget.scrollController,
                  builder: (context, ctrl) => Actions(
                    actions: <Type, Action<Intent>>{
                      CopySelectionTextIntent: _AnticCopyAllChatAction(
                        isActive: () =>
                            _selectedAllChat &&
                            !_isEditableWithNonEmptyTextFocused(),
                        onCopyAll: () {
                          final full = _buildFullTranscript();
                          if (full.isNotEmpty) {
                            unawaited(
                              Clipboard.setData(ClipboardData(text: full)),
                            );
                          }
                        },
                      ),
                    },
                    child: SelectionContainer.disabled(
                      child: SelectionArea(
                        focusNode: _selectionFocusNode,
                        onSelectionChanged: (sel) {
                          _lastSelectedText = sel?.plainText ?? '';
                          if (!_selectingAllInFlight &&
                              (sel == null || sel.plainText.isEmpty)) {
                            _selectedAllChat = false;
                          }
                        },
                        child: Builder(
                        builder: (selCtx) {
                          _selectionChildCtx = selCtx;
                          return ListView.builder(
                            controller: ctrl,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Gap.lg,
                              vertical: Gap.lg,
                            ),
                            scrollCacheExtent: const ScrollCacheExtent.pixels(
                              220,
                            ),
                            itemCount:
                                widget.messages.length +
                                (widget.isStreaming ? 1 : 0),
                            itemBuilder: (context, i) {
                              final Widget item;
                              final Key itemKey;
                              if (i == widget.messages.length &&
                                  widget.isStreaming) {
                                itemKey = const ValueKey('chat-streaming-tail');
                                item = _buildStreamingBubble();
                              } else {
                                final m = widget.messages[i];
                                itemKey = ValueKey('chat-msg-${m.id}');
                                if (m.role == 'user') {
                                  item = _buildHumanBubble(m, maxHumanW);
                                } else if (m.role == 'error') {
                                  item = _buildErrorBubble(m);
                                } else {
                                  item = _buildAssistantBubble(m);
                                }
                              }
                              final activeItemIdx =
                                  _findMatchItemIndices.isNotEmpty
                                      ? _findMatchItemIndices[_activeMatchIdx
                                          .clamp(
                                            0,
                                            _findMatchItemIndices.length - 1,
                                          )]
                                      : -1;
                              final isActiveFindTarget =
                                  _findBarOpen && activeItemIdx == i;
                              return KeyedSubtree(
                                key: itemKey,
                                child: Container(
                                  key: _keyForItemIndex(i),
                                  decoration: isActiveFindTarget
                                      ? BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(
                                            color: const Color(0x88F59E0B),
                                            width: 1.2,
                                          ),
                                        )
                                      : null,
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: contentMaxW,
                                      ),
                                      child: item,
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    ),
                  ),
                ),
              ),
              if (_findBarOpen)
                Positioned(
                  top: 10,
                  right: 14,
                  child: SelectionContainer.disabled(
                    child: _buildFindBar(),
                  ),
                ),
              if (_showJumpToBottom)
                Positioned(
                  right: 16,
                  bottom: 12,
                  child: SelectionContainer.disabled(
                    child: Tooltip(
                      message: 'Jump to latest',
                      child: InkWell(
                        key: const ValueKey('chat-jump-to-bottom'),
                        onTap: _jumpToBottomNow,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: AnticColors.obsidian.withValues(alpha: 0.94),
                            shape: BoxShape.circle,
                            border: Border.all(color: AnticColors.emeraldLine),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black38,
                                blurRadius: 8,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.arrow_downward_rounded,
                            size: 16,
                            color: AnticColors.emerald,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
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
              if (m.userTopWidget != null) ...[
                m.userTopWidget!,
                if (m.content.isNotEmpty || m.userFooter != null)
                  const SizedBox(height: 6),
              ],
              if (m.content.isNotEmpty || m.userFooter != null)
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
                      if (m.content.isNotEmpty) _buildHumanRichText(m.content),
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
                  child: _AnticCopyIconButton(
                    size: 13,
                    padding: const EdgeInsets.all(3),
                    onCopy: () =>
                        Clipboard.setData(ClipboardData(text: m.content)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHumanRichText(String content) {
    final baseStyle = TextStyle(
      fontSize: 13,
      color: AnticColors.textPrimary,
      height: 1.45,
    );
    final q = _activeFindQuery;
    final matches = AnticSlashCommandExpander.tokenPattern.allMatches(content);
    if (matches.isEmpty) {
      if (q.isNotEmpty) {
        return Text.rich(
          TextSpan(
            style: baseStyle,
            children: anticHighlightTextSpans(content, q),
          ),
        );
      }
      final richSpans = <InlineSpan>[];
      AnticSlashTextEditingController.appendRichFormatted(
        richSpans,
        content,
        baseStyle,
      );
      return Text.rich(TextSpan(style: baseStyle, children: richSpans));
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in matches) {
      final rawToken = match.group(2);
      if (rawToken == null) continue;
      final slug = rawToken.substring(1).toLowerCase();
      final isBuiltin = AnticSlashCommandExpander.builtinDirectives.containsKey(
        slug,
      );
      final isSkill = widget.knownSkillSlugs.contains(slug);
      if (!isBuiltin && !isSkill) continue;

      final tokStart = match.end - rawToken.length;
      if (tokStart > cursor) {
        spans.addAll(
          anticHighlightTextSpans(content.substring(cursor, tokStart), q),
        );
      }
      final accent = isSkill
          ? AnticSlashTextEditingController.skillAccent
          : AnticColors.emerald;
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 1),
            padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              color: accent.withValues(alpha: 0.13),
              border: Border.all(color: accent.withValues(alpha: 0.42)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSkill) ...[
                  Container(
                    width: 13,
                    height: 12,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2.5),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.78),
                        width: 1.0,
                      ),
                    ),
                    child: Icon(Icons.code_rounded, size: 8.5, color: accent),
                  ),
                  const SizedBox(width: 3.5),
                  Text(
                    slug,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: accent,
                      height: 1.15,
                    ),
                  ),
                ] else
                  Text(
                    '/$slug',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: accent,
                      height: 1.15,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      cursor = match.end;
    }

    if (spans.isEmpty) {
      if (q.isNotEmpty) {
        return Text.rich(
          TextSpan(
            style: baseStyle,
            children: anticHighlightTextSpans(content, q),
          ),
        );
      }
      return Text(content, style: baseStyle);
    }
    if (cursor < content.length) {
      spans.addAll(anticHighlightTextSpans(content.substring(cursor), q));
    }
    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }

  Widget _buildFindBar() {
    final q = _activeFindQuery;
    final total = _findMatchItemIndices.length;
    final countText = q.isEmpty
        ? ''
        : (total == 0
            ? '0/0'
            : '${formatCompactCount(_activeMatchIdx + 1)}/${formatCompactCount(total)}');
    final noHits = q.isNotEmpty && total == 0;
    return Material(
      color: Colors.transparent,
      child: Container(
        key: const ValueKey('chat-find-bar'),
        width: 320,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AnticColors.obsidian.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: noHits
                ? AnticColors.danger.withValues(alpha: 0.65)
                : AnticColors.emeraldLine,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black45,
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(
              Icons.search_rounded,
              size: 15,
              color: AnticColors.textMuted,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                key: const ValueKey('chat-find-input'),
                controller: _findCtrl,
                focusNode: _findFocusNode,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AnticColors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'Find in chat…',
                  hintStyle: TextStyle(
                    fontSize: 12,
                    color: AnticColors.textMuted,
                  ),
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                ),
                onChanged: (_) => setState(() => _recomputeFindMatches()),
              ),
            ),
            if (countText.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(
                countText,
                key: const ValueKey('chat-find-count'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: noHits ? AnticColors.danger : AnticColors.textMuted,
                ),
              ),
            ],
            const SizedBox(width: 4),
            Tooltip(
              message: 'Previous match (Shift+Enter)',
              child: InkWell(
                key: const ValueKey('chat-find-prev'),
                borderRadius: BorderRadius.circular(4),
                onTap: total > 0 ? () => _stepFindMatch(-1) : null,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    Icons.keyboard_arrow_up_rounded,
                    size: 16,
                    color: total > 0
                        ? AnticColors.textSecondary
                        : AnticColors.textMuted.withValues(alpha: 0.4),
                  ),
                ),
              ),
            ),
            Tooltip(
              message: 'Next match (Enter)',
              child: InkWell(
                key: const ValueKey('chat-find-next'),
                borderRadius: BorderRadius.circular(4),
                onTap: total > 0 ? () => _stepFindMatch(1) : null,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: total > 0
                        ? AnticColors.textSecondary
                        : AnticColors.textMuted.withValues(alpha: 0.4),
                  ),
                ),
              ),
            ),
            Tooltip(
              message: 'Close (Esc)',
              child: InkWell(
                key: const ValueKey('chat-find-close'),
                borderRadius: BorderRadius.circular(4),
                onTap: _closeFindBar,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    Icons.close_rounded,
                    size: 15,
                    color: AnticColors.textMuted,
                  ),
                ),
              ),
            ),
          ],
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
            if (m.modelLabel.isNotEmpty)
              AnticAssistantMessageHeader(modelLabel: m.modelLabel),
            if (m.assistantTopWidget != null) ...[
              const SizedBox(height: 8),
              m.assistantTopWidget!,
            ],
            const SizedBox(height: 6),
            AnticAssistantReplyBody(
              content: m.content,
              explicitThinking: m.explicitThinking,
              highlightQuery: _activeFindQuery,
              onAction: widget.onAction,
            ),
            if (m.assistantBottomWidget != null) ...[
              const SizedBox(height: 8),
              m.assistantBottomWidget!,
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                AnticAssistantMessageFooter(
                  onCopy: () {
                    final clean = splitThinkTags(m.content).body.trim();
                    Clipboard.setData(ClipboardData(text: clean));
                  },
                  isSpeaking: m.isSpeaking,
                  isSynthesizing: m.isSynthesizing,
                  ttsTooltip: m.ttsTooltip,
                  onSpeak: m.onSpeak,
                  onStopSpeaking: m.onStopSpeaking ?? () {},
                  playbackDebugMeta: m.playbackDebugMeta,
                  trailingActions: m.trailingActions,
                ),
                if (m.usageWidget != null) m.usageWidget!,
              ],
            ),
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
            if (widget.streamingModelLabel.isNotEmpty)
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
                      widget.streamingModelLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ],
                ),
              ),
            if (widget.customStreamingBody != null)
              widget.customStreamingBody!
            else
              AnticAssistantReplyBody(
                content: widget.streamingText,
                explicitThinking: widget.streamingThinking,
                isThinkingLive: splitThinkTags(widget.streamingText).body
                    .trim()
                    .isEmpty,
                thinkingStartedAt: widget.streamingStartedAt,
                highlightQuery: _activeFindQuery,
                onAction: widget.onAction,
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

class _AnticCopyAllChatAction extends Action<CopySelectionTextIntent> {
  _AnticCopyAllChatAction({
    required this.isActive,
    required this.onCopyAll,
  });

  final bool Function() isActive;
  final VoidCallback onCopyAll;

  @override
  bool isEnabled(CopySelectionTextIntent intent) => isActive();

  @override
  bool consumesKey(CopySelectionTextIntent intent) => isActive();

  @override
  Object? invoke(CopySelectionTextIntent intent) {
    onCopyAll();
    return null;
  }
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

/// Shared DRY vertical drag-resize divider between a chat history sidebar and
/// the main conversation area. Highlights smoothly on hover/drag and supports
/// double-click to reset width.
class AnticResizablePaneDivider extends StatefulWidget {
  const AnticResizablePaneDivider({
    super.key,
    required this.onDelta,
    this.onDragEnd,
    this.onReset,
    this.tooltip = 'Drag to resize (double-click to reset)',
  });

  final ValueChanged<double> onDelta;
  final VoidCallback? onDragEnd;
  final VoidCallback? onReset;
  final String tooltip;

  @override
  State<AnticResizablePaneDivider> createState() =>
      _AnticResizablePaneDividerState();
}

class _AnticResizablePaneDividerState extends State<AnticResizablePaneDivider> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _dragging;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        onEnter: (_) {
          if (!_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => setState(() => _dragging = true),
          onHorizontalDragUpdate: (d) => widget.onDelta(d.delta.dx),
          onHorizontalDragEnd: (_) {
            setState(() => _dragging = false);
            widget.onDragEnd?.call();
          },
          onHorizontalDragCancel: () {
            if (_dragging) setState(() => _dragging = false);
          },
          onDoubleTap: widget.onReset,
          child: SizedBox(
            width: 6,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: active ? 2.0 : 1.0,
                color: active
                    ? AnticColors.emerald.withValues(alpha: 0.72)
                    : AnticColors.hairline,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared DRY sidebar row pairing the `Search chats…` field with an adjacent
/// quick `+` New Chat button (used in both Agent Chat and Model Playground).
class AnticChatSearchAndNewRow extends StatelessWidget {
  const AnticChatSearchAndNewRow({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onNewChat,
    this.searchKey,
    this.newChatKey,
    this.hintText = 'Search chats…',
    this.newChatTooltip = 'New chat',
    this.fontSize = 11.5,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback? onNewChat;
  final Key? searchKey;
  final Key? newChatKey;
  final String hintText;
  final String newChatTooltip;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onNewChat != null;
    return Row(
      children: [
        Expanded(
          child: TextField(
            key: searchKey,
            controller: controller,
            onChanged: onChanged,
            style: TextStyle(fontSize: fontSize),
            decoration: InputDecoration(
              hintText: hintText,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              prefixIcon: const Icon(Icons.search_rounded, size: 14),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 26,
                minHeight: 26,
              ),
              suffixIcon: controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded, size: 13),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      },
                    ),
            ),
          ),
        ),
        const SizedBox(width: 5),
        Tooltip(
          message: newChatTooltip,
          child: InkWell(
            key: newChatKey,
            onTap: onNewChat,
            borderRadius: BorderRadius.circular(7),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: enabled
                      ? AnticColors.emeraldLine
                      : AnticColors.hairline,
                ),
                color: enabled
                    ? AnticColors.emerald.withValues(alpha: 0.12)
                    : Colors.transparent,
              ),
              child: Icon(
                Icons.add_rounded,
                size: 16,
                color: enabled ? AnticColors.emerald : AnticColors.textMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

typedef AnticWelcomeGenerator =
    Future<({String headline, String subtitle})?> Function(
      CancelToken cancel,
      void Function(String headline, String subtitle) onStreamUpdate,
    );

/// Shared Antigravity / ChatGPT-style pre-conversation welcome state displayed
/// before any messages are sent.
///
/// Renders the trimmed ANTIC emblem (`assets/brand/antic_mark.png`, without text)
/// plus a 2-line greeting (headline + contextual subtitle).
/// - When [onGenerateGreeting] is provided (models exist), streams BOTH lines
///   live directly from the active model (cancelling automatically if the user
///   starts chatting).
/// - When no model exists (or the model is offline), falls back to a curated
///   pool of diversified greetings (rotating cleanly across the last 11).
class AnticChatWelcomeView extends StatefulWidget {
  const AnticChatWelcomeView({
    super.key,
    required this.userName,
    this.subjectName,
    this.modelLabel,
    this.recentConversationTitles = const [],
    this.cacheKey,
    this.onGenerateGreeting,
    this.now,
  });

  final String userName;
  final String? subjectName;
  final String? modelLabel;
  final List<String> recentConversationTitles;
  final String? cacheKey;
  final AnticWelcomeGenerator? onGenerateGreeting;
  final DateTime? now;

  /// Returns the cached welcome greeting text previously shown for this empty
  /// chat (if any) so the model remembers the exact opening line it greeted
  /// the user with on their first message.
  static String? cachedGreetingText({
    required String cacheKey,
    required String userName,
    String? subjectName,
  }) {
    final key = '$cacheKey|${userName.trim()}|${subjectName ?? ''}';
    final hit = _AnticChatWelcomeViewState._greetingCache[key];
    if (hit == null || hit.headline.isEmpty) return null;
    return hit.subtitle.isNotEmpty
        ? '${hit.headline} ${hit.subtitle}'
        : hit.headline;
  }

  /// Clears cached welcome greetings whose key starts with [prefix] (called
  /// when a user actually starts chatting so the next brand-new thread gets a
  /// fresh diversified greeting).
  static void invalidateCachePrefix(String prefix) {
    _AnticChatWelcomeViewState._greetingCache.removeWhere(
      (k, _) => k.startsWith(prefix),
    );
  }

  @override
  State<AnticChatWelcomeView> createState() => _AnticChatWelcomeViewState();
}

class _AnticChatWelcomeViewState extends State<AnticChatWelcomeView>
    with SingleTickerProviderStateMixin {
  static final Map<String, ({String headline, String subtitle})>
  _greetingCache = {};
  static int _fallbackVariantCursor = 0;
  static final List<int> _recentFallbackIndices = [];

  CancelToken? _cancel;
  Timer? _typeTimer;
  late final AnimationController _pulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  void _syncPulse() {
    if (_generating) {
      if (!_pulseCtrl.isAnimating) _pulseCtrl.repeat(reverse: true);
    } else {
      if (_pulseCtrl.isAnimating) _pulseCtrl.stop();
    }
  }

  bool _generating = false;
  bool _streamingLive = false;
  String _headline = '';
  String _subtitle = '';
  String _targetHeadline = '';
  String _targetSubtitle = '';
  int _visibleTotal = 0;

  ({String headline, String subtitle}) _nextFallbackPair(
    DateTime dt,
    String name,
  ) {
    final hasName = name.isNotEmpty;
    final who = hasName ? ', $name' : '';
    final subj = (widget.subjectName ?? '').trim();

    final pairs = subj.isNotEmpty
        ? <({String headline, String subtitle})>[
            (
              headline: 'What should we build next$who?',
              subtitle:
                  'Drop a goal, attach context, or point $subj at the first move.',
            ),
            (
              headline: 'Fresh canvas$who — $subj is standing by.',
              subtitle:
                  'Start a new thread, run a / action, or delegate a workflow.',
            ),
            (
              headline: 'Where do we point $subj first$who?',
              subtitle:
                  'Tools, memory, and sub-agents are lined up and ready.',
            ),
            (
              headline: 'All systems clear$who.',
              subtitle:
                  'Give $subj an objective and let it map the steps.',
            ),
            (
              headline: 'New thread, zero clutter$who.',
              subtitle:
                  'Sketch an idea, upload files, or ask $subj to investigate.',
            ),
            (
              headline: 'Ready to move$who — $subj has the floor.',
              subtitle:
                  'Share the outcome you want and work backward from it.',
            ),
            (
              headline: 'What deserves focus right now$who?',
              subtitle:
                  'Ask directly, mention @ context, or kick off a multi-step plan.',
            ),
            (
              headline: '$subj is synced and listening$who.',
              subtitle:
                  'Bring a rough thought or a concrete brief — either works.',
            ),
            (
              headline: 'Pick the starting line$who.',
              subtitle:
                  'From quick questions to autonomous runs, $subj is ready.',
            ),
            (
              headline: 'What problem are we cracking$who?',
              subtitle:
                  'Outline the constraints and let $subj explore options.',
            ),
            (
              headline: 'Open workspace, clear runway$who.',
              subtitle:
                  'Prompt below, speak aloud, or attach context with +.',
            ),
            (
              headline: 'Your move$who — $subj is ready when you are.',
              subtitle:
                  'Start small or hand off the entire workflow below.',
            ),
          ]
        : <({String headline, String subtitle})>[
            (
              headline: 'What should we explore next$who?',
              subtitle:
                  'Ask anything in Raw Model mode or flip to Agentic Mode for tools.',
            ),
            (
              headline: 'Fresh thread$who — drop a prompt to begin.',
              subtitle:
                  'Switch models anytime while keeping this conversation intact.',
            ),
            (
              headline: 'Ready when you are$who.',
              subtitle:
                  'Attach files, speak aloud, or start straight from a rough idea.',
            ),
            (
              headline: 'Clean slate$who — where should we start?',
              subtitle:
                  'Brainstorm, draft, analyze, or trigger live workspace tools.',
            ),
            (
              headline: 'What are we figuring out$who?',
              subtitle:
                  'Start with a single question or bring full files into context.',
            ),
            (
              headline: 'New conversation, open runway$who.',
              subtitle:
                  'Use / actions, @ mentions, or natural language below.',
            ),
            (
              headline: 'Bring an idea or a tough question$who.',
              subtitle:
                  'Flip between direct answers and full agentic execution.',
            ),
            (
              headline: 'Clear desk, fresh context$who.',
              subtitle:
                  'Drop a prompt below and steer the thread wherever it needs to go.',
            ),
            (
              headline: 'What\'s first on the board$who?',
              subtitle:
                  'Compare approaches, refine drafts, or automate a task.',
            ),
            (
              headline: 'Ready for the first prompt$who.',
              subtitle:
                  'Your chat history stays saved across every model switch.',
            ),
            (
              headline: 'Let\'s sharpen an idea$who.',
              subtitle:
                  'Paste notes, attach folders, or start talking with voice mode.',
            ),
            (
              headline: 'Start anywhere$who.',
              subtitle:
                  'Direct reasoning or tool-assisted action — pick your pace below.',
            ),
          ];

    // Rotate cleanly without repeating any of the last 11 fallback picks.
    var idx = _fallbackVariantCursor % pairs.length;
    for (var tries = 0; tries < pairs.length; tries++) {
      final candidate = (_fallbackVariantCursor + tries) % pairs.length;
      if (!_recentFallbackIndices.contains(candidate)) {
        idx = candidate;
        break;
      }
    }
    _fallbackVariantCursor = (idx + 1) % pairs.length;
    _recentFallbackIndices.remove(idx);
    _recentFallbackIndices.add(idx);
    while (_recentFallbackIndices.length > 11) {
      _recentFallbackIndices.removeAt(0);
    }
    return pairs[idx];
  }

  bool get _isCacheableConversation => (widget.cacheKey ?? '').trim().isNotEmpty;

  String get _effectiveCacheKey =>
      '${widget.cacheKey ?? ''}|${widget.userName.trim()}|${widget.subjectName ?? ''}';

  @override
  void initState() {
    super.initState();
    _initGreeting();
  }

  @override
  void didUpdateWidget(covariant AnticChatWelcomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final generatorBecameAvailable =
        oldWidget.onGenerateGreeting == null &&
        widget.onGenerateGreeting != null;
    if (oldWidget.cacheKey != widget.cacheKey ||
        oldWidget.subjectName != widget.subjectName ||
        oldWidget.userName != widget.userName ||
        generatorBecameAvailable) {
      _cancel?.cancel('Welcome view updated');
      _typeTimer?.cancel();
      _initGreeting();
    }
  }

  void _initGreeting() {
    final dt = widget.now ?? DateTime.now();
    final fb = _nextFallbackPair(dt, widget.userName.trim());
    final fbH = fb.headline;
    final fbS = fb.subtitle;
    final key = _effectiveCacheKey;
    final cached = _isCacheableConversation ? _greetingCache[key] : null;
    if (cached != null && cached.headline.isNotEmpty) {
      _generating = false;
      _streamingLive = false;
      _headline = cached.headline;
      _subtitle = cached.subtitle;
      _targetHeadline = cached.headline;
      _targetSubtitle = cached.subtitle;
      _visibleTotal = cached.headline.length + cached.subtitle.length;
      return;
    }
    final gen = widget.onGenerateGreeting;
    if (gen == null) {
      _generating = false;
      _streamingLive = false;
      if (_isCacheableConversation) {
        _greetingCache[key] = (headline: fbH, subtitle: fbS);
      }
      _startTypewriter(fbH, fbS);
      return;
    }
    _generating = true;
    _streamingLive = true;
    _syncPulse();
    _headline = '';
    _subtitle = '';
    final token = CancelToken();
    _cancel = token;
    unawaited(() async {
      final produced = await gen(token, (h, s) {
        if (!mounted || token.isCancelled) return;
        setState(() {
          _generating = false;
          _streamingLive = true;
          _syncPulse();
          _headline = h;
          _subtitle = s;
        });
      });
      if (!mounted || token.isCancelled) return;
      if (produced != null && produced.headline.isNotEmpty) {
        final finalSub = produced.subtitle.isNotEmpty ? produced.subtitle : fbS;
        if (_isCacheableConversation) {
          _greetingCache[key] = (headline: produced.headline, subtitle: finalSub);
        }
        setState(() {
          _generating = false;
          _streamingLive = false;
          _syncPulse();
          _headline = produced.headline;
          _subtitle = finalSub;
          _targetHeadline = produced.headline;
          _targetSubtitle = finalSub;
          _visibleTotal = produced.headline.length + finalSub.length;
        });
      } else {
        if (_isCacheableConversation) {
          _greetingCache[key] = (headline: fbH, subtitle: fbS);
        }
        setState(() {
          _generating = false;
          _streamingLive = false;
          _syncPulse();
        });
        _startTypewriter(fbH, fbS);
      }
    }());
  }

  void _startTypewriter(String h, String s) {
    _typeTimer?.cancel();
    _targetHeadline = h;
    _targetSubtitle = s;
    _visibleTotal = 0;
    _headline = '';
    _subtitle = '';
    final total = h.length + s.length;
    if (total == 0) return;
    _typeTimer = Timer.periodic(const Duration(milliseconds: 18), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_visibleTotal >= total) {
        t.cancel();
        return;
      }
      setState(() {
        _visibleTotal++;
        _headline = _targetHeadline.substring(
          0,
          _visibleTotal.clamp(0, _targetHeadline.length),
        );
        final subCount = (_visibleTotal - _targetHeadline.length).clamp(
          0,
          _targetSubtitle.length,
        );
        _subtitle = _targetSubtitle.substring(0, subCount);
      });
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
    final isTyping =
        _streamingLive ||
        (!_generating &&
            _visibleTotal < _targetHeadline.length + _targetSubtitle.length);
    final cursorOnHeadline = isTyping && _subtitle.isEmpty;
    final cursorOnSubtitle = isTyping && _subtitle.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: Gap.xl,
          vertical: Gap.lg,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: (constraints.maxWidth - Gap.xl * 2).clamp(
              0,
              double.infinity,
            ),
            minHeight: (constraints.maxHeight - Gap.lg * 2).clamp(
              0,
              double.infinity,
            ),
          ),
          child: Center(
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
                  if (_generating) ...[
                    AnimatedBuilder(
                      animation: _pulseCtrl,
                      builder: (_, _) => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(3, (i) {
                          final phase = (_pulseCtrl.value + i * 0.25) % 1.0;
                          final alpha =
                              0.28 + 0.65 * (1.0 - (phase - 0.5).abs() * 2);
                          return Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AnticColors.emerald.withValues(
                                alpha: alpha,
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: Gap.xs),
                    Text(
                      (widget.modelLabel ?? '').trim().isNotEmpty
                          ? 'Initiating ${widget.modelLabel!.trim()}…'
                          : 'Initiating model…',
                      key: const ValueKey('antic-chat-welcome-initiating'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0.2,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ]
                  else ...[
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
                          TextSpan(text: _headline),
                          if (cursorOnHeadline)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Container(
                                width: 2,
                                height: 18,
                                margin: const EdgeInsets.only(left: 2),
                                decoration: BoxDecoration(
                                  color: AnticColors.emerald.withValues(
                                    alpha: 0.8,
                                  ),
                                  borderRadius: BorderRadius.circular(1),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_subtitle.isNotEmpty) ...[
                      const SizedBox(height: Gap.xs),
                      RichText(
                        textAlign: TextAlign.center,
                        text: TextSpan(
                          style: TextStyle(
                            fontSize: 13,
                            color: AnticColors.textMuted,
                          ),
                          children: [
                            TextSpan(text: _subtitle),
                            if (cursorOnSubtitle)
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Container(
                                  width: 2,
                                  height: 13,
                                  margin: const EdgeInsets.only(left: 2),
                                  decoration: BoxDecoration(
                                    color: AnticColors.emerald.withValues(
                                      alpha: 0.7,
                                    ),
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Builds real `@mention` popup items from live workspace Agents, Models,
/// Knowledge files, and MCP servers so clicking `Add Context -> Mentions` or
/// typing `@` injects real workspace context cleanly.
List<AnticChatCommandItem> buildAnticMentionItems(
  List<AnticChatMentionRef> refs,
) {
  IconData iconForKind(String kind) => switch (kind) {
    'Agent' => Icons.smart_toy_outlined,
    'Model' => Icons.memory_rounded,
    'Knowledge' => Icons.description_outlined,
    'MCP' => Icons.hub_outlined,
    _ => Icons.alternate_email_rounded,
  };

  return [
    for (final r in refs)
      AnticChatCommandItem(
        id: 'mention-${r.kind.toLowerCase()}-${r.slug}',
        trigger: AnticChatTriggerKind.mention,
        name: '@${r.slug}',
        description: '${r.kind} · ${r.summary}',
        icon: iconForKind(r.kind),
        badge: r.kind,
        insertText: '@${r.slug} ',
        searchKeywords: [r.label, r.slug, r.kind],
      ),
  ];
}

/// Real cross-platform `Add Context -> Folder` picker:
/// - **Desktop**: opens the native OS directory chooser and builds a compact
///   structured tree summary (bounded to 80 entries, never loads binaries).
/// - **Web**: opens a live server folder browser backed by `GET /api/v1/fs/dirs`
///   (or manual folder path input) and returns the selected folder summary.
Future<({String name, String path, String summary})?>
showAnticFolderContextPicker({
  required BuildContext context,
  required NativeFilePicker filePicker,
  String? hostOrigin,
  String? authToken,
}) async {
  if (!kIsWeb) {
    final pickedPath = await filePicker.pickDirectory();
    if (pickedPath == null || pickedPath.trim().isEmpty) return null;
    final dir = Directory(pickedPath);
    if (!await dir.exists()) return null;
    final entries = <String>[];
    try {
      await for (final entity in dir.list(followLinks: false)) {
        final base = entity.path.split(Platform.pathSeparator).last;
        if (base.startsWith('.') && base != '.env.example') continue;
        final isDir = entity is Directory;
        entries.add(isDir ? '$base/' : base);
        if (isDir && entries.length < 70) {
          try {
            var subCount = 0;
            await for (final sub in entity.list(followLinks: false)) {
              final subName = sub.path.split(Platform.pathSeparator).last;
              entries.add(
                '  $base/${sub is Directory ? '$subName/' : subName}',
              );
              subCount++;
              if (subCount >= 8 || entries.length >= 80) break;
            }
          } catch (_) {}
        }
        if (entries.length >= 80) break;
      }
    } catch (_) {}
    final folderName =
        pickedPath
            .replaceAll('\\', '/')
            .split('/')
            .where((s) => s.isNotEmpty)
            .lastOrNull ??
        pickedPath;
    final summary = StringBuffer()
      ..writeln('Folder: $folderName')
      ..writeln('Path: $pickedPath')
      ..writeln('Entries (${entries.length}):')
      ..writeAll(entries.map((e) => '- $e\n'));
    return (name: folderName, path: pickedPath, summary: summary.toString());
  }

  // Web: live server folder browser via GET /api/v1/fs/dirs (with manual path fallback)
  final origin = (hostOrigin ?? '').trim().replaceAll(RegExp(r'/+$'), '');
  final pathCtrl = TextEditingController();
  List<String> dirs = const [];
  String currentDir = '';
  String? loadErr;
  var loading = origin.isNotEmpty;

  Future<void> loadDir(StateSetter setSt, [String? target]) async {
    if (origin.isEmpty) return;
    setSt(() {
      loading = true;
      loadErr = null;
    });
    try {
      final res =
          await Dio(
            BaseOptions(
              receiveTimeout: const Duration(seconds: 8),
              validateStatus: (s) => s != null && s < 600,
            ),
          ).get<dynamic>(
            '$origin/api/v1/fs/dirs',
            queryParameters: (target != null && target.isNotEmpty)
                ? {'path': target}
                : null,
            options: Options(
              headers: {
                'Accept': 'application/json',
                if (authToken != null && authToken.isNotEmpty)
                  'Authorization': 'Bearer $authToken',
              },
            ),
          );
      if (res.statusCode == 200 && res.data is Map) {
        final m = res.data as Map;
        final cur = m['current']?.toString() ?? '';
        final rawDirs = (m['directories'] as List<dynamic>? ?? const [])
            .map((e) => e is Map ? (e['path']?.toString() ?? '') : e.toString())
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
        setSt(() {
          currentDir = cur;
          pathCtrl.text = cur;
          dirs = rawDirs;
          loading = false;
        });
      } else {
        setSt(() {
          loadErr = 'Enter a folder path manually or browse host directories.';
          loading = false;
        });
      }
    } catch (_) {
      setSt(() {
        loadErr = 'Enter a workspace folder path to attach its context.';
        loading = false;
      });
    }
  }

  final picked = await showDialog<({String name, String path, String summary})>(
    context: context,
    builder: (ctx) {
      var initialized = false;
      return StatefulBuilder(
        builder: (ctx, setSt) {
          AnticColors.of(ctx);
          if (!initialized) {
            initialized = true;
            if (origin.isNotEmpty) {
              unawaited(loadDir(setSt));
            }
          }
          return AlertDialog(
            backgroundColor: AnticColors.obsidian,
            title: Text(
              'Add Folder Context',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AnticColors.textPrimary,
              ),
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: pathCtrl,
                    decoration: InputDecoration(
                      labelText: 'Folder path',
                      hintText: '/path/to/folder or workspace subfolder',
                      suffixIcon: origin.isNotEmpty
                          ? IconButton(
                              tooltip: 'Browse path',
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              onPressed: () => unawaited(
                                loadDir(setSt, pathCtrl.text.trim()),
                              ),
                            )
                          : null,
                    ),
                  ),
                  if (loadErr != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      loadErr!,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ],
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  else if (dirs.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 200),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: dirs.length,
                        itemBuilder: (_, i) {
                          final d = dirs[i];
                          final base =
                              d
                                  .replaceAll('\\', '/')
                                  .split('/')
                                  .where((s) => s.isNotEmpty)
                                  .lastOrNull ??
                              d;
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              Icons.folder_outlined,
                              size: 16,
                              color: AnticColors.emerald,
                            ),
                            title: Text(
                              base,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AnticColors.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              d,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AnticColors.textMuted,
                              ),
                            ),
                            onTap: () => unawaited(loadDir(setSt, d)),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final chosen = pathCtrl.text.trim().isNotEmpty
                      ? pathCtrl.text.trim()
                      : currentDir;
                  if (chosen.isEmpty) return;
                  final name =
                      chosen
                          .replaceAll('\\', '/')
                          .split('/')
                          .where((s) => s.isNotEmpty)
                          .lastOrNull ??
                      chosen;
                  final buf = StringBuffer()
                    ..writeln('Folder: $name')
                    ..writeln('Path: $chosen');
                  if (dirs.isNotEmpty) {
                    buf.writeln('Subfolders (${dirs.length}):');
                    for (final d in dirs.take(40)) {
                      buf.writeln('- $d');
                    }
                  }
                  Navigator.of(ctx)
                      .pop((name: name, path: chosen, summary: buf.toString()));
                },
                child: const Text('Attach Folder'),
              ),
            ],
          );
        },
      );
    },
  );
  pathCtrl.dispose();
  return picked;
}

/// Real `Add Context -> Web` dialog: fetches a live HTTP/HTTPS webpage (via
/// `POST /api/v1/proxy/fetch-url` on Web or `Dio` directly on Desktop) and
/// extracts clean readable text to attach into chat context, OR inserts `/web `
/// for live web search.
Future<({String url, String title, String text, bool insertWebCommand})?>
showAnticWebContextDialog({
  required BuildContext context,
  String? hostOrigin,
  String? authToken,
}) async {
  final urlCtrl = TextEditingController();
  String? err;
  var fetching = false;

  final res =
      await showDialog<
        ({String url, String title, String text, bool insertWebCommand})
      >(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSt) {
            AnticColors.of(ctx);
            Future<void> doFetch() async {
              var raw = urlCtrl.text.trim();
              if (raw.isEmpty) return;
              if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
                raw = 'https://$raw';
              }
              final uri = Uri.tryParse(raw);
              if (uri == null || uri.host.isEmpty) {
                setSt(() => err = 'Enter a valid http:// or https:// URL.');
                return;
              }
              setSt(() {
                fetching = true;
                err = null;
              });
              try {
                final dio = Dio(
                  BaseOptions(
                    receiveTimeout: const Duration(seconds: 20),
                    validateStatus: (s) => s != null && s < 600,
                  ),
                );
                final origin = (hostOrigin ?? '').trim().replaceAll(
                  RegExp(r'/+$'),
                  '',
                );
                if (kIsWeb && origin.isNotEmpty) {
                  final r = await dio.post<dynamic>(
                    '$origin/api/v1/proxy/fetch-url',
                    data: {'url': raw},
                    options: Options(
                      headers: {
                        'Content-Type': 'application/json',
                        if (authToken != null && authToken.isNotEmpty)
                          'Authorization': 'Bearer $authToken',
                      },
                    ),
                  );
                  if (r.statusCode == 200 &&
                      r.data is Map &&
                      r.data['ok'] == true) {
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop((
                        url: raw,
                        title: (r.data['title']?.toString() ?? uri.host).trim(),
                        text: (r.data['text']?.toString() ?? '').trim(),
                        insertWebCommand: false,
                      ));
                    }
                    return;
                  }
                  final msg = r.data is Map
                      ? (r.data['error']?.toString() ?? 'HTTP ${r.statusCode}')
                      : 'HTTP ${r.statusCode}';
                  throw Exception(msg);
                } else {
                  const maxBytes = 512 * 1024;
                  final r = await dio.get<ResponseBody>(
                    raw,
                    options: Options(
                      responseType: ResponseType.stream,
                      headers: const {'User-Agent': 'ANTIC-WebContext/1.0'},
                    ),
                  );
                  final bytes = <int>[];
                  final bodyStream = r.data?.stream;
                  if (bodyStream != null) {
                    await for (final chunk in bodyStream) {
                      final remaining = maxBytes - bytes.length;
                      if (remaining <= 0) break;
                      if (chunk.length <= remaining) {
                        bytes.addAll(chunk);
                      } else {
                        bytes.addAll(chunk.sublist(0, remaining));
                        break;
                      }
                    }
                  }
                  final html = utf8.decode(bytes, allowMalformed: true);
                  final titleMatch = RegExp(
                    r'<title[^>]*>([\s\S]*?)</title>',
                    caseSensitive: false,
                  ).firstMatch(html);
                  final title =
                      titleMatch
                          ?.group(1)
                          ?.replaceAll(RegExp(r'\s+'), ' ')
                          .trim() ??
                      uri.host;
                  final cleaned = html
                      .replaceAll(
                        RegExp(
                          r'<script[\s\S]*?</script>',
                          caseSensitive: false,
                        ),
                        ' ',
                      )
                      .replaceAll(
                        RegExp(r'<style[\s\S]*?</style>', caseSensitive: false),
                        ' ',
                      )
                      .replaceAll(RegExp(r'<[^>]+>'), ' ')
                      .replaceAll(RegExp(r'\s+'), ' ')
                      .trim();
                  final excerpt = cleaned.length > 12000
                      ? '${cleaned.substring(0, 12000)}…'
                      : cleaned;
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop((
                      url: raw,
                      title: title,
                      text: excerpt,
                      insertWebCommand: false,
                    ));
                  }
                }
              } catch (e) {
                if (ctx.mounted) {
                  setSt(() {
                    fetching = false;
                    err = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              }
            }

            return AlertDialog(
              backgroundColor: AnticColors.obsidian,
              title: Text(
                'Add Web Context',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.textPrimary,
                ),
              ),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: urlCtrl,
                      autofocus: true,
                      onSubmitted: (_) => unawaited(doFetch()),
                      decoration: const InputDecoration(
                        labelText: 'Webpage URL',
                        hintText: 'https://docs.example.com/guide',
                      ),
                    ),
                    if (err != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        err!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AnticColors.danger,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      'Fetches and extracts readable page text into chat context, or start a live /web search.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: fetching
                      ? null
                      : () => Navigator.of(ctx).pop((
                          url: '',
                          title: '',
                          text: '',
                          insertWebCommand: true,
                        )),
                  child: const Text('Use /web Search'),
                ),
                TextButton(
                  onPressed: fetching ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: fetching ? null : () => unawaited(doFetch()),
                  child: fetching
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Fetch & Attach'),
                ),
              ],
            );
          },
        ),
      );
  urlCtrl.dispose();
  return res;
}
