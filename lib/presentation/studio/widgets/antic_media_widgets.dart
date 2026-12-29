import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../domain/model/interaction_contract.dart';
import 'antic_local_file_image.dart';

/// Shared animated aurora-gradient placeholder box displayed inline in chat
/// (Model Playground Raw/Agentic, Dedicated Image/Video Models, AND Agent
/// Studio Chat) while an image or video is being generated.
/// When a provider streams progressive partial frames (e.g. OpenAI Responses
/// `response.image_generation_call.partial_image`), displays a soft blurred
/// live preview underneath the drifting emerald aurora mist.
class AnticMediaGenerationCard extends StatefulWidget {
  const AnticMediaGenerationCard({
    super.key,
    required this.statusText,
    this.isVideo = false,
    this.aspectRatio = 1.0,
    this.partialBase64,
  });

  final String statusText;
  final bool isVideo;
  final double aspectRatio;
  final String? partialBase64;

  @override
  State<AnticMediaGenerationCard> createState() =>
      _AnticMediaGenerationCardState();
}

class _AnticMediaGenerationCardState extends State<AnticMediaGenerationCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Uint8List? _partialBytes;
  String? _lastPartialB64;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6500),
    )..repeat();
    _decodePartial();
  }

  @override
  void didUpdateWidget(covariant AnticMediaGenerationCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.partialBase64 != _lastPartialB64) {
      _decodePartial();
    }
  }

  void _decodePartial() {
    _lastPartialB64 = widget.partialBase64;
    final b64 = widget.partialBase64?.trim() ?? '';
    if (b64.isEmpty) {
      _partialBytes = null;
      return;
    }
    try {
      _partialBytes = base64Decode(b64);
    } catch (_) {
      _partialBytes = null;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  double? _extractProgress(String text) {
    final m = RegExp(r'\((\d{1,3})%\)').firstMatch(text);
    if (m == null) return null;
    final pct = int.tryParse(m.group(1) ?? '');
    if (pct == null) return null;
    return (pct / 100.0).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final ratio = widget.aspectRatio.clamp(0.55, 1.85);
    final width = ratio >= 1.0 ? 340.0 : (340.0 * ratio).clamp(210.0, 340.0);
    final height = (width / ratio).clamp(190.0, 360.0);
    final progress = _extractProgress(widget.statusText);
    final cleanLabel = widget.statusText
        .replaceAll(RegExp(r'\s*\(\d{1,3}%\)'), '')
        .trim();

    return SelectionContainer.disabled(
      child: AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final theta = _ctrl.value * 2 * pi;
        final orb1 = Alignment(
          cos(theta) * 0.65,
          0.15 + sin(theta) * 0.55,
        );
        final orb2 = Alignment(
          cos(theta + pi) * 0.60,
          -0.10 + sin(theta + pi) * 0.50,
        );

        return Container(
          key: const ValueKey('media-generation-loading-canvas'),
          width: width,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: AnticColors.obsidian,
            border: Border.all(
              color: AnticColors.hairline.withValues(alpha: 0.7),
            ),
          ),
          child: Stack(
            children: [
              if (_partialBytes != null)
                Positioned.fill(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Opacity(
                      opacity: 0.72,
                      child: Image.memory(
                        _partialBytes!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: orb1,
                      radius: 0.95,
                      colors: [
                        AnticColors.emerald.withValues(alpha: 0.36),
                        AnticColors.emerald.withValues(alpha: 0.12),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.50, 1.0],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: orb2,
                      radius: 0.85,
                      colors: [
                        AnticColors.emerald.withValues(alpha: 0.24),
                        AnticColors.emerald.withValues(alpha: 0.06),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: Icon(
                  widget.isVideo
                      ? Icons.movie_creation_outlined
                      : Icons.image_outlined,
                  size: 16,
                  color: AnticColors.textPrimary.withValues(alpha: 0.75),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Row(
                  children: [
                    if (progress != null)
                      Text(
                        '${(progress * 100).round()}%',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.textPrimary,
                        ),
                      )
                    else
                      Expanded(
                        child: Text(
                          cleanLabel.isEmpty ? 'Generating image…' : cleanLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.textPrimary,
                          ),
                        ),
                      ),
                    if (progress != null && cleanLabel.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          cleanLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AnticColors.textSecondary.withValues(
                              alpha: 0.85,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
    );
  }
}

/// Shared inline image card rendered inside Agent Studio Chat and Model
/// Playground for any image produced natively by an LLM (ChatGPT Responses
/// API, Gemini Image, OpenRouter) or by the `generate_media` tool.
class AnticInlineGeneratedImageCard extends StatefulWidget {
  const AnticInlineGeneratedImageCard({
    super.key,
    required this.image,
  });

  final AnticGeneratedImage image;

  @override
  State<AnticInlineGeneratedImageCard> createState() =>
      _AnticInlineGeneratedImageCardState();
}

class _AnticInlineGeneratedImageCardState
    extends State<AnticInlineGeneratedImageCard> {
  Uint8List? _decodedBytes;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(covariant AnticInlineGeneratedImageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image.base64Data != widget.image.base64Data) {
      _decode();
    }
  }

  void _decode() {
    final b64 = widget.image.base64Data?.trim() ?? '';
    if (b64.isEmpty) {
      _decodedBytes = null;
      return;
    }
    try {
      final clean = b64.contains(',') ? b64.split(',').last.trim() : b64;
      _decodedBytes = base64Decode(clean);
    } catch (_) {
      _decodedBytes = null;
    }
  }

  Widget _buildImageWidget({BoxFit fit = BoxFit.cover}) {
    if (_decodedBytes != null) {
      return Image.memory(
        _decodedBytes!,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _brokenPlaceholder(),
      );
    }
    final fp = widget.image.filePath?.trim() ?? '';
    if (!kIsWeb && fp.isNotEmpty) {
      final local = buildLocalFileImageWidget(fp, fit: fit);
      if (local != null) return local;
    }
    final url = widget.image.url?.trim() ?? '';
    if (url.isNotEmpty) {
      return Image.network(
        url,
        fit: fit,
        errorBuilder: (_, _, _) => _brokenPlaceholder(),
      );
    }
    return _brokenPlaceholder();
  }

  Widget _brokenPlaceholder() => Container(
    height: 160,
    color: AnticColors.surfaceInput,
    alignment: Alignment.center,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.broken_image_outlined, color: AnticColors.textMuted),
        const SizedBox(height: 6),
        Text(
          'Image unavailable',
          style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
        ),
      ],
    ),
  );

  void _openLightbox(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: _buildImageWidget(fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                tooltip: 'Close preview',
                style: IconButton.styleFrom(
                  backgroundColor: AnticColors.obsidian.withValues(alpha: 0.85),
                ),
                icon: Icon(Icons.close_rounded, color: AnticColors.textPrimary),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final caption = widget.image.revisedPrompt.trim().isNotEmpty
        ? widget.image.revisedPrompt.trim()
        : widget.image.modelName.trim();

    return Container(
      key: const ValueKey('antic-inline-generated-image'),
      constraints: const BoxConstraints(maxWidth: 420),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: AnticColors.surfaceRaised,
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => _openLightbox(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: 160,
                  maxHeight: 380,
                ),
                child: _buildImageWidget(fit: BoxFit.cover),
              ),
            ),
          ),
          if (caption.isNotEmpty || widget.image.filePath != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 13,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      caption.isNotEmpty
                          ? caption
                          : (widget.image.filePath ?? 'Generated image'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ),
                  if (caption.isNotEmpty)
                    IconButton(
                      tooltip: 'Copy prompt',
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(4),
                      icon: Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: AnticColors.textMuted,
                      ),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: caption));
                      },
                    ),
                  IconButton(
                    tooltip: 'Open full size',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    icon: Icon(
                      Icons.open_in_full_rounded,
                      size: 14,
                      color: AnticColors.textMuted,
                    ),
                    onPressed: () => _openLightbox(context),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
