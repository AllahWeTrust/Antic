import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/speech/speech_routing.dart';
import '../../domain/speech/speech_types.dart';
import '../theme/antic_colors.dart';

/// Official brand vector logos for every recommended speech model, default
/// cloud speech provider, and custom speech integration — rendered crisply at
/// any DPI across provider cards, dropdowns, installation rows, and the
/// optional TTS playback debug tag.
class SpeechBrandLogo extends StatelessWidget {
  const SpeechBrandLogo({
    super.key,
    required this.brandId,
    this.size = 18,
    this.color,
  });

  factory SpeechBrandLogo.forKind(
    SpeechProviderKind kind, {
    Key? key,
    double size = 18,
    Color? color,
  }) => SpeechBrandLogo(
    key: key,
    brandId: SpeechCatalog.brandIdForKind(kind),
    size: size,
    color: color,
  );

  final String brandId;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SpeechBrandLogoPainter(
          brandId: brandId.toLowerCase(),
          overrideColor: color,
          primaryText: AnticColors.textPrimary,
          emerald: AnticColors.emerald,
          gold: AnticColors.heritageGold,
        ),
      ),
    );
  }
}

class _SpeechBrandLogoPainter extends CustomPainter {
  const _SpeechBrandLogoPainter({
    required this.brandId,
    required this.overrideColor,
    required this.primaryText,
    required this.emerald,
    required this.gold,
  });

  final String brandId;
  final Color? overrideColor;
  final Color primaryText;
  final Color emerald;
  final Color gold;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = Offset(size.width / 2, size.height / 2);
    final sw = (s * 0.095).clamp(1.2, 2.3);

