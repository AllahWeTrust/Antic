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
    AnticColors.of(context);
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
    return SelectionContainer.disabled(
      child: Semantics(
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
      ),
    );
  }

  Widget _wrap(Widget w) => expand ? Expanded(child: w) : w;
}

class _Segment<T> extends StatefulWidget {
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
  State<_Segment<T>> createState() => _SegmentState<T>();
}

class _SegmentState<T> extends State<_Segment<T>> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final fg = widget.selected || _hovered
        ? AnticColors.marble
        : AnticColors.textSecondary;
    return Semantics(
      button: true,
      selected: widget.selected,
      inMutuallyExclusiveGroup: true,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(AnticRadii.pill),
            child: AnimatedContainer(
              duration: AnticMotion.fast,
              curve: AnticMotion.curve,
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: widget.selected
                    ? AnticColors.gold.withValues(alpha: _hovered ? 0.22 : 0.16)
                    : _hovered
                    ? AnticColors.gold.withValues(alpha: 0.09)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AnticRadii.pill),
                border: Border.all(
                  color: widget.selected
                      ? AnticColors.goldLine
                      : _hovered
                      ? AnticColors.gold.withValues(alpha: 0.35)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.segment.icon != null) ...[
                    Icon(widget.segment.icon, size: 15, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        widget.segment.label,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 13,
                          color: fg,
                          fontWeight: widget.selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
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

