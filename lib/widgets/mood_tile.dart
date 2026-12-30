import 'package:flutter/material.dart';
import 'package:material_new_shapes/material_new_shapes.dart';

import '../services/ytmusic_service.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/shapes.dart';
import 'square_art.dart';

class MoodTile extends StatefulWidget {
  const MoodTile({
    super.key,
    required this.title,
    required this.seed,
    required this.index,
    required this.params,
    required this.onTap,
  });

  final String title;
  final Color seed;
  final int index;
  final String params;
  final VoidCallback onTap;

  @override
  State<MoodTile> createState() => _MoodTileState();
}

class _MoodTileState extends State<MoodTile> {
  static final _schemes = <(Color, Brightness), ColorScheme>{};
  static final _shapes = [
    MaterialShapes.cookie9Sided,
    MaterialShapes.clover4Leaf,
    MaterialShapes.sunny,
    MaterialShapes.flower,
    MaterialShapes.softBurst,
    MaterialShapes.cookie6Sided,
    MaterialShapes.pentagon,
    MaterialShapes.cookie4Sided,
  ];

  bool _pressed = false;
  String? _cover;

  @override
  void initState() {
    super.initState();
    const YtMusicService().moodCover(widget.params).then((url) {
      if (mounted && url != null) setState(() => _cover = url);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = _schemes.putIfAbsent(
      (widget.seed, theme.brightness),
      () => ColorScheme.fromSeed(
          seedColor: widget.seed, brightness: theme.brightness),
    );
    final duration =
        MediaQuery.disableAnimationsOf(context) ? Duration.zero : EMotion.slow;
    final i = widget.index;
    final art = i % 4 == 0 || i % 4 == 3 ? 120.0 : 104.0;

    if (usesLiquidGlass(context)) {
      final hsl = HSLColor.fromColor(widget.seed);
      final top = hsl.withSaturation(0.62).withLightness(0.5).toColor();
      final bottom = hsl
          .withHue((hsl.hue + 24) % 360)
          .withSaturation(0.7)
          .withLightness(0.34)
          .toColor();
      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1,
          duration: const Duration(milliseconds: 160),
          child: Container(
            height: 124,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [top, bottom],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_cover case final cover?)
                  Transform.scale(
                    scale: 1.2,
                    alignment: const Alignment(0, 0.5),
                    child: FittedBox(
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      child: SquareArt(
                        url: cover.replaceFirst('=w240-h240', '=w544-h544'),
                        size: 200,
                        radius: 0,
                      ),
                    ),
                  ),
                if (_cover != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.2, 0.72],
                        colors: [bottom.withValues(alpha: 0), bottom],
                      ),
                    ),
                  ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 11,
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: colors.primary,
      borderRadius: BorderRadius.circular(rMd),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (v) => setState(() => _pressed = v),
        child: SizedBox(
          height: 116,
          child: Stack(
            children: [
              Positioned(
                right: -22,
                bottom: -36,
                child: AnimatedRotation(
                  turns: i * 0.07 + (_pressed ? 0.125 : 0),
                  duration: duration,
                  curve: EMotion.emphasized,
                  child: Container(
                    width: art,
                    height: art,
                    clipBehavior: Clip.antiAlias,
                    decoration: ShapeDecoration(
                      shape: PolygonBorder(_shapes[i % _shapes.length]),
                      color: colors.primaryContainer,
                    ),
                    child: _cover == null
                        ? null
                        : SquareArt(url: _cover, radius: 0),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
