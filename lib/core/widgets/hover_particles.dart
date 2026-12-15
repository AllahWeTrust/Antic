import 'package:material_ui/material_ui.dart';

/// Hover wrapper for interactive panels/tiles.
///
/// Particle rendering is temporarily disabled (commented out below) so it can
/// be redesigned later to match the exact antigravity.google particle feel.
class HoverParticles extends StatelessWidget {
  const HoverParticles({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.color,
    this.pixelsPerParticle = 175,
    this.onHoverChanged,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? color;
  final double pixelsPerParticle;
  final ValueChanged<bool>? onHoverChanged;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => onHoverChanged?.call(true),
      onExit: (_) => onHoverChanged?.call(false),
      child: ClipRRect(borderRadius: borderRadius, child: child),
    );
  }
}

/*
// TODO: Revisit hover particle field to match antigravity.google physics.
// Previous Ticker + CustomPainter implementation intentionally disabled here.
*/
