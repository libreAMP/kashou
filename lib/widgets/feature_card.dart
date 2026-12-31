import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/radii.dart';
import 'app_icon.dart';
import 'square_art.dart';

class FeatureCard extends StatefulWidget {
  const FeatureCard({
    super.key,
    required this.kicker,
    required this.title,
    required this.onOpen,
    required this.onPlay,
    this.subtitle,
    this.thumbnail,
  });

  final String kicker;
  final String title;
  final String? subtitle;
  final String? thumbnail;
  final VoidCallback onOpen;
  final Future<void> Function({required bool shuffle}) onPlay;

  @override
  State<FeatureCard> createState() => _FeatureCardState();
}

class _FeatureCardState extends State<FeatureCard> {
  bool _busy = false;
  bool _hovered = false;

  Future<void> _play({required bool shuffle}) async {
    setState(() => _busy = true);
    await widget.onPlay(shuffle: shuffle);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final glass = usesLiquidGlass(context);
    final text = Theme.of(context).textTheme;
    final url = widget.thumbnail == null ? null : bigThumb(widget.thumbnail!);
    final wide = MediaQuery.sizeOf(context).width >= 860;
    final art = wide ? 192.0 : 136.0;
    final radius = BorderRadius.circular(glass ? 16 : rLg);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          height: art + 48,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Color(0xFF1C1C1E)),
              RepaintBoundary(
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(
                      sigmaX: 40, sigmaY: 40, tileMode: TileMode.clamp),
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child:
                        SquareArt(url: widget.thumbnail, size: 200, radius: 0),
                  ),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0x99000000), Color(0x40000000)],
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: widget.onOpen,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Row(
                      children: [
                        AnimatedScale(
                          scale: _hovered ? 1.03 : 1,
                          duration: EMotion.medium,
                          curve: EMotion.standard,
                          child: SquareArt(
                              url: url, size: art, radius: glass ? 12 : rMd),
                        ),
                        const SizedBox(width: 28),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                widget.kicker,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelLarge
                                    ?.copyWith(color: Colors.white70),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.title,
                                maxLines: wide ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.headlineLarge?.copyWith(
                                  fontSize: wide ? 34 : 24,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.8,
                                  color: Colors.white,
                                ),
                              ),
                              if (widget.subtitle?.isNotEmpty ?? false) ...[
                                const SizedBox(height: 6),
                                Text(
                                  widget.subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodyMedium
                                      ?.copyWith(color: Colors.white70),
                                ),
                              ],
                              const SizedBox(height: 18),
                              Row(
                                children: [
                                  FilledButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _play(shuffle: false),
                                    style: _button(Colors.white, Colors.black),
                                    icon: const AppIcon(
                                        Icons.play_arrow_rounded,
                                        size: 20),
                                    label: const Text('Play'),
                                  ),
                                  const SizedBox(width: 10),
                                  FilledButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _play(shuffle: true),
                                    style:
                                        _button(Colors.white24, Colors.white),
                                    icon: const AppIcon(Icons.shuffle_rounded,
                                        size: 18),
                                    label: const Text('Shuffle'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  ButtonStyle _button(Color fill, Color ink) => FilledButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: ink,
        disabledBackgroundColor: fill.withValues(alpha: fill.a * 0.5),
        disabledForegroundColor: ink.withValues(alpha: 0.6),
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: const StadiumBorder(),
      );
}
