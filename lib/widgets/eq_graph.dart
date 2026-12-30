import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_new_shapes/material_new_shapes.dart';

import '../services/equalizer.dart';
import '../theme/app_theme.dart';
import '../theme/shapes.dart';

const _range = 15.0;
const _pad = 18.0;

String freqLabel(double f) => f >= 1000
    ? '${(f / 1000).toStringAsFixed(f % 1000 < 50 ? 0 : 1)}k'
    : '${f.round()}';

String soundOf(double freq) => switch (freq) {
      < 45 => 'Deep rumble',
      < 90 => 'Kick drum and sub bass',
      < 180 => 'Bass guitar',
      < 350 => 'Warmth',
      < 700 => 'Body of voices',
      < 1500 => 'Voices and guitars',
      < 3000 => 'Clear words',
      < 6000 => 'Bite and attack',
      < 11000 => 'Cymbals and S sounds',
      _ => 'Air and sparkle',
    };

String gainLabel(double v) => '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)}';

class EqGraph extends StatefulWidget {
  const EqGraph({
    super.key,
    required this.bands,
    required this.response,
    required this.selected,
    required this.onSelected,
    this.onChanged,
  });

  final List<EqFilter> bands;
  final List<double> response;
  final int selected;
  final ValueChanged<int> onSelected;
  final void Function(int index, double gain)? onChanged;

  @override
  State<EqGraph> createState() => _EqGraphState();
}

class _EqGraphState extends State<EqGraph> {
  int? _held;
  double _from = 0;
  double _startY = 0;

  int _nearest(double x, double w) {
    double distance(int i) =>
        (_pad + eqXOf(widget.bands[i].freq) * (w - _pad * 2) - x).abs();
    var best = 0;
    for (var i = 1; i < widget.bands.length; i++) {
      if (distance(i) < distance(best)) best = i;
    }
    return best;
  }

  void _grab(Offset at, double w) {
    final i = _nearest(at.dx, w);
    _from = widget.bands[i].gain;
    _startY = at.dy;
    widget.onSelected(i);
    if (widget.onChanged != null) setState(() => _held = i);
  }

  void _move(Offset at, double h) {
    final i = _held;
    if (i == null) return;
    final raw = _from + (_startY - at.dy) / (h / 2 - _pad) * _range;
    _set(i, raw);
  }

  void _set(int i, double raw) {
    final gain = ((raw * 2).round() / 2)
        .clamp(-Equalizer.maxGain, Equalizer.maxGain)
        .toDouble();
    if (gain == widget.bands[i].gain) return;
    if (gain == 0) HapticFeedback.selectionClick();
    widget.onChanged!(i, gain);
  }

  void _drop() {
    if (_held != null) setState(() => _held = null);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final on = widget.onChanged != null;
    return LayoutBuilder(builder: (context, box) {
      final size = box.biggest;
      return RawGestureDetector(
        gestures: {
          PanGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
            PanGestureRecognizer.new,
            (g) => g
              ..gestureSettings = const DeviceGestureSettings(touchSlop: 4)
              ..dragStartBehavior = DragStartBehavior.down
              ..onDown = ((d) => _grab(d.localPosition, size.width))
              ..onUpdate = ((d) => _move(d.localPosition, size.height))
              ..onEnd = ((_) => _drop())
              ..onCancel = _drop,
          ),
        },
        child: Stack(
          children: [
            TweenAnimationBuilder<List<double>>(
              tween: _ListTween(end: [
                ...widget.response,
                for (final b in widget.bands) b.gain,
              ]),
              duration: _held != null || still ? Duration.zero : EMotion.medium,
              curve: EMotion.standard,
              builder: (context, shown, _) => TweenAnimationBuilder<double>(
                tween: Tween(end: _held == null ? 0 : 1),
                duration: still ? Duration.zero : EMotion.medium,
                curve: EMotion.emphasized,
                builder: (context, grow, _) => CustomPaint(
                  size: size,
                  painter: _GraphPainter(
                    freqs: [for (final b in widget.bands) b.freq],
                    response: shown.sublist(0, widget.response.length),
                    gains: shown.sublist(widget.response.length),
                    selected: widget.selected,
                    held: _held,
                    grow: grow,
                    on: on,
                    glass: usesLiquidGlass(context),
                    scheme: Theme.of(context).colorScheme,
                    text: Theme.of(context).textTheme.labelSmall!,
                  ),
                ),
              ),
            ),
            for (final (i, b) in widget.bands.indexed)
              Positioned(
                left: _pad + eqXOf(b.freq) * (size.width - _pad * 2) - 14,
                width: 28,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Semantics(
                    slider: true,
                    enabled: on,
                    label: '${freqLabel(b.freq)} hertz',
                    value: '${gainLabel(b.gain)} dB',
                    increasedValue: '${gainLabel(b.gain + 1)} dB',
                    decreasedValue: '${gainLabel(b.gain - 1)} dB',
                    onIncrease: on ? () => _set(i, b.gain + 1) : null,
                    onDecrease: on ? () => _set(i, b.gain - 1) : null,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
          ],
        ),
      );
    });
  }
}

class _ListTween extends Tween<List<double>> {
  _ListTween({super.end});

