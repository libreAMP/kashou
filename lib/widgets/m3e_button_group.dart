import 'package:flutter/cupertino.dart' show CupertinoButton;
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import 'app_icon.dart';

class M3EButtonGroup extends StatefulWidget {
  const M3EButtonGroup({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.icons,
    this.itemKeys,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  final List<IconData>? icons;
  final List<Key>? itemKeys;

  @override
  State<M3EButtonGroup> createState() => _M3EButtonGroupState();
}

class _M3EButtonGroupState extends State<M3EButtonGroup> {
  int _pressed = -1;

  static const double _height = 40;
  static const _full = Radius.circular(_height / 2);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < widget.labels.length; i++) ...[
          if (i > 0) SizedBox(width: usesLiquidGlass(context) ? 8 : 2),
          usesLiquidGlass(context)
              ? _capsule(context, i)
              : _segment(context, i),
        ],
      ],
    );
  }

  Widget _capsule(BuildContext context, int i) {
    final scheme = Theme.of(context).colorScheme;
    final on = i == widget.selected;
    return CupertinoButton(
      key: widget.itemKeys?[i],
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: () => widget.onSelected(i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        height: isDesktop ? 30 : 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color:
              on ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(widget.labels[i],
            style: TextStyle(
                fontSize: glassTitleSize,
                fontWeight: FontWeight.w600,
                color: on ? scheme.surface : scheme.onSurface)),
      ),
    );
  }

  Widget _segment(BuildContext context, int i) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isSelected = i == widget.selected;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : EMotion.medium;
    final inner = Radius.circular(_pressed == i ? rXs : 8);
    final radius = isSelected
        ? const BorderRadius.all(_full)
        : BorderRadius.horizontal(
            left: i == 0 ? _full : inner,
            right: i == widget.labels.length - 1 ? _full : inner,
          );
    final foreground = isSelected ? scheme.onPrimary : scheme.onSurfaceVariant;

    final icon = widget.icons?[i] ?? (isSelected ? Icons.check_rounded : null);

    return Semantics(
      key: widget.itemKeys?[i],
      selected: isSelected,
      inMutuallyExclusiveGroup: true,
      child: AnimatedContainer(
        duration: duration,
        curve: EMotion.standard,
        height: _height,
        decoration: BoxDecoration(
          color: isSelected ? scheme.primary : scheme.surfaceContainerHighest,
          borderRadius: radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onHighlightChanged: (v) => setState(() => _pressed = v ? i : -1),
            onTap: () => widget.onSelected(i),
            child: AnimatedPadding(
              duration: duration,
              curve: EMotion.standard,
              padding: EdgeInsets.symmetric(horizontal: isSelected ? 24 : 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSize(
                    duration: duration,
                    curve: EMotion.standard,
                    child: icon != null
                        ? Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: AppIcon(icon, size: 18, color: foreground),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Text(
                    widget.labels[i],
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w600,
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
