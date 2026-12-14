import 'package:material_ui/material_ui.dart';

import '../theme/antic_colors.dart';
import '../theme/antic_theme.dart';

/// ANTIC emblem + wordmark, optionally with the tagline.
class AnticBrand extends StatelessWidget {
  const AnticBrand({super.key, this.scale = 1, this.showTagline = true});

  final double scale;
  final bool showTagline;

  static const String tagline = 'Ancient Intelligence · Future Technology';

  @override
  Widget build(BuildContext context) {
    final emblemHeight = 52.0 * scale;
    return Semantics(
      label: 'ANTIC. $tagline',
      header: true,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Image.asset(
                'assets/brand/antic_emblem.png',
                height: emblemHeight,
                filterQuality: FilterQuality.medium,
                cacheHeight: (emblemHeight *
                        MediaQuery.devicePixelRatioOf(context))
                    .round(),
              ),
              SizedBox(width: 6 * scale),
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFE6CF9C), AnticColors.gold, Color(0xFFA9874E)],
                ).createShader(r),
                child: Text(
                  'ANTIC',
                  style: TextStyle(
                    fontFamily: AnticTheme.displayFont,
                    fontSize: 34 * scale,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 1.5 * scale,
                    height: 1,
                  ),
                ),
              ),
            ],
          ),
          if (showTagline) ...[
            SizedBox(height: 10 * scale),
            Text(
              tagline.toUpperCase(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AnticTheme.displayFont,
                fontSize: 11 * scale,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.6 * scale,
                color: AnticColors.gold,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

