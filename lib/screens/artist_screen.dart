import 'package:flutter/material.dart';
import '../widgets/app_scaffold.dart';
import 'package:provider/provider.dart';

import '../models/track.dart';
import '../providers/audio_provider.dart';
import '../services/ytmusic_service.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import '../widgets/art_card.dart';
import '../widgets/back_chip.dart';
import '../widgets/loading_indicator.dart';
import '../widgets/square_art.dart';
import '../widgets/track_options_sheet.dart';
import 'section_page.dart';
import '../widgets/app_icon.dart';

// widest the content is allowed to stretch on desktop windows
const double _desktopMaxWidth = 1100;

class ArtistScreen extends StatefulWidget {
  final String browseId;
  final String? name;

  const ArtistScreen({super.key, required this.browseId, this.name});

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  final _ytm = const YtMusicService();
  Map<String, dynamic>? _artist;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final a = await _ytm.getArtist(widget.browseId);
    if (!mounted) return;
    setState(() {
      _artist = a;
      _loading = false;
    });
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    await _load();
  }

  void _openPlaylist(Map<String, dynamic> pl) {
    final id = pl['playlistId'] as String?;
    if (id == null) return;
    final isAlbum = pl['type'] == 'album';
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SectionPage(
        title: pl['title'] as String? ?? 'Album',
        cover: pl['thumbnail'] as String?,
        itemsFuture:
            isAlbum ? _ytm.getAlbumSongs(id) : _ytm.getPlaylistSongs(id),
        isListView: true,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = _artist?['name'] as String? ?? widget.name ?? 'Artist';
    final songs =
        (_artist?['songs'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final shelves =
        (_artist?['shelves'] as List?)?.cast<Map<String, dynamic>>() ??
            const [];

    // creators without a real artist page give us nothing to show
    if (!_loading && songs.isEmpty && shelves.isEmpty) {
      return AppScaffold(
        appBar: AppBar(
          title: Text(name),
          backgroundColor: scheme.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: const BackChip(),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(Icons.person_off_rounded,
                    size: 56, color: scheme.onSurfaceVariant),
                const SizedBox(height: 16),
                Text(
                    _artist == null
                        ? 'Couldnt load this artist'
                        : 'No artist page',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(
                  _artist == null
                      ? 'Check your connection and try again.'
                      : '$name doesn\'t have an artist page on YouTube Music.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                if (_artist == null)
                  TextButton(onPressed: _refresh, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      );
    }

    return AppScaffold(
      body: _loading
          ? const Center(child: KashouLoader())
          : LayoutBuilder(
              builder: (context, constraints) {
                final contentWidth =
                    isDesktop && constraints.maxWidth > _desktopMaxWidth
                        ? _desktopMaxWidth
                        : constraints.maxWidth;
                // song rows split into columns once there is room for them
                final songColumns = !isDesktop
                    ? 1
                    : contentWidth >= 900
                        ? 3
                        : contentWidth >= 620
                            ? 2
                            : 1;
                final scrollView = CustomScrollView(
                  slivers: [
                    SliverAppBar.large(
                      expandedHeight: 260,
                      pinned: true,
                      backgroundColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      elevation: 0,
                      scrolledUnderElevation: 0,
                      leading: isDesktop
                          ? const Tooltip(message: 'Back', child: BackChip())
                          : const BackChip(),
                      actions: [
                        if (isDesktop)
                          IconButton(
                            tooltip: 'Refresh',
                            onPressed: _refresh,
                            icon: const AppIcon(Icons.refresh_rounded),
                          ),
                      ],
                      flexibleSpace: FlexibleSpaceBar(
                        title: Text(name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        background: _artist?['thumbnail'] != null
                            ? Stack(
                                fit: StackFit.expand,
                                children: [
                                  SquareArt(
                                      url: _artist!['thumbnail'] as String?,
                                      radius: 0),
                                  const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.transparent,
                                          Colors.black54
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Container(color: scheme.surfaceContainerHigh),
                      ),
                    ),
                    if (songs.isNotEmpty) ...[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                          child: Text('Songs',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700)),
                        ),
                      ),
                      if (songColumns > 1)
                        SliverGrid.builder(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: songColumns,
                            mainAxisExtent: 72,
                          ),
                          itemCount: songs.length,
                          itemBuilder: (_, i) => _songRow(songs[i], songs),
                        )
                      else
                        SliverList.builder(
                          itemCount: songs.length,
                          itemBuilder: (_, i) => _songRow(songs[i], songs),
                        ),
                    ],
                    for (final shelf in shelves)
                      SliverToBoxAdapter(child: _buildShelf(shelf)),
                    const SliverToBoxAdapter(child: SizedBox(height: 32)),
                  ],
                );
                if (!isDesktop) return scrollView;
                return Center(
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: _desktopMaxWidth),
                    child: scrollView,
                  ),
                );
              },
            ),
    );
  }

  Track _toTrack(Map<String, dynamic> song) {
    final url = song['url'] as String? ??
        'https://www.youtube.com/watch?v=${song['id']}';
    return Track(
      id: song['id'] as String? ?? '',
      title: song['title'] as String? ?? 'Unknown',
      artist: song['channel'] as String? ?? '',
      album: '',
      path: url,
      duration: song['duration'] is int
          ? Duration(seconds: song['duration'] as int)
          : Duration.zero,
      sourceUrl: url,
      artistId: song['artistId'] as String? ?? widget.browseId,
      views: song['views'] as String?,
      thumbnailUrl: song['thumbnail'] as String?,
    );
  }

  void _play(Map<String, dynamic> song, List<Map<String, dynamic>> all) {
    final audio = Provider.of<AudioProvider>(context, listen: false);
    audio.playTrack(_toTrack(song), playlist: all.map(_toTrack).toList());
  }

  Widget _songRow(Map<String, dynamic> song, List<Map<String, dynamic>> all) {
    final scheme = Theme.of(context).colorScheme;
    final track = _toTrack(song);
    final tile = ListTile(
      onTap: () => _play(song, all),
      onLongPress: () => showTrackOptionsSheet(context, track),
      leading:
          SquareArt(url: song['thumbnail'] as String?, size: 48, radius: rSm),
      title: Text(song['title'] as String? ?? '',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(song['channel'] as String? ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: scheme.onSurfaceVariant)),
      trailing:
          AppIcon(Icons.play_arrow_rounded, color: scheme.onSurfaceVariant),
    );
    if (!isDesktop) return tile;
    return GestureDetector(
      onSecondaryTapDown: (d) =>
          showTrackOptionsSheet(context, track, anchor: d.globalPosition),
      child: tile,
    );
  }

  Widget _buildShelf(Map<String, dynamic> shelf) {
    final items = (shelf['items'] as List).cast<Map<String, dynamic>>();
    final title = shelf['title'] as String? ?? '';
    if (isDesktop) {
      // horizontal shelves are awkward with a mouse; wrap the cards instead
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 16,
              runSpacing: 20,
              children: [for (final item in items) _shelfCard(item)],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Text(title,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ),
        SizedBox(
          height: ArtCard.heightFor(),
          child: RepaintBoundary(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 16),
              itemBuilder: (_, i) => ArtCard(
                thumbnail: items[i]['thumbnail'] as String?,
                title: items[i]['title'] as String? ?? '',
                subtitle: items[i]['subtitle'] as String?,
                onTap: () => _openPlaylist(items[i]),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _shelfCard(Map<String, dynamic> item) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: ArtCard(
        thumbnail: item['thumbnail'] as String?,
        title: item['title'] as String? ?? '',
        subtitle: item['subtitle'] as String?,
        onTap: () => _openPlaylist(item),
      ),
    );
  }
}
