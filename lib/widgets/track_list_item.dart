import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:provider/provider.dart';
import '../models/track.dart';
import '../providers/audio_provider.dart';
import '../providers/library_provider.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import 'quality_tag.dart';
import 'square_art.dart';
import 'track_options_sheet.dart';
import 'stream_song_row.dart';
import 'app_icon.dart';

class TrackListItem extends StatefulWidget {
  final Track track;
  final int? index;
  final List<Track>? playlist;
  final String? playlistId;

  final int slot;
  final int count;

  const TrackListItem({
    super.key,
    required this.track,
    this.index,
    this.playlist,
    this.playlistId,
    this.slot = -1,
    this.count = 0,
  });

  @override
  State<TrackListItem> createState() => _TrackListItemState();
}

class _TrackListItemState extends State<TrackListItem> {
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Selector<AudioProvider, (bool, bool)>(
      selector: (_, a) {
        final current = a.currentTrack?.id == widget.track.id;
        return (current, current && a.isPlaying);
      },
      builder: (context, state, child) {
        final audio = context.read<AudioProvider>();
        final (isCurrent, isPlaying) = state;
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        if (usesLiquidGlass(context)) {
          void more() => showTrackOptionsSheet(context, widget.track,
              playlistId: widget.playlistId);
          return GlassSongRow(
            leading: _artwork(theme, isPlaying, isCurrent),
            title: widget.track.title,
            tag: widget.track.losslessTag,
            subtitle: _subtitle(widget.track),
            current: isCurrent,
            onMore: more,
            onMoreAt: isDesktop
                ? (at) => showTrackOptionsSheet(context, widget.track,
                    playlistId: widget.playlistId, anchor: at)
                : null,
            onTap: () => audio.playTrack(widget.track,
                playlist: widget.playlist ??
                    Provider.of<LibraryProvider>(context, listen: false)
                        .allTracks),
          );
        }

        final radius = groupedRadius(widget.slot, widget.count,
            lifted: _pressed || isCurrent);

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Material(
            color: widget.slot < 0
                ? Colors.transparent
                : colorScheme.surfaceContainerLow,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onHighlightChanged: (v) => setState(() => _pressed = v),
              onFocusChange: (f) => setState(() => _focused = f && !isTv),
              onTap: () {
                final library = Provider.of<LibraryProvider>(
                  context,
                  listen: false,
                );
                audio.playTrack(widget.track,
                    playlist: widget.playlist ?? library.allTracks);
              },
              onLongPress: () => showTrackOptionsSheet(context, widget.track,
                  playlistId: widget.playlistId),
              onSecondaryTapUp: isDesktop
                  ? (_) => showTrackOptionsSheet(context, widget.track,
                      playlistId: widget.playlistId)
                  : null,
              borderRadius: radius,
              hoverColor:
                  colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              splashColor: colorScheme.primary.withValues(alpha: 0.05),
              highlightColor: colorScheme.primary.withValues(alpha: 0.04),
              child: AnimatedContainer(
                duration: EMotion.fast,
                curve: EMotion.standard,
                padding: EdgeInsets.symmetric(
                    horizontal: 8, vertical: isDesktop ? 4 : 6),
                decoration: BoxDecoration(
                  color: isCurrent
                      ? colorScheme.secondaryContainer
                      : Colors.transparent,
                  borderRadius: radius,
                  border: Border.all(
                    color: _focused ? colorScheme.primary : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Row(
                  children: [
                    if (widget.index != null) ...[
                      SizedBox(
                        width: isTv ? 32 : 24,
                        child: Text(
                          '${widget.index}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: isCurrent
                                ? colorScheme.primary
                                : colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                            fontSize: isTv ? 16 : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    _artwork(theme, isPlaying, isCurrent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(children: [
                            Flexible(
                                child: Text(
                              widget.track.title,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: isCurrent
                                    ? colorScheme.onSecondaryContainer
                                    : colorScheme.onSurface,
                                fontWeight: isCurrent
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                fontSize: isTv ? 17 : null,
                                height: 1.25,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            )),
                            if (widget.track.losslessTag case final tag?)
                              QualityTag(tag)
                          ]),
                          const SizedBox(height: 2),
                          Text(
                            _subtitle(widget.track),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: isTv ? 14 : (isDesktop ? 12.5 : 12),
                              height: 1.3,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    AnimatedOpacity(
                      duration: EMotion.fast,
                      opacity: isDesktop && !isCurrent ? 0.5 : 0.85,
                      child: IconButton(
                        tooltip: 'More options',
                        onPressed: () {
                          showTrackOptionsSheet(context, widget.track,
                              playlistId: widget.playlistId);
                        },
                        icon: AppIcon(
                          Icons.more_vert_rounded,
                          size: isTv ? 22 : 20,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: BoxConstraints(
                          minWidth: isTv ? 44 : 40,
                          minHeight: isTv ? 44 : 40,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _artwork(ThemeData theme, bool isPlaying, bool isCurrent) {
    return MorphArt(
      art: ColoredBox(
        color: theme.colorScheme.surfaceContainerHighest,
        child: _artFor(widget.track, theme.colorScheme),
      ),
      current: isCurrent,
      playing: isPlaying,
      size: isTv
          ? 60
          : isDesktop
              ? 44
              : usesLiquidGlass(context)
                  ? 48
                  : 52,
    );
  }

  String _subtitle(Track track) {
    final online = track.isOnline && !track.isServer;
    final tail = online ? 'YouTube' : track.album;
    return tail.isEmpty ? track.artist : '${track.artist} • $tail';
  }

  String? _ytId(Track track) {
    final uri = Uri.tryParse(track.sourceUrl ?? track.path);
    return uri?.queryParameters['v'] ??
        (uri != null &&
                uri.host.contains('youtu.be') &&
                uri.pathSegments.isNotEmpty
            ? uri.pathSegments.first
            : null);
  }

  Widget _artFor(Track track, ColorScheme colorScheme) {
    final fallback = Center(
      child: AppIcon(
        Icons.music_note_rounded,
        color: colorScheme.onSurfaceVariant,
        size: 24,
      ),
    );
    if (track.albumArt != null) {
      return Image.memory(
        track.albumArt!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => fallback,
      );
    }
    if (track.isServer) return SquareArt(url: track.thumbnailUrl, radius: 0);
    final id = _ytId(track);
    if (id != null) {
      return CachedNetworkImage(
        imageUrl: 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
        fit: BoxFit.cover,
        placeholder: (_, __) =>
            Container(color: colorScheme.surfaceContainerHighest),
        errorWidget: (_, __, ___) => fallback,
      );
    }
    return fallback;
  }
}
