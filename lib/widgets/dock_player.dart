import 'package:flutter/material.dart' hide RepeatMode;
import 'package:provider/provider.dart';

import '../models/track.dart';
import '../providers/audio_provider.dart';
import '../providers/library_provider.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/hero_transitions.dart';
import 'app_icon.dart';
import 'equalizer_widget.dart';
import 'glass_scrubber.dart';
import 'loading_indicator.dart';
import 'm3e_menu.dart';
import 'pressable.dart';
import 'queue_sheet.dart';
import 'scrolling_text.dart';
import 'sleep_timer_sheet.dart';
import 'square_art.dart';
import 'squiggly_slider.dart';
import 'track_options_sheet.dart';

String repeatLabel(RepeatMode mode) {
  switch (mode) {
    case RepeatMode.off:
      return 'Repeat off';
    case RepeatMode.all:
      return 'Repeat all';
    case RepeatMode.one:
      return 'Repeat one';
  }
}

IconData shuffleIcon(ShuffleMode mode) {
  switch (mode) {
    case ShuffleMode.off:
      return Icons.shuffle;
    case ShuffleMode.songs:
      return Icons.shuffle_on_outlined;
    case ShuffleMode.categories:
      return Icons.shuffle_on;
  }
}

IconData repeatIcon(RepeatMode mode) {
  switch (mode) {
    case RepeatMode.off:
      return Icons.repeat;
    case RepeatMode.all:
      return Icons.repeat;
    case RepeatMode.one:
      return Icons.repeat_one;
  }
}

class DockPlayer extends StatelessWidget {
  const DockPlayer({super.key, required this.onOpen, required this.onClose});

