import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../widgets/app_scaffold.dart';
import 'package:provider/provider.dart';

import '../models/track.dart';
import '../providers/audio_provider.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import '../widgets/back_chip.dart';
import '../widgets/collection_header.dart';
import '../widgets/song_columns.dart';
import '../widgets/square_art.dart';
import '../widgets/track_list_item.dart';
import '../widgets/track_options_sheet.dart';
import '../widgets/page_mini_player.dart';
import '../widgets/app_icon.dart';
import '../widgets/section_header.dart';

// see all target for the local sections
class TrackListPage extends StatefulWidget {
  final String title;
  final String? subtitle;
  final List<Track> tracks;
  final String? cover;
  final String? playlistId;
  final VoidCallback? onOptions;

  const TrackListPage({
    super.key,
    required this.title,
    required this.tracks,
    this.subtitle,
    this.cover,
    this.playlistId,
    this.onOptions,
  });

  @override
  State<TrackListPage> createState() => _TrackListPageState();
}

class _TrackListPageState extends State<TrackListPage> {
  // wide windows get a centered column instead of an edge-to-edge phone layout
  static const double _desktopMaxContentWidth = kPageMaxWidth;

  bool _grid = false;

  Widget _coverArt(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fallback = Container(
      color: scheme.surfaceContainerHigh,
      child: AppIcon(Icons.album_rounded,
          size: 64, color: scheme.onSurfaceVariant),
    );
    Widget img;
    final cover = widget.cover;
    if (cover == null) {
      img = fallback;
    } else if (cover.startsWith('http')) {
      img = CachedNetworkImage(
        imageUrl: cover,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => fallback,
      );
    } else {
      img = Image.file(
        File(cover),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      );
    }
    return img;
  }

  String? _totalMinutes() {
    if (widget.tracks.any((t) => t.duration == Duration.zero)) return null;
    final total =
        widget.tracks.fold(Duration.zero, (sum, t) => sum + t.duration);
    final mins = total.inMinutes;
    if (mins == 0) return null;
    return mins < 60 ? '$mins min' : '${mins ~/ 60} hr ${mins % 60} min';
  }

  String? _ytId(Track track) {
    final uri = Uri.tryParse(track.sourceUrl ?? track.path);
    final v = uri?.queryParameters['v'];
    if (v != null) return v;
    if (uri != null &&
        uri.host.contains('youtu.be') &&
        uri.pathSegments.isNotEmpty) {
      return uri.pathSegments.first;
    }
    return null;
  }

  Widget _gridItem(BuildContext context, Track track) {
    final scheme = Theme.of(context).colorScheme;
    final id = _ytId(track);
    return InkWell(
      borderRadius: BorderRadius.circular(rXl),
      onTap: () => context
          .read<AudioProvider>()
          .playTrack(track, playlist: widget.tracks),
      // right-click mirrors the long-press options menu on desktop
      onSecondaryTapUp: isDesktop
          ? (d) => showTrackOptionsSheet(context, track,
              playlistId: widget.playlistId, anchor: d.globalPosition)
          : null,
      onLongPress: isDesktop
          ? () => showTrackOptionsSheet(context, track,
              playlistId: widget.playlistId)
          : null,
      hoverColor: isDesktop ? scheme.primary.withValues(alpha: 0.04) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SquareArt(
            bytes: track.albumArt,
            url: id != null ? 'https://i.ytimg.com/vi/$id/mqdefault.jpg' : null,
            radius: rMd,
          ),
          const SizedBox(height: 8),
          Text(
            track.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          Text(
            track.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // extra horizontal padding centers the content column on wide windows;
    // zero on mobile so the phone layout is untouched
    final width = MediaQuery.sizeOf(context).width;
    final hPad =
        isDesktop ? math.max(0.0, (width - _desktopMaxContentWidth) / 2) : 0.0;
    final columns = songColumns(context, widget.tracks);
    return Selector<AudioProvider, bool>(
      selector: (_, audio) => audio.currentTrack != null,
      builder: (context, hasPlayer, _) => AppScaffold(
        bottomNavigationBar: PageMiniPlayer(hasPlayer: hasPlayer),
        body: CustomScrollView(
          slivers: [
            SliverAppBar(
              backgroundColor: usesLiquidGlass(context)
                  ? Colors.transparent
                  : Theme.of(context).colorScheme.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              leadingWidth: usesLiquidGlass(context) ? 64 : null,
              leading: Padding(
                padding:
                    EdgeInsets.only(left: usesLiquidGlass(context) ? 8 : 0),
                child: const BackChip(),
              ),
              actions: [
                IconButton(
                  tooltip: isDesktop
                      ? (_grid ? 'Show as list' : 'Show as grid')
                      : null,
                  icon: AppIcon(_grid
                      ? Icons.view_list_rounded
                      : Icons.grid_view_rounded),
                  onPressed: () => setState(() => _grid = !_grid),
                ),
                if (widget.onOptions != null)
                  IconButton(
                    tooltip: isDesktop ? 'More options' : null,
                    icon: const AppIcon(Icons.more_vert_rounded),
                    onPressed: widget.onOptions,
                  ),
                const SizedBox(width: 8),
              ],
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20 + hPad, 4, 20 + hPad, 0),
                child: isDesktop
                    ? _desktopHeader(context)
                    : _mobileHeader(context),
              ),
            ),
            if (columns != null && !_grid)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                    hPad + (usesLiquidGlass(context) ? 16 : 12),
                    12,
                    hPad + (usesLiquidGlass(context) ? 16 : 12),
                    0),
                sliver: SliverToBoxAdapter(
                    child: SongHeader(columns: columns, numbered: true)),
              ),
            if (_grid)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(20 + hPad, 8, 20 + hPad, 32),
                sliver: SliverGrid(
                  gridDelegate: isDesktop
                      ? const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 240,
                          childAspectRatio: 0.72,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 20,
                        )
                      : const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: 0.62,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 16,
                        ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) =>
                        _gridItem(context, widget.tracks[index]),
                    childCount: widget.tracks.length,
                  ),
                ),
              )
            else
              SliverPadding(
                // aligns the list content with the header on desktop
                padding: EdgeInsets.symmetric(
                    horizontal: hPad + (usesLiquidGlass(context) ? 16 : 12)),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => TrackListItem(
                      track: widget.tracks[index],
                      index: index + 1,
                      columns: columns,
                      playlist: widget.tracks,
                      playlistId: widget.playlistId,
                    ),
                    childCount: widget.tracks.length,
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }

  Widget _mobileHeader(BuildContext context) {
    return Column(
      children: [
        CollectionHeader(
          art: _coverArt(context),
          title: widget.title,
          subtitle: [
            if (widget.subtitle != null) widget.subtitle!,
            '${widget.tracks.length} songs',
            if (_totalMinutes() case final length?) length,
          ].join(' • '),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: _playButton(context)),
            const SizedBox(width: 12),
            Expanded(child: _shuffleButton(context)),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  // horizontal desktop header: cover on the left, details and
  // fixed-width actions on the right
  Widget _desktopHeader(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(rXl),
          child: SizedBox.square(dimension: 180, child: _coverArt(context)),
        ),
        const SizedBox(width: 32),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              _titleBlock(context),
              const SizedBox(height: 24),
              Row(
                children: [
                  SizedBox(width: 160, child: _playButton(context)),
                  const SizedBox(width: 12),
                  SizedBox(width: 160, child: _shuffleButton(context)),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ],
    );
  }

  Widget _titleBlock(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.title,
          style: textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (widget.subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            widget.subtitle!,
            style: textTheme.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            _chip(context, Icons.music_note_rounded,
                '${widget.tracks.length} songs'),
            const SizedBox(width: 8),
            if (_totalMinutes() case final length?)
              _chip(context, Icons.schedule_rounded, length),
          ],
        ),
      ],
    );
  }

  Widget _playButton(BuildContext context) {
    if (usesLiquidGlass(context)) {
      return glassActionButton(
          context,
          CupertinoIcons.play_fill,
          'Play',
          widget.tracks.isEmpty
              ? null
              : () => context
                  .read<AudioProvider>()
                  .playTrack(widget.tracks.first, playlist: widget.tracks));
    }
    return FilledButton.icon(
      onPressed: widget.tracks.isEmpty
          ? null
          : () => context.read<AudioProvider>().playTrack(
                widget.tracks.first,
                playlist: widget.tracks,
              ),
      icon: const AppIcon(Icons.play_arrow_rounded),
      label: const Text('Play'),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rXl),
        ),
      ),
    );
  }

  Widget _shuffleButton(BuildContext context) {
    if (usesLiquidGlass(context)) {
      return glassActionButton(
          context,
          CupertinoIcons.shuffle,
          'Shuffle',
          widget.tracks.isEmpty
              ? null
              : () {
                  final shuffled = List<Track>.from(widget.tracks)..shuffle();
                  context
                      .read<AudioProvider>()
                      .playTrack(shuffled.first, playlist: shuffled);
                });
    }
    return FilledButton.tonalIcon(
      onPressed: widget.tracks.isEmpty
          ? null
          : () {
              final shuffled = List<Track>.from(widget.tracks)..shuffle();
              context.read<AudioProvider>().playTrack(
                    shuffled.first,
                    playlist: shuffled,
                  );
            },
      icon: const AppIcon(Icons.shuffle_rounded),
      label: const Text('Shuffle'),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rXl),
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(rLg),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}
