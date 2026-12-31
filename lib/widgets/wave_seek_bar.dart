import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/waveform.dart';
import '../theme/app_theme.dart';
import 'dpad_focus.dart';

class WaveSeekBar extends StatefulWidget {
  const WaveSeekBar({
    super.key,
    required this.path,
    required this.value,
    required this.max,
    required this.onSeek,
    required this.active,
    required this.inactive,
    required this.fallback,
  });

  final String path;
  final double value;
  final double max;
  final ValueChanged<double>? onSeek;
  final Color active;
  final Color inactive;
  final Widget fallback;

  @override
  State<WaveSeekBar> createState() => _WaveSeekBarState();
}

class _WaveSeekBarState extends State<WaveSeekBar>
    with TickerProviderStateMixin {
  late final _rise =
      AnimationController(vsync: this, duration: EMotion.medium * 2);
  late final _touch =
      AnimationController(vsync: this, duration: EMotion.medium);
  late final _grow = _rise.drive(CurveTween(curve: EMotion.emphasized));
  Uint8List? _levels;
  double _at = 0;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(WaveSeekBar old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _load();
  }

  @override
  void dispose() {
    _rise.dispose();
    _touch.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final path = widget.path;
    _levels = null;
    final levels = await Waveform.read(path);
    if (!mounted || path != widget.path) return;
    setState(() => _levels = levels);
    if (MediaQuery.disableAnimationsOf(context)) {
      _rise.value = 1;
    } else {
      _rise.forward(from: 0);
    }
  }

  void _move(double x, double width) {
    if (widget.onSeek == null) return;
    setState(() {
      _at = (x / width).clamp(0.0, 1.0);
      _dragging = true;
    });
    _touch.forward();
  }

  void _end({bool seek = true}) {
    if (!_dragging) return;
    if (seek) widget.onSeek?.call(_at * widget.max);
    setState(() => _dragging = false);
    _touch.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final levels = _levels;
    if (levels == null) return widget.fallback;
    final top = max(widget.max, 1.0);
    final value = _dragging ? _at : (widget.value / top).clamp(0.0, 1.0);
    double nudged(double ms) => (widget.value + ms).clamp(0.0, top);
    String percent(double part) => '${(part * 100).round()}%';
    return Semantics(
      slider: true,
      label: 'Song position',
      value: percent(value),
      increasedValue: percent(nudged(10000) / top),
      decreasedValue: percent(nudged(-10000) / top),
      onIncrease: () => widget.onSeek?.call(nudged(10000)),
      onDecrease: () => widget.onSeek?.call(nudged(-10000)),
      child: DpadSlider(
        onStep: (by) => widget.onSeek?.call(nudged(by * 10000)),
        child: LayoutBuilder(
          builder: (context, box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _move(d.localPosition.dx, box.maxWidth),
            onTapUp: (_) => _end(),
            onTapCancel: () => _end(seek: false),
            onHorizontalDragStart: (d) =>
                _move(d.localPosition.dx, box.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _move(d.localPosition.dx, box.maxWidth),
            onHorizontalDragEnd: (_) => _end(),
            onHorizontalDragCancel: () => _end(seek: false),
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size(box.maxWidth, 48),
                painter: _WavePainter(
                  levels: levels,
                  value: value,
                  finger: _at,
                  rise: _grow,
                  touch: _touch,
                  active: widget.active,
                  inactive: widget.inactive,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.levels,
    required this.value,
    required this.finger,
    required this.rise,
    required this.touch,
    required this.active,
    required this.inactive,
  }) : super(repaint: Listenable.merge([rise, touch]));

  final Uint8List levels;
  final double value;
  final double finger;
  final Animation<double> rise;
  final Animation<double> touch;
  final Color active;
  final Color inactive;

  @override
  void paint(Canvas canvas, Size size) {
    final count = min(levels.length, (size.width / 5).floor());
    final step = size.width / count;
    final played = Path();
    final rest = Path();
    for (var i = 0; i < count; i++) {
      final at = (i + 0.5) / count;
      final from = i * levels.length ~/ count;
      final to = max(from + 1, (i + 1) * levels.length ~/ count);
      var level = 0;
      for (var j = from; j < to; j++) {
        level = max(level, levels[j]);
      }
      final near = exp(-pow((at - finger) * 14, 2)) * touch.value;
      final height =
          4 + (level / 255 * 28 * rise.value) * (1 + near * 0.3) + near * 6;
      final width = step * (0.56 + near * 0.24);
      (at <= value ? played : rest).addRRect(RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(at * size.width, size.height / 2),
            width: width,
            height: height),
        Radius.circular(width / 2),
      ));
    }
    canvas
      ..drawPath(played, Paint()..color = active)
      ..drawPath(rest, Paint()..color = inactive);
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.levels != levels ||
      old.value != value ||
      old.finger != finger ||
      old.active != active ||
      old.inactive != inactive;
}