  final void Function({bool lyrics}) onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final audio = context.watch<AudioProvider>();
    final track = audio.currentTrack;
    if (track == null) return const SizedBox.shrink();
    final glass = usesLiquidGlass(context);
    return Material(
      type: MaterialType.transparency,
      child: SizedBox(
        height: glass ? 72 : 88,
        child: LayoutBuilder(builder: (context, box) {
          final width = box.maxWidth;
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: glass ? 12 : 16),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _Song(track: track, onOpen: onOpen, like: width > 620),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 4,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buttons(context, audio, modes: width > 620),
                      _Seek(audio: audio),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: _tools(context, audio, track, width),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buttons(BuildContext context, AudioProvider audio,
      {required bool modes}) {
    final scheme = Theme.of(context).colorScheme;
    final glass = usesLiquidGlass(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 6,
      children: [
        if (modes)
          _DockButton(
            icon: shuffleIcon(audio.shuffleMode),
            tooltip: 'Shuffle',
            on: audio.shuffleMode != ShuffleMode.off,
            onTap: () => audio.setShuffleMode(
                audio.shuffleMode == ShuffleMode.off
                    ? ShuffleMode.songs
                    : ShuffleMode.off),
          ),
        _DockButton(
          icon: Icons.skip_previous_rounded,
          tooltip: 'Previous',
          size: 24,
          onTap: audio.skipPrevious,
        ),
        PressableScale(
          child: Tooltip(
            message: audio.isPlaying ? 'Pause' : 'Play',
            child: Material(
              color: glass ? Colors.transparent : scheme.primary,
              borderRadius: BorderRadius.circular(audio.isPlaying ? 14 : 20),
              animationDuration: EMotion.medium,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: audio.togglePlayPause,
                child: SizedBox(
                  width: glass ? 40 : 52,
                  height: 40,
                  child: Center(
                    child: audio.isLoadingTrack
                        ? KashouLoader(
                            size: 24,
                            color: glass ? scheme.onSurface : scheme.onPrimary)
                        : AppIcon(
                            audio.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 28,
                            color: glass ? scheme.onSurface : scheme.onPrimary,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
        _DockButton(
          icon: Icons.skip_next_rounded,
          tooltip: 'Next',
          size: 24,
          onTap: audio.skipNext,
        ),
        if (modes)
          _DockButton(
            icon: repeatIcon(audio.repeatMode),
            tooltip: repeatLabel(audio.repeatMode),
            on: audio.repeatMode != RepeatMode.off,
            onTap: () => audio.setRepeatMode(RepeatMode.values[
                (audio.repeatMode.index + 1) % RepeatMode.values.length]),
          ),
      ],
    );
  }

  Widget _tools(
      BuildContext context, AudioProvider audio, Track track, double width) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (width > 500)
          _DockButton(
            icon: Icons.lyrics_outlined,
            tooltip: 'Lyrics',
            onTap: () => onOpen(lyrics: true),
          ),
        _DockButton(
          icon: Icons.queue_music_rounded,
          tooltip: 'Queue',
          onTap: () => showQueue(context),
        ),
        if (width > 820) ...[
          _DockButton(
            icon: audio.masterVolume == 0
                ? Icons.volume_off_rounded
                : Icons.volume_up_rounded,
            tooltip: audio.masterVolume == 0 ? 'Unmute' : 'Mute',
            onTap: () => audio.setMasterVolume(audio.masterVolume == 0 ? 1 : 0),
          ),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: SliderTheme(
                data: SliderThemeData(
                  trackHeight: 4,
                  activeTrackColor: scheme.onSurface.withValues(alpha: 0.8),
                  inactiveTrackColor: scheme.onSurface.withValues(alpha: 0.16),
                  thumbColor: scheme.onSurface,
                  thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6, elevation: 0),
                  overlayShape: SliderComponentShape.noOverlay,
                  trackShape: const RoundedRectSliderTrackShape(),
                ),
                child: Slider(
                  value: audio.masterVolume,
                  onChanged: audio.setMasterVolume,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Builder(
          builder: (context) => _DockButton(
            icon: Icons.more_horiz_rounded,
            tooltip: 'More',
            onTap: () => _more(context, track),
          ),
        ),
      ],
    );
  }

  void _more(BuildContext context, Track track) {
    final box = context.findRenderObject()! as RenderBox;
    M3EMenuRow row(String label, IconData icon, VoidCallback run) => M3EMenuRow(
          item: M3EMenuItem(
            label: label,
            icon: icon,
            onTap: () {
              Navigator.of(context, rootNavigator: true).pop();
              run();
            },
          ),
        );
    showM3EMenu(
      context,
      targetRect: box.localToGlobal(Offset.zero) & box.size,
      alignEnd: true,
      children: [
        ...trackMenuRows(context, track),
        const M3EMenuSeparator(),
        row('Equalizer', Icons.equalizer_rounded, () => showEqualizer(context)),
        row('Sleep timer', Icons.bedtime_outlined,
            () => showSleepTimerSheet(context)),
        row('Close player', Icons.close_rounded, onClose),
      ],
    );
  }
}

class _Song extends StatelessWidget {
  const _Song({required this.track, required this.onOpen, required this.like});

  final Track track;
  final void Function({bool lyrics}) onOpen;
  final bool like;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final library = context.watch<LibraryProvider>();
    final liked = library.isTrackFavorite(track.id);
    final glass = usesLiquidGlass(context);
    return Row(
      children: [
        Flexible(
          child: Tooltip(
            message: 'Open player',
            waitDuration: const Duration(milliseconds: 600),
            child: InkWell(
              borderRadius: BorderRadius.circular(rSm),
              onTap: onOpen,
              onSecondaryTapUp: (d) => showTrackOptionsSheet(context, track,
                  anchor: d.globalPosition),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    Hero(
                      tag: 'album_art_${track.id}',
                      createRectTween: albumArtRectTween,
                      flightShuttleBuilder: albumArtFlightShuttleBuilder,
                      child: SquareArt(
                        bytes: track.albumArt,
                        url: track.artUrl,
                        size: glass ? 48 : 56,
                        radius: glass ? 8 : rSm,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ScrollingText(
                            text: track.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12, color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (like)
          _DockButton(
            icon: glass
                ? (liked ? Icons.star_rounded : Icons.star_border_rounded)
                : (liked ? Icons.thumb_up_rounded : Icons.thumb_up_outlined),
            tooltip: liked ? 'Unlike' : 'Like',
            on: liked,
            onTap: () => library.toggleFavorite(track),
          ),
      ],
    );
  }
}

class _Seek extends StatelessWidget {
  const _Seek({required this.audio});

  final AudioProvider audio;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontSize: 11,
      color: scheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return ValueListenableBuilder(
      valueListenable: audio.positionTick,
      builder: (context, _, __) {
        final loading = audio.isLoadingTrack;
        final known = audio.duration > Duration.zero
            ? audio.duration
            : audio.currentTrack?.duration ?? Duration.zero;
        final at = loading
            ? Duration.zero
            : (audio.position > known ? known : audio.position);
        final max = known.inMilliseconds.clamp(1, double.maxFinite).toDouble();
        final side = known.inHours > 0 ? 56.0 : 40.0;
        void seek(double ms) => audio.seek(Duration(milliseconds: ms.round()));
        return SizedBox(
          height: 24,
          child: Row(
            children: [
              SizedBox(width: side, child: Text(clock(at), style: style)),
              Expanded(
                child: RepaintBoundary(
                  child: usesLiquidGlass(context)
                      ? GlassScrubber(
                          value: at.inMilliseconds.toDouble(),
                          max: max,
                          color: scheme.onSurface,
                          thin: true,
                          onSeek: loading ? null : seek,
                        )
                      : SquigglySlider(
                          value: at.inMilliseconds.toDouble(),
                          max: max,
                          animate: audio.isPlaying && !loading,
                          onChanged: loading ? null : seek,
                        ),
                ),
              ),
              SizedBox(
                width: side,
                child:
                    Text(clock(known), textAlign: TextAlign.end, style: style),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.on = false,
    this.size = 20,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool on;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      iconSize: size,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      style:
          IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      icon: AppIcon(icon,
          color: on
              ? scheme.primary
              : size > 20
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant),
    );
  }
}
