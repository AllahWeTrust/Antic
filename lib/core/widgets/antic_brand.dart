import 'package:material_ui/material_ui.dart';

import '../theme/antic_colors.dart';
import '../theme/antic_theme.dart';

/// Full ANTIC brand mark (emblem + wordmark + patina diamonds), with optional
/// tagline.
class AnticBrand extends StatelessWidget {
  const AnticBrand({super.key, this.scale = 1, this.showTagline = false});

  final double scale;
  final bool showTagline;

  static const String tagline = 'Ancient Intelligence · Future Technology';

  @override
  Widget build(BuildContext context) {
    final logoHeight = 104.0 * scale;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return Semantics(
      label: 'ANTIC. $tagline',
      header: true,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/brand/antic_logo.png',
            height: logoHeight,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            cacheHeight: (logoHeight * dpr).round(),
          ),
          if (showTagline) ...[
            SizedBox(height: 10 * scale),
            Text(
              tagline.toUpperCase(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AnticTheme.displayFont,
                fontSize: 10.5 * scale,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.8 * scale,
                color: AnticColors.heritageGold.withValues(alpha: 0.85),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
