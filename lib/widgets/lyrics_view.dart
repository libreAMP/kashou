import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../services/lyrics_service.dart';
import '../theme/app_theme.dart';
import '../utils/platform.dart';
import 'loading_indicator.dart';

class LyricsView extends StatefulWidget {
  const LyricsView({
    super.key,
    required this.lyrics,
    required this.position,
    required this.playing,
    required this.onSeek,
    this.latin = true,
  });

  final LyricsResult? lyrics;
  final Duration Function() position;
  final bool playing;
  final ValueChanged<Duration> onSeek;
  final bool latin;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView>
    with SingleTickerProviderStateMixin {
  static const _lead = Duration(milliseconds: 120);

  final _keys = <int, GlobalKey>{};
  final _now = ValueNotifier(Duration.zero);
  late final Ticker _ticker = createTicker((_) => _sync());
  Timer? _browse;
  Timer? _clock;
  bool _browsing = false;
  int _active = -1;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void didUpdateWidget(LyricsView old) {
    super.didUpdateWidget(old);
    if (old.lyrics != widget.lyrics) {
      _keys.clear();
      _active = -1;
    }
    _run();
  }

  @override
  void dispose() {
    _browse?.cancel();
    _clock?.cancel();
    _ticker.dispose();
    _now.dispose();
    super.dispose();
  }

  void _run() {
    final sweeps = widget.lyrics?.lines.any((l) => l.words.isNotEmpty) ?? false;
    _clock?.cancel();
    if (!widget.playing || !sweeps) _ticker.stop();
    if (widget.playing && sweeps && !_ticker.isActive) _ticker.start();
    if (widget.playing && !sweeps) {
      _clock =
          Timer.periodic(const Duration(milliseconds: 100), (_) => _sync());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  void _sync() {
    final lines = widget.lyrics?.lines ?? const [];
    if (lines.isEmpty) return;
    _now.value = widget.position();
    final active = lines.lastIndexWhere((l) => l.time <= _now.value + _lead);
    if (active == _active) return;
    setState(() => _active = active);
    if (!_browsing) _follow();
  }

  void _follow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final line = _keys[_active]?.currentContext;
      if (!mounted || line == null) return;
      Scrollable.ensureVisible(
        line,
        alignment: 0.3,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 550),
        curve: Curves.easeOutCubic,
      );
    });
  }

  bool _onScroll(ScrollNotification n) {
    final dragged = n is ScrollUpdateNotification && n.dragDetails != null;
    if (!dragged) return false;
    _browse?.cancel();
    _browse = Timer(const Duration(seconds: 3), () {
      setState(() => _browsing = false);
      _follow();
    });
    if (!_browsing) setState(() => _browsing = true);
    return false;
  }

  void _seek(Duration to) {
    _browse?.cancel();
    setState(() => _browsing = false);
    widget.onSeek(to);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final res = widget.lyrics;
    if (res == null) return const Center(child: KashouLoader());
    if (res.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            res.failed ? 'Couldnt load lyrics' : 'No lyrics found',
            style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }
    if (res.lines.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Text(
          res.plain,
          style: text.titleLarge
              ?.copyWith(fontWeight: FontWeight.w600, height: 1.5),
        ),
      );
    }

    final calm = MediaQuery.disableAnimationsOf(context);
    final soft = usesLiquidGlass(context) && !calm && !_browsing;
    return LayoutBuilder(
      builder: (context, box) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent
          ],
          stops: [0, 0.1, 0.8, 1],
        ).createShader(rect),
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                16, box.maxHeight * 0.25, 16, box.maxHeight * 0.6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, line) in res.lines.indexed)
                  _LyricRow(
                    key: _keys.putIfAbsent(i, GlobalKey.new),
                    line: line,
                    latin: widget.latin ? line.latin : null,
                    active: i == _active,
                    blur: soft && _active >= 0
                        ? ((i - _active).abs() * 0.7).clamp(0.0, 3.0)
                        : 0,
                    calm: calm,
                    now: _now,
                    onTap: () => _seek(line.time),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LyricRow extends StatelessWidget {
  const _LyricRow({
    super.key,
    required this.line,
    required this.latin,
    required this.active,
    required this.blur,
    required this.calm,
    required this.now,
    required this.onTap,
  });

  final LyricLine line;
  final String? latin;
  final bool active;
  final double blur;
  final bool calm;
  final ValueNotifier<Duration> now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bright = usesLiquidGlass(context) ? scheme.onSurface : scheme.primary;
    final style = DefaultTextStyle.of(context)
        .style
        .merge(Theme.of(context).textTheme.headlineSmall)
        .copyWith(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            height: 1.25,
            letterSpacing: -0.4);
    final time = calm ? Duration.zero : const Duration(milliseconds: 400);
    return FocusableActionDetector(
      enabled: isTv,
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => onTap()),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
          child: AnimatedScale(
            scale: active || calm ? 1 : 0.95,
            alignment: Alignment.centerLeft,
            duration: time,
            curve: Curves.easeOutCubic,
            child: TweenAnimationBuilder(
              tween: Tween<double>(end: blur),
              duration: time,
              builder: (context, blur, child) => ImageFiltered(
                enabled: blur > 0.05,
                imageFilter: ui.ImageFilter.blur(
                    sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal),
                child: child,
              ),
              child: RepaintBoundary(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Stack(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Text(
                            line.text,
                            style: style.copyWith(
                                color:
                                    scheme.onSurface.withValues(alpha: 0.35)),
                          ),
                        ),
                        Positioned.fill(
                          child: TweenAnimationBuilder(
                            tween: Tween<double>(end: active ? 1 : 0),
                            duration: time,
                            builder: (context, lit, _) => lit == 0
                                ? const SizedBox.shrink()
                                : CustomPaint(
                                    painter: LyricSweepPainter(
                                      line: line,
                                      style: style.copyWith(color: bright),
                                      scaler: MediaQuery.textScalerOf(context),
                                      direction: Directionality.of(context),
                                      lit: lit,
                                      now: now,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    if (latin != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(latin!,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                      color: scheme.onSurface.withValues(
                                          alpha: active ? 0.8 : 0.35)))),
                  ])),
            ),
          ),
        ),
      ),
    );
  }
}