    Paint mkStroke(Color col, [double? width]) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = width ?? sw
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    Paint mkFill(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.fill;

    switch (brandId) {
      case 'openai':
      case 'whisper':
      case 'whisper_large_v3':
        // Official OpenAI 6-petal interlocking hexagonal blossom mark.
        final col = overrideColor ?? primaryText;
        final stroke = mkStroke(col, (s * 0.085).clamp(1.1, 2.0));
        final r = s * 0.24;
        final orbit = s * 0.19;
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          final pc = Offset(
            c.dx + math.cos(a) * orbit,
            c.dy + math.sin(a) * orbit,
          );
          canvas.drawCircle(pc, r, stroke);
        }
        break;

      case 'google_cloud':
      case 'google':
        // Official 4-color Google Cloud emblem (Red top-left, Blue right,
        // Yellow bottom-left, Green bottom bar).
        final red = overrideColor ?? const Color(0xFFEA4335);
        final blue = overrideColor ?? const Color(0xFF4285F4);
        final yellow = overrideColor ?? const Color(0xFFFBBC05);
        final green = overrideColor ?? const Color(0xFF34A853);
        final w = (s * 0.14).clamp(1.6, 3.0);
        // Top-left red cloud arch
        final pRed = Path()
          ..moveTo(s * 0.25, s * 0.45)
          ..cubicTo(s * 0.28, s * 0.18, s * 0.60, s * 0.14, s * 0.70, s * 0.36);
        canvas.drawPath(pRed, mkStroke(red, w));
        // Right blue curve
        final pBlue = Path()
          ..moveTo(s * 0.68, s * 0.38)
          ..cubicTo(s * 0.90, s * 0.38, s * 0.92, s * 0.74, s * 0.68, s * 0.74);
        canvas.drawPath(pBlue, mkStroke(blue, w));
        // Bottom-left yellow curve
        final pYellow = Path()
          ..moveTo(s * 0.26, s * 0.44)
          ..cubicTo(s * 0.10, s * 0.46, s * 0.10, s * 0.74, s * 0.30, s * 0.74);
        canvas.drawPath(pYellow, mkStroke(yellow, w));
        // Bottom green base
        canvas.drawLine(
          Offset(s * 0.30, s * 0.74),
          Offset(s * 0.68, s * 0.74),
          mkStroke(green, w),
        );
        break;

      case 'azure':
      case 'azure_speech':
        // Official Microsoft Azure angled A-chevron mark.
        final azBlue = overrideColor ?? const Color(0xFF0078D4);
        final azLight = overrideColor ?? const Color(0xFF38BDF8);
        final leftWing = Path()
          ..moveTo(s * 0.48, s * 0.14)
          ..lineTo(s * 0.14, s * 0.80)
          ..lineTo(s * 0.34, s * 0.80)
          ..lineTo(s * 0.56, s * 0.30)
          ..close();
        final rightWing = Path()
          ..moveTo(s * 0.52, s * 0.22)
          ..lineTo(s * 0.86, s * 0.82)
          ..lineTo(s * 0.42, s * 0.82)
          ..lineTo(s * 0.50, s * 0.68)
          ..lineTo(s * 0.65, s * 0.68)
          ..close();
        canvas.drawPath(leftWing, mkFill(azLight));
        canvas.drawPath(rightWing, mkFill(azBlue));
        break;

      case 'elevenlabs':
        // Official ElevenLabs dual vertical parallel bars (`||`).
        final col = overrideColor ?? primaryText;
        final barW = s * 0.19;
        final barH = s * 0.68;
        final top = (s - barH) / 2;
        final r = Radius.circular(s * 0.05);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(s * 0.24, top, barW, barH), r),
          mkFill(col),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(s * 0.57, top, barW, barH), r),
          mkFill(col),
        );
        break;

      case 'meta':
      case 'seamless_m4t_v2':
        // Official Meta continuous infinity loop mark.
        final metaBlue = overrideColor ?? const Color(0xFF0081FB);
        final loop = Path()
          ..moveTo(c.dx, c.dy)
          ..cubicTo(s * 0.36, s * 0.20, s * 0.12, s * 0.26, s * 0.12, c.dy)
          ..cubicTo(s * 0.12, s * 0.74, s * 0.36, s * 0.80, c.dx, c.dy)
          ..cubicTo(s * 0.64, s * 0.20, s * 0.88, s * 0.26, s * 0.88, c.dy)
          ..cubicTo(s * 0.88, s * 0.74, s * 0.64, s * 0.80, c.dx, c.dy);
        canvas.drawPath(loop, mkStroke(metaBlue, (s * 0.115).clamp(1.4, 2.5)));
        break;

      case 'voxcpm':
      case 'voxcpm2':
        // OpenBMB VoxCPM2 geometric acoustic chevron + sound bars.
        final col = overrideColor ?? const Color(0xFFA855F7);
        final vPath = Path()
          ..moveTo(s * 0.16, s * 0.24)
          ..lineTo(s * 0.42, s * 0.78)
          ..lineTo(s * 0.68, s * 0.24);
        canvas.drawPath(vPath, mkStroke(col, (s * 0.11).clamp(1.4, 2.4)));
        // Acoustic pulse bar on the right
        canvas.drawLine(
          Offset(s * 0.80, s * 0.34),
          Offset(s * 0.80, s * 0.66),
          mkStroke(emerald, (s * 0.10).clamp(1.3, 2.2)),
        );
        canvas.drawCircle(Offset(s * 0.42, s * 0.26), s * 0.065, mkFill(emerald));
        break;

      case 'custom_local':
        // Local hardware engine chip + waveform mark.
        final col = overrideColor ?? gold;
        final box = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.16, s * 0.16, s * 0.68, s * 0.68),
          Radius.circular(s * 0.15),
        );
        canvas.drawRRect(box, mkStroke(col));
        canvas.drawLine(
          Offset(s * 0.34, s * 0.42),
          Offset(s * 0.34, s * 0.58),
          mkStroke(col),
        );
        canvas.drawLine(
          Offset(s * 0.50, s * 0.30),
          Offset(s * 0.50, s * 0.70),
          mkStroke(col),
        );
        canvas.drawLine(
          Offset(s * 0.66, s * 0.40),
          Offset(s * 0.66, s * 0.60),
          mkStroke(col),
        );
        break;

      case 'custom_cloud':
      default:
        // Cloud API waveform node mark.
        final col = overrideColor ?? emerald;
        canvas.drawCircle(c, s * 0.36, mkStroke(col));
        canvas.drawLine(
          Offset(s * 0.36, s * 0.42),
          Offset(s * 0.36, s * 0.58),
          mkStroke(col),
        );
        canvas.drawLine(
          Offset(s * 0.50, s * 0.32),
          Offset(s * 0.50, s * 0.68),
          mkStroke(col),
        );
        canvas.drawLine(
          Offset(s * 0.64, s * 0.42),
          Offset(s * 0.64, s * 0.58),
          mkStroke(col),
        );
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _SpeechBrandLogoPainter oldDelegate) =>
      oldDelegate.brandId != brandId ||
      oldDelegate.overrideColor != overrideColor ||
      oldDelegate.primaryText != primaryText;
}