  @override
  List<double> lerp(double t) {
    final from = begin?.length == end!.length ? begin! : end!;
    return [
      for (var i = 0; i < end!.length; i++) from[i] + (end![i] - from[i]) * t
    ];
  }
}

Path eqPath(List<double> response, Size size,
    {double pad = 0, double range = _range}) {
  final mid = size.height / 2;
  final path = Path();
  for (var i = 0; i < response.length; i++) {
    final x = pad + i / (response.length - 1) * (size.width - pad * 2);
    final y = mid - response[i].clamp(-range, range) / range * (mid - pad);
    i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
  }
  return path;
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.freqs,
    required this.response,
    required this.gains,
    required this.selected,
    required this.held,
    required this.grow,
    required this.on,
    required this.glass,
    required this.scheme,
    required this.text,
  });

  final List<double> freqs;
  final List<double> response;
  final List<double> gains;
  final int selected;
  final int? held;
  final double grow;
  final bool on;
  final bool glass;
  final ColorScheme scheme;
  final TextStyle text;

  void _label(Canvas canvas, String value, Offset center, Color color,
      {bool bold = false}) {
    final p = TextPainter(
      text: TextSpan(
          text: value,
          style: text.copyWith(
              color: color, fontWeight: bold ? FontWeight.w700 : null)),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(canvas, center - Offset(p.width / 2, p.height / 2));
    p.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final w = size.width - _pad * 2;
    final accent = on ? scheme.primary : scheme.onSurfaceVariant;
    final faint = (glass ? scheme.onSurface : scheme.onPrimaryContainer)
        .withValues(alpha: 0.12);

    final grid = Paint()
      ..color = faint
      ..strokeWidth = 1;
    for (final f in const [100.0, 1000.0, 10000.0]) {
      final x = _pad + eqXOf(f) * w;
      canvas.drawLine(Offset(x, _pad), Offset(x, size.height - _pad), grid);
      _label(canvas, freqLabel(f), Offset(x, size.height - 8),
          scheme.onSurfaceVariant);
    }
    for (var x = _pad; x < size.width - _pad; x += 8) {
      canvas.drawLine(
          Offset(x, mid), Offset(x + 4, mid), grid..strokeWidth = 1.5);
    }

    final line = eqPath(response, size, pad: _pad);
    final fill = Path.from(line)
      ..lineTo(size.width - _pad, mid)
      ..lineTo(_pad, mid)
      ..close();
    canvas.drawPath(
        fill, Paint()..color = accent.withValues(alpha: glass ? 0.16 : 0.28));
    canvas.drawPath(
      line,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = glass ? 2 : 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < freqs.length; i++) {
      final at = Offset(_pad + eqXOf(freqs[i]) * w,
          mid - gains[i].clamp(-_range, _range) / _range * (mid - _pad));
      final lift = i == held ? grow : 0.0;
      _handle(canvas, at, i == selected, lift);
      if (i == held) _bubble(canvas, at, gains[i], size);
    }
  }

  void _handle(Canvas canvas, Offset at, bool picked, double lift) {
    final d = (picked ? 22.0 : 14.0) + 14 * lift;
    if (glass) {
      final rect =
          Rect.fromCenter(center: at, width: d * (1 + 0.25 * lift), height: d);
      final pill = RRect.fromRectAndRadius(rect, Radius.circular(d / 2));
      canvas.drawShadow(Path()..addRRect(pill), Colors.black, 3, true);
      canvas.drawRRect(
          pill,
          Paint()
            ..color = on ? Colors.white : Colors.white.withValues(alpha: 0.5));
      if (picked) {
        canvas.drawCircle(
            at, 4, Paint()..color = on ? scheme.primary : scheme.outline);
      }
      return;
    }
    final shape = PolygonBorder(MaterialShapes.circle,
        to: MaterialShapes.cookie9Sided, t: lift.clamp(0.0, 1.0));
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(lift * pi / 5);
    final rect = Rect.fromCenter(center: Offset.zero, width: d, height: d);
    canvas.drawPath(
        shape.getOuterPath(rect.inflate(3)),
        Paint()
          ..color = on ? scheme.primaryContainer : scheme.surfaceContainerHigh);
    canvas.drawPath(
        shape.getOuterPath(rect),
        Paint()
          ..color = !on
              ? scheme.outline
              : picked
                  ? scheme.tertiary
                  : scheme.primary);
    canvas.restore();
  }

  void _bubble(Canvas canvas, Offset at, double gain, Size size) {
    final y = at.dy > 64 ? at.dy - 42 : at.dy + 42;
    final rect = Rect.fromCenter(
        center: Offset(at.dx.clamp(28, size.width - 28).toDouble(), y),
        width: 52,
        height: 28);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(14)),
        Paint()..color = glass ? Colors.white : scheme.tertiary);
    _label(canvas, gainLabel(gain), rect.center,
        glass ? Colors.black : scheme.onTertiary,
        bold: true);
  }

  @override
  bool shouldRepaint(_GraphPainter old) => true;
}

class EqThumb extends StatelessWidget {
  const EqThumb({
    super.key,
    required this.filters,
    required this.color,
    this.size = const Size(32, 24),
    this.range = 9,
  });

  final List<EqFilter> filters;
  final Color color;
  final Size size;
  final double range;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: size,
        painter: _ThumbPainter(
            eqResponse(filters, points: size.width > 100 ? 96 : 24),
            color,
            range),
      );
}

class _ThumbPainter extends CustomPainter {
  _ThumbPainter(this.response, this.color, this.range);

  final List<double> response;
  final Color color;
  final double range;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
        eqPath(response, size, range: range),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );

  @override
  bool shouldRepaint(_ThumbPainter old) => true;
}