class LyricSweepPainter extends CustomPainter {
  LyricSweepPainter({
    required this.line,
    required this.style,
    required this.scaler,
    required this.direction,
    required this.lit,
    required this.now,
  }) : super(repaint: line.words.isEmpty ? null : now);

  static const _feather = 14.0;

  final LyricLine line;
  final TextStyle style;
  final TextScaler scaler;
  final TextDirection direction;
  final double lit;
  final ValueNotifier<Duration> now;

  TextPainter? _text;
  final _boxes = <(LyricWord, TextBox, int)>[];
  var _rows = <ui.LineMetrics>[];

  TextPainter _layout(double width) {
    final text = TextPainter(
      text: TextSpan(text: line.text, style: style),
      textDirection: direction,
      textScaler: scaler,
    )..layout(minWidth: width, maxWidth: width);
    _rows = text.computeLineMetrics();
    for (final word in line.words) {
      final range = TextSelection(baseOffset: word.from, extentOffset: word.to);
      for (final box in text.getBoxesForSelection(range)) {
        final mid = (box.top + box.bottom) / 2;
        final row =
            _rows.indexWhere((r) => mid < r.baseline - r.ascent + r.height);
        _boxes.add((word, box, row));
      }
    }
    return text;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final text = _text ??= _layout(size.width);
    final area = (Offset.zero & size).inflate(8);
    canvas.saveLayer(
        area, Paint()..color = Colors.white.withValues(alpha: lit));
    text.paint(canvas, Offset.zero);
    if (line.words.isNotEmpty) {
      for (final (i, row) in _rows.indexed) {
        final top = row.baseline - row.ascent;
        _mask(
            canvas,
            Rect.fromLTRB(area.left, i == 0 ? area.top : top, area.right,
                i == _rows.length - 1 ? area.bottom : top + row.height),
            i);
      }
    }
    canvas.restore();
  }

  void _mask(Canvas canvas, Rect rect, int row) {
    double? edge;
    var rtl = false;
    for (final (word, box, at) in _boxes) {
      if (at != row) continue;
      final sung = word.progress(now.value);
      if (sung == 0) continue;
      rtl = box.direction == TextDirection.rtl;
      final reach = (box.right - box.left) * sung;
      final x = rtl ? box.right - reach : box.left + reach;
      if (edge == null || (rtl ? x < edge : x > edge)) edge = x;
    }
    final paint = Paint()..blendMode = BlendMode.dstIn;
    if (edge == null) {
      paint.color = Colors.transparent;
    } else {
      paint.shader = ui.Gradient.linear(
        Offset(edge, 0),
        Offset(edge + (rtl ? -_feather : _feather), 0),
        const [Colors.white, Colors.transparent],
      );
    }
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(LyricSweepPainter old) =>
      old.line != line || old.lit != lit || old.style != style;
}
