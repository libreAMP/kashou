import 'package:flutter/material.dart';

import 'dpad_focus.dart';

class GlassScrubber extends StatefulWidget {
  const GlassScrubber({
    super.key,
    required this.value,
    required this.max,
    required this.onSeek,
    this.step = 10000,
  });

  final double value;
  final double max;
  final ValueChanged<double>? onSeek;
  final double step;

  @override
  State<GlassScrubber> createState() => _GlassScrubberState();
}

class _GlassScrubberState extends State<GlassScrubber> {
  double? _drag;

  void _update(Offset local, double width) =>
      setState(() => _drag = (local.dx / width).clamp(0.0, 1.0) * widget.max);

  @override
  Widget build(BuildContext context) {
    final on = widget.onSeek != null;
    return DpadSlider(
      onStep: (by) => widget.onSeek
          ?.call((widget.value + by * widget.step).clamp(0.0, widget.max)),
      child: LayoutBuilder(builder: (context, c) {
        final width = c.maxWidth;
        final shown = (_drag ?? widget.value) / widget.max;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart:
              on ? (d) => _update(d.localPosition, width) : null,
          onHorizontalDragUpdate:
              on ? (d) => _update(d.localPosition, width) : null,
          onHorizontalDragEnd: on
              ? (_) {
                  widget.onSeek!(_drag ?? widget.value);
                  setState(() => _drag = null);
                }
              : null,
          onTapUp: on
              ? (d) => widget.onSeek!(
                  (d.localPosition.dx / width).clamp(0.0, 1.0) * widget.max)
              : null,
          child: SizedBox(
            height: 28,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                height: _drag == null ? 7 : 12,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: shown.isFinite ? shown.clamp(0.0, 1.0) : 0,
                  heightFactor: 1,
                  child: ColoredBox(
                    color: Colors.white
                        .withValues(alpha: _drag == null ? 0.75 : 1),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
