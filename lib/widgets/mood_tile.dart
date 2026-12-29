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

    if (usesLiquidGlass(context)) {
      final hsl = HSLColor.fromColor(widget.seed);
      final top = hsl.withSaturation(0.62).withLightness(0.5).toColor();
      final bottom = hsl
          .withHue((hsl.hue + 24) % 360)
          .withSaturation(0.7)
          .withLightness(0.34)
          .toColor();
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1,
          duration: const Duration(milliseconds: 160),
          child: Container(
            height: 110,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [top, bottom],
              ),
            ),
            child: Stack(
              children: [
                if (_cover != null)
                  Positioned(
                    right: -10,
                    bottom: -12,
                    child: Transform.rotate(
                      angle: 0.3,
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          boxShadow: [
                            BoxShadow(color: Colors.black38, blurRadius: 12),
                          ],
                        ),
                        child: SquareArt(url: _cover, size: 84, radius: 8),
                      ),
                    ),
                  ),
                Positioned(
                  left: 14,
                  right: _cover == null ? 14 : 88,
                  bottom: 14,
                  child: Text(
                    widget.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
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

    return Material(
      color: colors.primary,
      borderRadius: BorderRadius.circular(rMd),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (v) => setState(() => _pressed = v),
        child: SizedBox(
          height: 96,
          child: Stack(
            children: [
              Positioned(
                right: -18,
                bottom: -22,
                child: AnimatedRotation(
                  turns: i * 0.07 + (_pressed ? 0.125 : 0),
                  duration: duration,
                  curve: EMotion.emphasized,
                  child: Container(
                    width: 88,
                    height: 88,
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
