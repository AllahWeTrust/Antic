import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/model/model_types.dart';
import '../theme/antic_colors.dart';

/// Vector brand logo marks for every [ProviderKind], rendered with crisp
/// geometric paths and reading exclusively from the active dynamic palette.
class ProviderLogo extends StatelessWidget {
  const ProviderLogo({
    super.key,
    required this.kind,
    this.size = 18,
    this.color,
  });

  final ProviderKind kind;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ??
        (kind.isHostedApi ? AnticColors.emerald : AnticColors.heritageGold);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ProviderLogoPainter(kind: kind, color: tint),
      ),
    );
  }
}

class _ProviderLogoPainter extends CustomPainter {
  const _ProviderLogoPainter({required this.kind, required this.color});

  final ProviderKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = Offset(size.width / 2, size.height / 2);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.095).clamp(1.2, 2.2)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (kind) {
      case ProviderKind.openai:
        // Interlocking 6-petal hexagonal knot inspired by OpenAI mark.
        final r = s * 0.25;
        final orbit = s * 0.20;
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          final pc = Offset(
            c.dx + math.cos(a) * orbit,
            c.dy + math.sin(a) * orbit,
          );
          canvas.drawCircle(pc, r, stroke);
        }
        break;

      case ProviderKind.anthropic:
        // Slanted A\ monogram inspired by Anthropic.
        final p = Path()
          ..moveTo(s * 0.16, s * 0.80)
          ..lineTo(s * 0.42, s * 0.20)
          ..lineTo(s * 0.64, s * 0.80)
          ..moveTo(s * 0.26, s * 0.60)
          ..lineTo(s * 0.56, s * 0.60)
          ..moveTo(s * 0.62, s * 0.20)
          ..lineTo(s * 0.84, s * 0.80);
        canvas.drawPath(p, stroke);
        break;

      case ProviderKind.googleGemini:
        // 4-point concave sparkle star inspired by Google Gemini.
        final p = Path()
          ..moveTo(c.dx, s * 0.08)
          ..quadraticBezierTo(c.dx, c.dy, s * 0.92, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, s * 0.92)
          ..quadraticBezierTo(c.dx, c.dy, s * 0.08, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, s * 0.08)
          ..close();
        canvas.drawPath(p, fill);
        break;

      case ProviderKind.openRouter:
        // Branching router paths with 3 endpoint nodes.
        final p = Path()
          ..moveTo(s * 0.18, c.dy)
          ..lineTo(s * 0.48, c.dy)
          ..lineTo(s * 0.78, s * 0.26)
          ..moveTo(s * 0.48, c.dy)
          ..lineTo(s * 0.78, s * 0.74);
        canvas.drawPath(p, stroke);
        canvas.drawCircle(Offset(s * 0.18, c.dy), s * 0.10, fill);
        canvas.drawCircle(Offset(s * 0.78, s * 0.26), s * 0.10, fill);
        canvas.drawCircle(Offset(s * 0.78, s * 0.74), s * 0.10, fill);
        break;

      case ProviderKind.ollama:
        // Minimalist llama ears + rounded head silhouette.
        final head = Path()
          ..moveTo(s * 0.28, s * 0.46)
          ..lineTo(s * 0.26, s * 0.16)
          ..quadraticBezierTo(s * 0.34, s * 0.12, s * 0.38, s * 0.34)
          ..lineTo(s * 0.62, s * 0.34)
          ..quadraticBezierTo(s * 0.66, s * 0.12, s * 0.74, s * 0.16)
          ..lineTo(s * 0.72, s * 0.46)
          ..quadraticBezierTo(s * 0.80, s * 0.84, c.dx, s * 0.86)
          ..quadraticBezierTo(s * 0.20, s * 0.84, s * 0.28, s * 0.46)
          ..close();
        canvas.drawPath(head, stroke);
        canvas.drawCircle(Offset(s * 0.40, s * 0.56), s * 0.055, fill);
        canvas.drawCircle(Offset(s * 0.60, s * 0.56), s * 0.055, fill);
        break;

      case ProviderKind.lmStudio:
        // Isometric studio cube + chevron prompt.
        final box = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.14, s * 0.16, s * 0.72, s * 0.68),
          Radius.circular(s * 0.16),
        );
        canvas.drawRRect(box, stroke);
        final chev = Path()
          ..moveTo(s * 0.32, s * 0.38)
          ..lineTo(s * 0.46, s * 0.50)
          ..lineTo(s * 0.32, s * 0.62)
          ..moveTo(s * 0.52, s * 0.62)
          ..lineTo(s * 0.70, s * 0.62);
        canvas.drawPath(chev, stroke);
        break;

      case ProviderKind.openaiCompatible:
        // Bidirectional API bridge ring.
        canvas.drawCircle(c, s * 0.36, stroke);
        final bridge = Path()
          ..moveTo(s * 0.30, c.dy)
          ..lineTo(s * 0.70, c.dy)
          ..moveTo(c.dx, s * 0.30)
          ..lineTo(c.dx, s * 0.70);
        canvas.drawPath(bridge, stroke);
        break;

      case ProviderKind.comfyUi:
        // Node-graph workflow mark for ComfyUI.
        canvas.drawCircle(Offset(s * 0.25, s * 0.30), s * 0.11, stroke);
        canvas.drawCircle(Offset(s * 0.75, s * 0.30), s * 0.11, stroke);
        canvas.drawCircle(Offset(s * 0.50, s * 0.74), s * 0.11, stroke);
        canvas.drawLine(
          Offset(s * 0.36, s * 0.30),
          Offset(s * 0.64, s * 0.30),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.31, s * 0.40),
          Offset(s * 0.45, s * 0.64),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.69, s * 0.40),
          Offset(s * 0.55, s * 0.64),
          stroke,
        );
        break;

      case ProviderKind.anticManagedRuntime:
        // Precision diamond core for ANTIC's first-party managed runtime.
        final diamond = Path()
          ..moveTo(c.dx, s * 0.14)
          ..lineTo(s * 0.86, c.dy)
          ..lineTo(c.dx, s * 0.86)
          ..lineTo(s * 0.14, c.dy)
          ..close();
        canvas.drawPath(diamond, stroke);
        canvas.drawCircle(c, s * 0.12, fill);
        break;

      case ProviderKind.customEndpoint:
        // Custom server endpoint stack.
        final top = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.16, s * 0.18, s * 0.68, s * 0.26),
          Radius.circular(s * 0.08),
        );
        final bot = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.16, s * 0.56, s * 0.68, s * 0.26),
          Radius.circular(s * 0.08),
        );
        canvas.drawRRect(top, stroke);
        canvas.drawRRect(bot, stroke);
        canvas.drawCircle(Offset(s * 0.30, s * 0.31), s * 0.05, fill);
        canvas.drawCircle(Offset(s * 0.30, s * 0.69), s * 0.05, fill);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _ProviderLogoPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}
