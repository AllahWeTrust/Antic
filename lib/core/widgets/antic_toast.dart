import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/antic_colors.dart';

enum AnticToastKind { error, warning, info, success }

/// Always-visible floating overlay notification popup (independent of scroll
/// position) with human-friendly error sanitization.
///
/// Ensures users never miss an error that occurred off-screen in a scrolled
/// panel, settings page, or chat view.
abstract final class AnticToast {
  static OverlayEntry? _activeEntry;
  static String? _lastMessage;
  static DateTime? _lastShownAt;

  /// Converts raw Dio / socket / OS exceptions into concise, human-readable
  /// messages suitable for end users.
  static String humanizeError(String raw) {
    var msg = raw.trim();
    if (msg.isEmpty) return 'Something went wrong.';

    // Strip noisy stack / library boilerplate.
    msg = msg.replaceAll(
      RegExp(
        r'This indicates an error which most likely cannot be solved by the library\.?',
        caseSensitive: false,
      ),
      '',
    );
    msg = msg.replaceAll(
      RegExp(r'^DioException\s*\[[^\]]*\]:\s*', caseSensitive: false),
      '',
    );
    msg = msg.replaceAll(
      RegExp(r'^Exception:\s*', caseSensitive: false),
      '',
    );
    msg = msg.replaceAll(
      RegExp(r'The connection errored:\s*', caseSensitive: false),
      '',
    );
    msg = msg.replaceAll(RegExp(r'\s+'), ' ').trim();

    final low = msg.toLowerCase();
    final isConnRefused =
        low.contains('connection refused') ||
        low.contains('refusé la connexion') ||
        low.contains('refuse la connexion') ||
        low.contains('failed host lookup') ||
        low.contains('errno = 1225') ||
        low.contains('errno = 111');

    if (isConnRefused) {
      if (low.contains(':18432') || low.contains('voxcpm')) {
        return 'VoxCPM2 is not running yet. Click Install & Start (or wait for installation to finish) in Workspace → Voice & Speech.';
      }
      if (low.contains(':18430') || low.contains('whisper')) {
        return 'Whisper Large V3 is not running yet. Click Install & Start in Workspace → Voice & Speech.';
      }
      if (low.contains(':18433') || low.contains('seamless')) {
        return 'SeamlessM4T v2 is not running yet. Click Install & Start in Workspace → Voice & Speech.';
      }
      if (low.contains(':11434') || low.contains('ollama')) {
        return 'Ollama is not running yet. Start Ollama from Workspace → Self-Managed Host Engines.';
      }
      if (low.contains(':8188') || low.contains('comfy')) {
        return 'ComfyUI is not running yet. Start ComfyUI from Workspace → Self-Managed Host Engines.';
      }
      // Trim raw socket details after the endpoint URL.
      final idx = msg.indexOf(': Le système');
      if (idx > 0) msg = '${msg.substring(0, idx)} (service is not running).';
      final idx2 = msg.indexOf(': Connection refused');
      if (idx2 > 0) msg = '${msg.substring(0, idx2)} (service is not running).';
    }

    if (low.contains('receive timeout') || low.contains('timed out')) {
      return 'The request timed out while waiting for a response. If this model is loading for the first time, give it a moment and try again.';
    }

    // Keep toast copy scannable.
    if (msg.length > 260) {
      msg = '${msg.substring(0, 257)}…';
    }
    return msg;
  }

  static void showError(
    BuildContext context,
    String message, {
    String title = 'Error',
    Duration duration = const Duration(seconds: 7),
    VoidCallback? onDismiss,
  }) => show(
    context,
    humanizeError(message),
    title: title,
    kind: AnticToastKind.error,
    duration: duration,
    onDismiss: onDismiss,
  );

  static void showWarning(
    BuildContext context,
    String message, {
    String title = 'Notice',
    Duration duration = const Duration(seconds: 6),
    VoidCallback? onDismiss,
  }) => show(
    context,
    humanizeError(message),
    title: title,
    kind: AnticToastKind.warning,
    duration: duration,
    onDismiss: onDismiss,
  );

  static void showInfo(
    BuildContext context,
    String message, {
    String title = 'Info',
    Duration duration = const Duration(seconds: 4),
    VoidCallback? onDismiss,
  }) => show(
    context,
    message.trim(),
    title: title,
    kind: AnticToastKind.info,
    duration: duration,
    onDismiss: onDismiss,
  );

  static void show(
    BuildContext context,
    String message, {
    required String title,
    required AnticToastKind kind,
    Duration duration = const Duration(seconds: 6),
    VoidCallback? onDismiss,
  }) {
    final clean = message.trim();
    if (clean.isEmpty) return;
    final now = DateTime.now();
    if (_lastMessage == clean &&
        _lastShownAt != null &&
        now.difference(_lastShownAt!).inMilliseconds < 1200 &&
        _activeEntry != null) {
      return;
    }

    OverlayState? overlay;
    try {
      overlay = Overlay.maybeOf(context, rootOverlay: true);
    } catch (_) {
      overlay = null;
    }
    if (overlay == null) return;

    dismiss();
    _lastMessage = clean;
    _lastShownAt = now;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _AnticToastOverlay(
        title: title,
        message: clean,
        kind: kind,
        duration: duration,
        onDismiss: () {
          if (_activeEntry == entry) {
            dismiss();
          } else {
            try {
              entry.remove();
            } catch (_) {}
          }
          onDismiss?.call();
        },
      ),
    );
    _activeEntry = entry;
    overlay.insert(entry);
  }

  static void dismiss() {
    try {
      _activeEntry?.remove();
    } catch (_) {}
    _activeEntry = null;
  }
}

class _AnticToastOverlay extends StatefulWidget {
  const _AnticToastOverlay({
    required this.title,
    required this.message,
    required this.kind,
    required this.duration,
    required this.onDismiss,
  });

  final String title;
  final String message;
  final AnticToastKind kind;
  final Duration duration;
  final VoidCallback onDismiss;

  @override
  State<_AnticToastOverlay> createState() => _AnticToastOverlayState();
}

class _AnticToastOverlayState extends State<_AnticToastOverlay> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, () {
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final mq = MediaQuery.of(context);
    final isNarrow = mq.size.width < 560;
    final accent = switch (widget.kind) {
      AnticToastKind.error => AnticColors.danger,
      AnticToastKind.warning => AnticColors.heritageGold,
      AnticToastKind.success => AnticColors.emerald,
      AnticToastKind.info => AnticColors.softEmerald,
    };
    final icon = switch (widget.kind) {
      AnticToastKind.error => Icons.error_outline_rounded,
      AnticToastKind.warning => Icons.warning_amber_rounded,
      AnticToastKind.success => Icons.check_circle_outline_rounded,
      AnticToastKind.info => Icons.info_outline_rounded,
    };

    return Positioned(
      top: mq.padding.top + 56,
      right: isNarrow ? 12 : 20,
      left: isNarrow ? 12 : null,
      child: Material(
        color: Colors.transparent,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          builder: (_, t, child) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, (1 - t) * -10),
              child: child,
            ),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isNarrow ? mq.size.width - 24 : 420,
            ),
            child: Container(
              key: const ValueKey('antic-floating-toast-popup'),
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              decoration: BoxDecoration(
                color: AnticColors.surfaceRaised,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: accent.withValues(alpha: 0.65),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AnticColors.shadow.withValues(alpha: 0.36),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(icon, size: 18, color: accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.message,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: AnticColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Dismiss notification',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 26,
                      minHeight: 26,
                    ),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: AnticColors.textMuted,
                    ),
                    onPressed: widget.onDismiss,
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
