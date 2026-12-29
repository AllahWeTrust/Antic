import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../../application/speech/workspace_speech_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../domain/speech/speech_routing.dart';
import 'shared_chat_widgets.dart';

/// ChatGPT-style live voice dictation composer bar (Image 1):
/// - Real-time streaming transcription text above
/// - Left Cancel (`×`) circle button
/// - Center full-width dotted baseline + live vertical audio waveform bars
/// - Right Stop (`■`, keep text in editor) and accent Send (`↑`, stop & send)
class LiveVoiceBar extends StatelessWidget {
  const LiveVoiceBar({
    super.key,
    required this.liveTranscript,
    this.confirmedTranscript = '',
    this.interimTranscript = '',
    required this.audioLevels,
    required this.onCancel,
    required this.onStop,
    this.onSend,
    this.detectedLanguage = '',
    this.sttDebugMeta,
  });

  final String liveTranscript;
  final String confirmedTranscript;
  final String interimTranscript;
  final List<double> audioLevels;
  final VoidCallback onCancel;
  final VoidCallback onStop;
  final VoidCallback? onSend;
  final String detectedLanguage;
  final ActiveSttTranscriptionMeta? sttDebugMeta;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Container(
      key: const ValueKey('antic-live-voice-bar'),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AnticColors.hairline),
        boxShadow: [
          BoxShadow(
            color: AnticColors.shadow.withValues(alpha: 0.14),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: (confirmedTranscript.isNotEmpty ||
                          interimTranscript.isNotEmpty)
                      ? Text.rich(
                          TextSpan(
                            style: const TextStyle(fontSize: 13.5, height: 1.4),
                            children: [
                              if (confirmedTranscript.isNotEmpty)
                                TextSpan(
                                  text: confirmedTranscript,
                                  style: TextStyle(
                                    color: AnticColors.textPrimary,
                                  ),
                                ),
                              if (confirmedTranscript.isNotEmpty &&
                                  interimTranscript.isNotEmpty)
                                const TextSpan(text: ' '),
                              if (interimTranscript.isNotEmpty)
                                TextSpan(
                                  text: interimTranscript,
                                  style: TextStyle(
                                    color: AnticColors.textMuted,
                                  ),
                                ),
                            ],
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        )
                      : Text(
                          liveTranscript.isEmpty
                              ? 'Listening…'
                              : liveTranscript,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.4,
                            color: AnticColors.textMuted,
                          ),
                        ),
                ),
                if (sttDebugMeta != null) ...[
                  const SizedBox(width: 8),
                  AnticSttDebugTag(meta: sttDebugMeta!, isActive: true),
                ],
                if (detectedLanguage.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  _DetectedLangBadge(lang: detectedLanguage),
                ],
              ],
            ),
          ),
          Row(
            children: [
              _CircleActionBtn(
                key: const ValueKey('voice-dictate-cancel'),
                tooltip: 'Cancel dictation',
                icon: Icons.close_rounded,
                background: AnticColors.surfaceInput,
                foreground: AnticColors.textSecondary,
                borderColor: AnticColors.hairline,
                onTap: onCancel,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: CustomPaint(
                    painter: _LiveWaveformPainter(
                      levels: audioLevels,
                      activeColor: AnticColors.textSecondary,
                      peakColor: AnticColors.emerald,
                      idleColor: AnticColors.textMuted.withValues(alpha: 0.38),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _CircleActionBtn(
                key: const ValueKey('voice-dictate-stop'),
                tooltip: 'Stop & edit text',
                icon: Icons.stop_rounded,
                background: AnticColors.surfaceInput,
                foreground: AnticColors.textPrimary,
                borderColor: AnticColors.hairline,
                onTap: onStop,
              ),
              if (onSend != null) ...[
                const SizedBox(width: 8),
                _CircleActionBtn(
                  key: const ValueKey('voice-dictate-send'),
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

/// ChatGPT-style Autonomous Live Voice Conversation Dock (Image 2):
/// - Animated organic glowing [AnticVoiceOrb] centered above the composer pill
/// - Live status / transcript indicator (Listening / Thinking / Speaking —
///   speak anytime to interrupt / Muted)
/// - Bottom `+ Type` pill composer with Mute/Unmute mic toggle and circular
///   accent End (`×`) button so the user can speak hands-free OR type anytime.
class AnticLiveVoiceDock extends StatefulWidget {
  const AnticLiveVoiceDock({
    super.key,
    required this.phase,
    required this.muted,
    required this.liveTranscript,
    required this.audioLevels,
    required this.controller,
    required this.onToggleMute,
    required this.onEndSession,
    required this.onSendTyped,
    this.onAttach,
    this.detectedLanguage = '',
    this.playbackDebugMeta,
    this.sttDebugMeta,
  });

  final VoiceSessionPhase phase;
  final bool muted;
  final String liveTranscript;
  final List<double> audioLevels;
  final TextEditingController controller;
  final VoidCallback onToggleMute;
  final VoidCallback onEndSession;
  final VoidCallback onSendTyped;
  final VoidCallback? onAttach;
  final String detectedLanguage;
  final ActiveTtsPlaybackMeta? playbackDebugMeta;
  final ActiveSttTranscriptionMeta? sttDebugMeta;

  @override
  State<AnticLiveVoiceDock> createState() => _AnticLiveVoiceDockState();
}

class _AnticLiveVoiceDockState extends State<AnticLiveVoiceDock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _orbCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final recentAmp = widget.audioLevels.isEmpty
        ? 0.0
        : widget.audioLevels
            .skip(math.max(0, widget.audioLevels.length - 4))
            .fold<double>(0.0, (a, b) => a > b ? a : b);

    final statusLabel = switch (widget.phase) {
      VoiceSessionPhase.listening => widget.liveTranscript.isNotEmpty
          ? widget.liveTranscript
          : 'Listening…',
      VoiceSessionPhase.thinking => 'Thinking… · speak anytime to interrupt',
      VoiceSessionPhase.speaking => 'Speaking · speak anytime to interrupt',
      VoiceSessionPhase.muted => 'Microphone muted',
      VoiceSessionPhase.off => '',
    };

    return Column(
      key: const ValueKey('antic-live-voice-dock'),
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 6),
        AnimatedBuilder(
          animation: _orbCtrl,
          builder: (_, _) => AnticVoiceOrb(
            phase: widget.phase,
            progress: _orbCtrl.value,
            amplitude: recentAmp,
          ),
        ),
        if (statusLabel.isNotEmpty) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 4,
              children: [
                if (widget.detectedLanguage.isNotEmpty)
                  _DetectedLangBadge(lang: widget.detectedLanguage),
                Text(
                  statusLabel,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: widget.liveTranscript.isNotEmpty
                        ? AnticColors.textPrimary
                        : AnticColors.textMuted,
                  ),
                ),
                if (widget.playbackDebugMeta != null &&
                    widget.phase == VoiceSessionPhase.speaking)
                  AnticTtsPlaybackDebugTag(
                    meta: widget.playbackDebugMeta!,
                    isActive: true,
                  ),
                if (widget.sttDebugMeta != null &&
                    widget.phase == VoiceSessionPhase.listening)
                  AnticSttDebugTag(
                    meta: widget.sttDebugMeta!,
                    isActive: true,
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AnticColors.surfaceRaised,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: AnticColors.hairline),
            boxShadow: [
              BoxShadow(
                color: AnticColors.shadow.withValues(alpha: 0.12),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              if (widget.onAttach != null)
                IconButton(
                  tooltip: 'Attach file',
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(6),
                  icon: Icon(
                    Icons.add_rounded,
                    size: 18,
                    color: AnticColors.textSecondary,
                  ),
                  onPressed: widget.onAttach,
                ),
              const SizedBox(width: 4),
              Expanded(
                child: TextField(
                  key: const ValueKey('voice-session-type-input'),
                  controller: widget.controller,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) {
                    if (widget.controller.text.trim().isNotEmpty) {
                      widget.onSendTyped();
                    }
                  },
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AnticColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Type',
                    hintStyle: TextStyle(
                      fontSize: 13.5,
                      color: AnticColors.textMuted,
                    ),
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _CircleActionBtn(
                key: const ValueKey('voice-session-mute'),
                tooltip: widget.muted ? 'Unmute microphone' : 'Mute microphone',
                icon: widget.muted
                    ? Icons.mic_off_outlined
                    : Icons.mic_none_rounded,
                background: widget.muted
                    ? AnticColors.danger.withValues(alpha: 0.16)
                    : AnticColors.surfaceInput,
                foreground: widget.muted
                    ? AnticColors.danger
                    : AnticColors.textPrimary,
                borderColor: widget.muted
                    ? AnticColors.danger.withValues(alpha: 0.5)
                    : AnticColors.hairline,
                onTap: widget.onToggleMute,
              ),
              const SizedBox(width: 8),
              _CircleActionBtn(
                key: const ValueKey('voice-session-end'),
                tooltip: 'End voice conversation',
                icon: Icons.close_rounded,
                background: AnticColors.emerald,
                foreground: AnticColors.onPrimary,
                borderColor: AnticColors.emerald,
                onTap: widget.onEndSession,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Organic animated Voice Orb inspired by ChatGPT Voice Mode, rendered in
/// active ANTIC theme tokens so it matches Dark & Light palettes seamlessly.
class AnticVoiceOrb extends StatelessWidget {
  const AnticVoiceOrb({
    super.key,
    required this.phase,
    required this.progress,
    required this.amplitude,
  });

  final VoiceSessionPhase phase;
  final double progress;
  final double amplitude;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final wave = 0.5 + 0.5 * math.sin(progress * math.pi * 2);
    final ampBoost = phase == VoiceSessionPhase.listening
        ? amplitude * 0.22
        : (phase == VoiceSessionPhase.speaking
            ? 0.08 + wave * 0.10
            : (phase == VoiceSessionPhase.thinking ? wave * 0.06 : 0.0));
    final scale = (phase == VoiceSessionPhase.muted ? 0.90 : 1.0) + ampBoost;
    final coreColor = phase == VoiceSessionPhase.muted
        ? AnticColors.textMuted
        : AnticColors.emerald;
    final highlightColor = phase == VoiceSessionPhase.muted
        ? AnticColors.surfaceRaised
        : AnticColors.softEmerald;

    return Transform.scale(
      scale: scale,
      child: Container(
        key: const ValueKey('antic-voice-orb'),
        width: 68,
        height: 68,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: Alignment(
              math.cos(progress * math.pi * 2) * 0.28,
              math.sin(progress * math.pi * 2) * 0.28 - 0.18,
            ),
            radius: 0.92,
            stops: const [0.0, 0.55, 1.0],
            colors: [
              highlightColor,
              coreColor,
              AnticColors.deepEmerald,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: coreColor.withValues(
                alpha: phase == VoiceSessionPhase.muted ? 0.12 : (0.28 + wave * 0.22),
              ),
              blurRadius: 24 + ampBoost * 40,
              spreadRadius: 2,
            ),
          ],
        ),
      ),
    );
  }
}

class _DetectedLangBadge extends StatelessWidget {
  const _DetectedLangBadge({required this.lang});

  final String lang;

  @override
  Widget build(BuildContext context) {
    final code = lang.split(RegExp(r'[-_]')).first.toUpperCase();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AnticColors.emerald.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        border: Border.all(
          color: AnticColors.emerald.withValues(alpha: 0.35),
        ),
      ),
      child: Text(
        code,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: AnticColors.emerald,
        ),
      ),
    );
  }
}

class _CircleActionBtn extends StatelessWidget {
  const _CircleActionBtn({
    super.key,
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
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: background,
            shape: BoxShape.circle,
            border: Border.all(color: borderColor),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 16.5, color: foreground),
        ),
      ),
    );
  }
}

class _LiveWaveformPainter extends CustomPainter {
  const _LiveWaveformPainter({
    required this.levels,
    required this.activeColor,
    required this.peakColor,
    required this.idleColor,
  });

  final List<double> levels;
  final Color activeColor;
  final Color peakColor;
  final Color idleColor;

  @override
  void paint(Canvas canvas, Size size) {
    const barW = 2.6;
    const gap = 2.6;
    const step = barW + gap;
    final totalSlots = math.max(1, (size.width / step).floor());
    final midY = size.height / 2;

    final idlePaint = Paint()
      ..color = idleColor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    // Render full scrolling history all the way from the right edge to the
    // very left edge — never cutting off or fading out mid-bar!
    final visible = levels.length > totalSlots
        ? levels.sublist(levels.length - totalSlots)
        : levels;
    final startOffset = math.max(0, totalSlots - visible.length);
    for (var i = 0; i < totalSlots; i++) {
      final x = i * step + barW / 2;
      final levelIdx = i - startOffset;
      if (levelIdx < 0 || levelIdx >= visible.length) {
        canvas.drawCircle(Offset(x, midY), 1.0, idlePaint);
      } else {
        final amp = visible[levelIdx].clamp(0.0, 1.0);
        if (amp < 0.03) {
          canvas.drawCircle(Offset(x, midY), 1.05, idlePaint);
        } else {
          final shaped = math.pow(amp, 0.85).toDouble();
          final halfH = math.max(2.2, shaped * (size.height * 0.48));
          final barPaint = Paint()
            ..color = Color.lerp(activeColor, peakColor, amp) ?? activeColor
            ..strokeWidth = barW
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(
            Offset(x, midY - halfH),
            Offset(x, midY + halfH),
            barPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LiveWaveformPainter old) =>
      !listEquals(old.levels, levels) ||
      old.activeColor != activeColor ||
      old.peakColor != peakColor;
}
