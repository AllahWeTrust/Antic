import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';

/// ChatGPT-style live voice composer bar:
/// - Real-time streaming transcription text above
/// - Left Cancel (`×`) button
/// - Center real-time scrolling audio waveform driven by live mic amplitude
/// - Right Stop (`■`, keep text in editor) and optional Send (`↑`, stop & send)
class LiveVoiceBar extends StatelessWidget {
  const LiveVoiceBar({
    super.key,
    required this.liveTranscript,
    required this.audioLevels,
    required this.onCancel,
    required this.onStop,
    this.onSend,
  });

  final String liveTranscript;
  final List<double> audioLevels;
  final VoidCallback onCancel;
  final VoidCallback onStop;
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AnticColors.emeraldLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              liveTranscript.isEmpty ? 'Listening…' : liveTranscript,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: liveTranscript.isEmpty
                    ? AnticColors.textMuted
                    : AnticColors.textPrimary,
              ),
            ),
          ),
          Row(
            children: [
              _CircleActionBtn(
                tooltip: 'Cancel voice input',
                icon: Icons.close_rounded,
                background: AnticColors.surfaceRaised,
                foreground: AnticColors.textSecondary,
                borderColor: AnticColors.hairline,
                onTap: onCancel,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 28,
                  child: CustomPaint(
                    painter: _LiveWaveformPainter(
                      levels: audioLevels,
                      activeColor: AnticColors.emerald,
                      idleColor: AnticColors.textMuted.withValues(alpha: 0.4),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _CircleActionBtn(
                tooltip: 'Stop & edit text',
                icon: Icons.stop_rounded,
                background: AnticColors.surfaceRaised,
                foreground: AnticColors.textPrimary,
                borderColor: AnticColors.hairline,
                onTap: onStop,
              ),
              if (onSend != null) ...[
                const SizedBox(width: 6),
                _CircleActionBtn(
                  tooltip: 'Stop & send message',
                  icon: Icons.arrow_upward_rounded,
                  background: AnticColors.emerald,
                  foreground: AnticColors.onPrimary,
                  borderColor: AnticColors.emerald,
                  onTap: onSend!,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CircleActionBtn extends StatelessWidget {
  const _CircleActionBtn({
    required this.tooltip,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.borderColor,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: background,
            shape: BoxShape.circle,
            border: Border.all(color: borderColor),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 16, color: foreground),
        ),
      ),
    );
  }
}

class _LiveWaveformPainter extends CustomPainter {
  const _LiveWaveformPainter({
    required this.levels,
    required this.activeColor,
    required this.idleColor,
  });

  final List<double> levels;
  final Color activeColor;
  final Color idleColor;

  @override
  void paint(Canvas canvas, Size size) {
    const barW = 2.5;
    const gap = 3.0;
    const step = barW + gap;
    final totalSlots = math.max(1, (size.width / step).floor());
    final midY = size.height / 2;

    final activePaint = Paint()
      ..color = activeColor
      ..strokeWidth = barW
      ..strokeCap = StrokeCap.round;
    final idlePaint = Paint()
      ..color = idleColor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final startOffset = math.max(0, totalSlots - levels.length);
    for (var i = 0; i < totalSlots; i++) {
      final x = i * step + barW / 2;
      final levelIdx = i - startOffset;
      if (levelIdx < 0 || levelIdx >= levels.length) {
        canvas.drawCircle(Offset(x, midY), 1.0, idlePaint);
      } else {
        final amp = levels[levelIdx].clamp(0.0, 1.0);
        if (amp < 0.04) {
          canvas.drawCircle(Offset(x, midY), 1.0, idlePaint);
        } else {
          final halfH = math.max(2.0, amp * (size.height * 0.46));
          canvas.drawLine(
            Offset(x, midY - halfH),
            Offset(x, midY + halfH),
            activePaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LiveWaveformPainter old) =>
      !listEquals(old.levels, levels) || old.activeColor != activeColor;
}
