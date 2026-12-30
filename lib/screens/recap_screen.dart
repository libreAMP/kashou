import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:material_new_shapes/material_new_shapes.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/track.dart';
import '../providers/audio_provider.dart';
import '../providers/library_provider.dart';
import '../services/play_log.dart';
import '../services/ytmusic_service.dart';
import '../theme/app_theme.dart';
import '../theme/shapes.dart';
import '../utils/toast.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/app_sheet.dart';
import '../widgets/back_chip.dart';
import '../widgets/empty_shape.dart';
import '../widgets/loading_indicator.dart';
import '../widgets/square_art.dart';

class RecapScreen extends StatefulWidget {
  const RecapScreen({super.key});

  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  static const _canvas = Size(360, 600);
  static final _shapes = [
    MaterialShapes.cookie9Sided,
    MaterialShapes.clover4Leaf,
    MaterialShapes.softBurst,
    MaterialShapes.sunny,
    MaterialShapes.puffy,
  ];

  final _pages = PageController();
  final _poster = GlobalKey();
  final _faces = <String, Future<String?>>{};
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<Play>? _plays;
  Recap? _recap;
  List<Track> _songs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final plays = await PlayLog.instance.read();
    if (!mounted) return;
    _plays = plays;
    _show(_month);
  }

  void _show(DateTime month) {
    final local = {
      for (final t in context.read<LibraryProvider>().allTracks) t.id: t
    };
    final recap = Recap(_plays!, month);
    if (_pages.hasClients) _pages.jumpToPage(0);
    setState(() {
      _month = month;
      _recap = recap;
      _songs = [
        for (final (play, _) in recap.songs.take(5))
          _track(play, local[play['id']])
      ];
    });
  }

  static Track _track(Play play, Track? local) {
    if (local != null) return local;
    final url = play['url'] as String? ?? '';
    return Track(
      id: '${play['id']}',
      title: '${play['title']}',
      artist: '${play['artist']}',
      album: '${play['album'] ?? ''}',
      path: url,
      sourceUrl: url.startsWith('http') ? url : null,
      duration: Duration.zero,
      thumbnailUrl: play['art'] as String?,
    );
  }

  Future<void> _clear() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Clear recap?'),
        content: const Text('Every play counted on this device is removed.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Clear')),
        ],
      ),
    );
    if (ok != true) return;
    await PlayLog.instance.clear();
    await _load();
  }

  Future<void> _share() async {
    try {
      final box =
          _poster.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await box.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/kashou-recap.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    } catch (_) {
      showToast('Couldnt share the poster');
    }
  }

  void _play(int i) {
    if (_songs[i].path.isEmpty) {
      showToast('That song isnt on this device anymore');
      return;
    }
    context.read<AudioProvider>().playTrack(_songs[i], playlist: [
      for (final s in _songs)
        if (s.path.isNotEmpty) s
    ]);
  }

  List<(Color, Color)> _palette(ColorScheme s) => usesLiquidGlass(context)
      ? [
          for (final c in [
            s.primary,
            s.tertiary,
            s.secondary,
            s.primary,
            s.tertiary
          ])
            (Color.lerp(s.surface, c, 0.16)!, s.onSurface)
        ]
      : [
          (s.primary, s.onPrimary),
          (s.tertiaryContainer, s.onTertiaryContainer),
          (s.secondaryContainer, s.onSecondaryContainer),
          (s.primaryContainer, s.onPrimaryContainer),
          (s.tertiary, s.onTertiary),
        ];

  @override
  Widget build(BuildContext context) {
    final recap = _recap;
    if (recap == null || recap.count == 0) {
      return AppScaffold(
        body: SafeArea(
          child: Column(children: [
            _bar(Theme.of(context).colorScheme.onSurface),
            Expanded(
              child: recap == null
                  ? const Center(child: KashouLoader())
                  : const EmptyShape(
                      icon: Icons.bar_chart_rounded,
                      title: 'Nothing here yet',
                      body: 'Songs count once you hear half of them',
                    ),
            ),
          ]),
        ),
      );
    }
    final palette = _palette(Theme.of(context).colorScheme);
    final posters = [_time, _artist, _top, _clock, _summary];
    return AppScaffold(
      body: AnimatedBuilder(
        animation: _pages,
        builder: (context, child) {
          final at = _pages.hasClients && _pages.position.haveDimensions
              ? _pages.page!.clamp(0.0, posters.length - 1.0)
              : 0.0;
          final i = at.floor();
          final j = math.min(i + 1, posters.length - 1);
          final (ground, ink) = palette[at.round()];
          return ColoredBox(
            color: Color.lerp(palette[i].$1, palette[j].$1, at - i)!,
            child: Stack(children: [
              Positioned.fill(child: _backdrop(at, i, j, ink)),
              SafeArea(
                child: Column(children: [
                  _bar(ink),
                  Expanded(child: child!),
                  _dots(at, ink, ground),
                ]),
              ),
            ]),
          );
        },
        child: PageView(
          controller: _pages,
          children: [
            for (final (i, poster) in posters.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(
                  child: MediaQuery.withNoTextScaling(
                    child: SizedBox.fromSize(
                      size: _canvas,
                      child: DefaultTextStyle.merge(
                        style: TextStyle(color: palette[i].$2),
                        child: poster(recap, palette[i].$2, palette[i].$1),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _backdrop(double at, int i, int j, Color ink) => LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest.shortestSide * 1.25;
          final glass = usesLiquidGlass(context);
          return OverflowBox(
            minWidth: size,
            minHeight: size,
            maxWidth: size,
            maxHeight: size,
            alignment:
                Alignment(math.sin(at * 1.7) * 0.6, math.cos(at * 1.3) * 0.5),
            child: Transform.rotate(
              angle: MediaQuery.disableAnimationsOf(context) ? 0 : at * 0.9,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: ink.withValues(alpha: glass ? 0.05 : 0.1),
                  shape: glass
                      ? const CircleBorder()
                      : PolygonBorder(_shapes[i], to: _shapes[j], t: at - i),
                ),
                child: SizedBox.square(dimension: size),
              ),
            ),
          );
        },
      );

  Widget _bar(Color ink) {
    final now = DateTime.now();
    final latest = _month.year == now.year && _month.month == now.month;
    void move(int by) => _show(DateTime(_month.year, _month.month + by));
    return IconButtonTheme(
      data: IconButtonThemeData(
          style: IconButton.styleFrom(
              foregroundColor: ink,
              disabledForegroundColor: ink.withValues(alpha: 0.3))),
      child: SizedBox(
        height: 60,
        child: Row(children: [
          const SizedBox(width: 64, child: BackChip()),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: _plays == null ? null : () => move(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Flexible(
                  child: Text(
                    MaterialLocalizations.of(context).formatMonthYear(_month),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: latest ? null : () => move(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 64,
            child: IconButton(
              tooltip: 'Clear recap',
              onPressed: _plays?.isEmpty ?? true ? null : _clear,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _dots(double at, Color ink, Color ground) {
    final last = at > _shapes.length - 1.5;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Row(children: [
        for (var i = 0; i < _shapes.length; i++)
          Container(
            width: 8 + 20 * (1 - (at - i).abs()).clamp(0.0, 1.0),
            height: 8,
            margin: const EdgeInsets.only(right: 6),
            decoration: BoxDecoration(
              color: ink.withValues(
                  alpha: 0.3 + 0.7 * (1 - (at - i).abs()).clamp(0.0, 1.0)),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        const Spacer(),
        FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: ink, foregroundColor: ground),
          onPressed: last
              ? _share
              : () => _pages.nextPage(
                  duration: const Duration(milliseconds: 550),
                  curve: Curves.easeInOutCubic),
          icon: Icon(
              last ? Icons.ios_share_rounded : Icons.arrow_forward_rounded),
          label: Text(last ? 'Share' : 'Next'),
        ),
      ]),
    );
  }

  Widget _huge(String text, {double height = 150, int lines = 1}) => SizedBox(
        height: height,
        width: double.infinity,
        child: FittedBox(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Text(
              text,
              maxLines: lines,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 150,
                  height: 0.95,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -7),
            ),
          ),
        ),
      );

  Widget _small(String text, {double size = 22}) => Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            fontSize: size,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5),
      );

  Widget _cut(Widget child, RoundedPolygon shape, double size) =>
      SizedBox.square(
        dimension: size,
        child: ClipPath(
          clipper: ShapeBorderClipper(
              shape: usesLiquidGlass(context)
                  ? RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(size * 0.14))
                  : PolygonBorder(shape)),
          child: child,
        ),
      );

  Widget _art(Track track) {
    final id = track.videoId;
    return SquareArt(
      bytes: track.albumArt,
      url: track.thumbnailUrl
              ?.replaceFirst(RegExp(r'=w\d+-h\d+'), '=w600-h600') ??
          (id == null ? null : 'https://i.ytimg.com/vi/$id/hqdefault.jpg'),
      radius: 0,
    );
  }

  static String _plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

  Widget _time(Recap recap, Color ink, Color ground) {
    final minutes = recap.seconds ~/ 60;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _small('You listened for'),
          const Spacer(),
          _huge('$minutes', height: 230),
          _huge(minutes == 1 ? 'minute' : 'minutes', height: 84),
          const Spacer(),
          SizedBox(
            height: 90,
            width: double.infinity,
            child: CustomPaint(painter: _Days(recap.days, ink)),
          ),
          const SizedBox(height: 16),
          _small(
              '${_plural(recap.count, 'play')} from ${_plural(recap.artists.length, 'artist')}',
              size: 18),
        ],
      ),
    );
  }

  Widget _artist(Recap recap, Color ink, Color ground) {
    final (name, count) = recap.artists.first;
    final cover = _songs.where((s) => s.artist.startsWith(name)).firstOrNull;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _small('Your top artist'),
          const Spacer(),
          Center(
            child: _cut(
              FutureBuilder(
                future: _faces.putIfAbsent(
                    name, () => const YtMusicService().findArtistThumb(name)),
                builder: (_, snap) => snap.data == null && cover != null
                    ? _art(cover)
                    : SquareArt(
                        url: snap.data,
                        radius: 0,
                        fallbackIcon: Icons.person_rounded),
              ),
              MaterialShapes.clover4Leaf,
              270,
            ),
          ),
          const Spacer(),
          _huge(name, height: 84),
          _small(_plural(count, 'play')),
          const SizedBox(height: 14),
          for (final (i, (other, plays))
              in recap.artists.skip(1).take(3).indexed)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Expanded(
                    child: Text('${i + 2}  $other',
                        maxLines: 1, overflow: TextOverflow.ellipsis)),
                Text('$plays'),
              ]),
            ),
        ],
      ),
    );
  }

  Widget _top(Recap recap, Color ink, Color ground) {
    final counts = recap.songs;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _small('On repeat'),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () => _play(0),
            child: SizedBox(
              height: 236,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(
                    right: 0,
                    child: _cut(
                        _art(_songs[0]), MaterialShapes.cookie9Sided, 236)),
                Positioned(
                  left: 0,
                  bottom: -14,
                  width: 120,
                  child: _huge('1', height: 200),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          _small(_songs[0].title, size: 26),
          Text('${_songs[0].artist} · ${_plural(counts[0].$2, 'play')}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          const Spacer(),
          for (var i = 1; i < _songs.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _play(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  SizedBox(width: 30, child: _small('${i + 1}', size: 24)),
                  _cut(_art(_songs[i]), MaterialShapes.cookie4Sided, 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(_songs[i].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 8),
                  Text('${counts[i].$2}'),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _clock(Recap recap, Color ink, Color ground) {
    final peak = recap.peak;
    final title = switch (peak) {
      >= 5 && < 12 => 'Morning person',
      >= 12 && < 17 => 'Afternoon person',
      >= 17 && < 22 => 'Evening person',
      _ => 'Night owl',
    };
    final hour = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay(hour: peak, minute: 0));
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _small('Your listening clock'),
          const Spacer(),
          SizedBox.square(
            dimension: 320,
            child: CustomPaint(
              painter: _Hours(recap.hours, ink),
              child: Center(child: _small(hour, size: 26)),
            ),
          ),
          const Spacer(),
          _huge(title, height: 76),
          const SizedBox(height: 6),
          _small('You play the most around $hour', size: 18),
        ],
      ),
    );
  }

  Widget _summary(Recap recap, Color ink, Color ground) {
    final glass = usesLiquidGlass(context);
    final month = MaterialLocalizations.of(context).formatMonthYear(_month);
    return Center(
      child: RepaintBoundary(
        key: _poster,
        child: Container(
          width: 330,
          height: 570,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: glass ? Color.lerp(ground, ink, 0.1) : ink,
            borderRadius: BorderRadius.circular(32),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: glass ? ink : ground),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _small(month, size: 18),
                const SizedBox(height: 12),
                SizedBox(
                  height: 190,
                  child: Stack(children: [
                    for (final (i, shape) in [
                      MaterialShapes.softBurst,
                      MaterialShapes.clover4Leaf,
                      MaterialShapes.cookie9Sided,
                    ].indexed)
                      if (2 - i < _songs.length)
                        Positioned(
                          left: const [146.0, 0.0, 58.0][i],
                          top: const [0.0, 70.0, 10.0][i],
                          child: _cut(_art(_songs[2 - i]), shape,
                              const [130.0, 118.0, 170.0][i]),
                        ),
                  ]),
                ),
                const Spacer(),
                _huge('${recap.seconds ~/ 60}', height: 92),
                _small('minutes'),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _column('Artists', [for (final a in recap.artists) a.$1]),
                    const SizedBox(width: 16),
                    _column('Songs', [for (final s in _songs) s.title]),
                  ],
                ),
                const Spacer(),
                _small('Kashou', size: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _column(String title, List<String> names) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            for (final name in names.take(4))
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 14, height: 1.45, fontWeight: FontWeight.w800)),
          ],
        ),
      );
}

class _Days extends CustomPainter {
  _Days(this.days, this.ink);

  final List<int> days;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final most = math.max(1, days.reduce(math.max));
    final step = size.width / days.length;
    for (final (i, day) in days.indexed) {
      final height = step * 0.6 + (size.height - step * 0.6) * day / most;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(i * step, size.height - height, step * 0.6, height),
            Radius.circular(step)),
        Paint()..color = ink.withValues(alpha: day == 0 ? 0.25 : 1),
      );
    }
  }

  @override
  bool shouldRepaint(_Days old) => old.days != days || old.ink != ink;
}

class _Hours extends CustomPainter {
  _Hours(this.hours, this.ink);

  final List<int> hours;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final inner = size.width * 0.22;
    final reach = size.width * 0.27;
    final most = math.max(1, hours.reduce(math.max));
    for (final (i, hour) in hours.indexed) {
      final way = Offset.fromDirection(i * math.pi / 12 - math.pi / 2);
      canvas.drawLine(
        center + way * inner,
        center + way * (inner + 4 + reach * hour / most),
        Paint()
          ..color = ink.withValues(alpha: hour == 0 ? 0.25 : 1)
          ..strokeWidth = 13
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_Hours old) => old.hours != hours || old.ink != ink;
}
