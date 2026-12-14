import 'package:material_ui/material_ui.dart';

import '../theme/antic_colors.dart';
import '../theme/antic_theme.dart';

class AnticSegment<T> {
  const AnticSegment({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// Compact segmented selector (filters, deployment choice).
///
/// Each segment is a focusable, keyboard-activatable button exposing its
/// selected state to assistive technologies.
class AnticSegmented<T> extends StatelessWidget {
  const AnticSegmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.expand = false,
    this.semanticLabel,
    this.keyPrefix,
  });

  final List<AnticSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Stretch segments to fill the available width.
  final bool expand;
  final String? semanticLabel;

  /// Prefix for per-segment widget keys (`<prefix>-<value>`), used by tests.
  final String? keyPrefix;

  @override
  Widget build(BuildContext context) {
    final children = [
      for (final s in segments)
        _wrap(
          _Segment<T>(
            key: keyPrefix == null ? null : ValueKey('$keyPrefix-${s.value}'),
            segment: s,
            selected: s.value == selected,
            onTap: () => onChanged(s.value),
          ),
        ),
    ];
    return Semantics(
      container: true,
      label: semanticLabel,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AnticColors.obsidian.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          border: Border.all(color: AnticColors.hairline),
        ),
        child: FocusTraversalGroup(
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: children,
          ),
        ),
      ),
    );
  }

  Widget _wrap(Widget w) => expand ? Expanded(child: w) : w;
}

class _Segment<T> extends StatelessWidget {
  const _Segment({
    super.key,
    required this.segment,
    required this.selected,
    required this.onTap,
  });

  final AnticSegment<T> segment;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AnticColors.marble : AnticColors.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          child: AnimatedContainer(
            duration: AnticMotion.fast,
            curve: AnticMotion.curve,
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: selected
                  ? AnticColors.gold.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AnticRadii.pill),
              border: Border.all(
                color: selected ? AnticColors.goldLine : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (segment.icon != null) ...[
                  Icon(segment.icon, size: 15, color: fg),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    segment.label,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 13,
                      color: fg,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

