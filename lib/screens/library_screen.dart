import 'dart:io';

import '../widgets/app_search_field.dart';
import '../widgets/player_nav_bar.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import '../widgets/app_scaffold.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../providers/library_provider.dart';
import '../services/download_manager.dart';
import '../services/download_store.dart';
import '../services/ytmusic_service.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../widgets/loading_indicator.dart';
import '../widgets/m3e_button_group.dart';
import '../widgets/m3e_list.dart';
import '../widgets/m3e_menu.dart';
import '../widgets/m3e_progress.dart';
import '../widgets/settings_tiles.dart';
import '../widgets/sheet_handle.dart';
import '../utils/app_messenger.dart';
import '../utils/platform.dart';
import '../providers/audio_provider.dart';
import '../widgets/track_list_item.dart';
import '../widgets/album_card.dart';
import '../widgets/artist_card.dart';
import 'track_list_page.dart';
import 'youtube_history_screen.dart';
import '../widgets/section_header.dart';
import '../widgets/empty_shape.dart';
import '../widgets/import_sheet.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_icon.dart';
import '../widgets/round_glass_button.dart';
import '../widgets/stream_song_row.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final _chipKeys = List.generate(6, (_) => GlobalKey());
  int _lastChip = 0;
  String _sortMode = 'added';
  List<String> _tabOrder = List.of(_defaultTabs);

  // roomy desktop windows get a wider centered column than phones/tablets
  static const double _desktopContentWidth = 1200;

  // desktop lists/grids get a draggable scrollbar, so each tab keeps a
  // controller; mobile stays controller-less
  final _tabScrollControllers = <String, ScrollController>{};

  ScrollController? _scrollControllerFor(String label) => isDesktop
      ? _tabScrollControllers.putIfAbsent(label, ScrollController.new)
      : null;

  double get _rowInset => usesLiquidGlass(context) ? 16 : 20;

  Widget _wrapTabScrollable(ScrollController? controller, Widget child) {
    if (!isDesktop || controller == null) return child;
    return Scrollbar(
      controller: controller,
      thumbVisibility: true,
      interactive: true,
      child: child,
    );
  }

  Future<List<Track>>? _downloads;
  int _doneCount = -1;

  void _onDownloads() {
    final n =
        DownloadManager.instance.jobs.where((j) => j.status == 'done').length;
    if (n == _doneCount) return;
    _doneCount = n;
    if (mounted) setState(() => _downloads = null);
  }

  @override
  void initState() {
    super.initState();
    DownloadManager.instance.addListener(_onDownloads);
    _tabController = TabController(length: 6, vsync: this);
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) {
        setState(() {
          _sortMode = prefs.getString('library_sort') ?? 'added';
          final saved = prefs.getStringList('library_tab_order');
          if (saved != null && saved.length == 6 && saved.toSet().length == 6) {
            _tabOrder = saved;
          }
        });
      }
    });
  }

  Widget _tabFor(String label, LibraryProvider library, double bottomPadding) {
    final controller = _scrollControllerFor(label);
    switch (label) {
      case 'Liked':
        return _buildLikedTab(library, bottomPadding, controller);
      case 'Songs':
        return _buildSongsTab(library, bottomPadding, controller);
      case 'Albums':
        return _buildAlbumsTab(library, bottomPadding, controller);
      case 'Artists':
        return _buildArtistsTab(library, bottomPadding, controller);
      case 'Playlists':
        return _buildPlaylistsTab(library, bottomPadding, controller);
      default:
        return _buildDownloadsTab(bottomPadding, controller);
    }
  }

  List<Track> _sorted(List<Track> tracks) {
    if (_sortMode == 'added') return tracks;
    final out = List<Track>.from(tracks);
    switch (_sortMode) {
      case 'title':
        out.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case 'artist':
        out.sort(
            (a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
        break;
      case 'duration':
        out.sort((a, b) => a.duration.compareTo(b.duration));
        break;
    }
    return out;
  }

  List<Track> _filtered(List<Track> tracks) {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return tracks;
    return tracks
        .where((t) =>
            t.title.toLowerCase().contains(q) ||
            t.artist.toLowerCase().contains(q) ||
            t.album.toLowerCase().contains(q))
        .toList();
  }

  @override
  void dispose() {
    DownloadManager.instance.removeListener(_onDownloads);
    _tabController.dispose();
    _searchController.dispose();
    for (final controller in _tabScrollControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _revealChip(int i) {
    if (isDesktop) return; // all chips stay visible in the wrapped desktop rail
    if (i == _lastChip) return;
    _lastChip = i;
    final ctx = _chipKeys[i].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.5,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  static const _defaultTabs = [
    'Liked',
    'Songs',
    'Albums',
    'Artists',
    'Playlists',
    'Downloads',
  ];
  static const _tabIcons = {
    'Liked': Icons.favorite_rounded,
    'Songs': Icons.music_note_rounded,
    'Albums': Icons.album_rounded,
    'Artists': Icons.person_rounded,
    'Playlists': Icons.playlist_play_rounded,
    'Downloads': Icons.download_done_rounded,
  };

  PreferredSizeWidget _buildChipTabs() {
    final labels = _tabOrder;
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: AnimatedBuilder(
        animation: _tabController.animation!,
        builder: (context, _) {
          final sel = _tabController.animation!.value.round();
          WidgetsBinding.instance.addPostFrameCallback((_) => _revealChip(sel));
          return SizedBox(
            height: 64,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: M3EButtonGroup(
                labels: labels,
                icons: [for (final label in labels) _tabIcons[label]!],
                itemKeys: _chipKeys,
                selected: sel,
                onSelected: _tabController.animateTo,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _centeredContent(Widget child) {
    if (!isDesktop) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        final extra = constraints.maxWidth - _desktopContentWidth;
        if (extra <= 0) return child;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: extra / 2),
          child: child,
        );
      },
    );
  }

  Widget _buildSearchBar(BuildContext context) {
    if (usesLiquidGlass(context)) {
      return _centeredContent(
        Padding(
          padding: EdgeInsets.fromLTRB(20, isWideLayout ? 16 : 8, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: searchFieldHeight,
                  child: AppSearchField(
                    controller: _searchController,
                    placeholder: 'Search library...',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (isDesktop)
                RoundGlassButton(
                  size: searchFieldHeight,
                  icon: const AppIcon(CupertinoIcons.refresh),
                  semanticLabel: 'Rescan library',
                  onPressed: () => Provider.of<LibraryProvider>(
                    context,
                    listen: false,
                  ).scanLibrary(force: true),
                ),
              if (isDesktop) const SizedBox(width: 8),
              Builder(
                builder: (buttonContext) => RoundGlassButton(
                  size: searchFieldHeight,
                  icon: const AppIcon(CupertinoIcons.ellipsis),
                  semanticLabel: 'Library options',
                  onPressed: () {
                    final box = buttonContext.findRenderObject() as RenderBox?;
                    _showLibraryOptions(
                      context,
                      anchor: box == null
                          ? null
                          : box.localToGlobal(Offset.zero) & box.size,
                    );
                  },
                ),
              ),
              if (!isWideLayout) ...[
                const SizedBox(width: 8),
                RoundGlassButton(
                  size: searchFieldHeight,
                  icon: const AppIcon(CupertinoIcons.settings),
                  semanticLabel: 'Settings',
                  onPressed: () => Navigator.pushNamed(context, '/settings'),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return _centeredContent(
      Padding(
        padding: EdgeInsets.fromLTRB(16, isDesktop ? 16 : 8, 16, 8),
        child: searchRow(
            context,
            SizedBox(
              height: 48,
              child: TextField(
                controller: _searchController,
                style: Theme.of(context).textTheme.bodyLarge,
                decoration: searchDecoration(
                  context,
                  'Search library',
                  suffix: AnimatedSwitcher(
                    duration: EMotion.fast,
                    child: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const AppIcon(Icons.close_rounded),
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : _buildSearchActions(context),
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            settings: _searchController.text.isEmpty),
      ),
    );
  }

  Widget _buildSearchActions(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isDesktop)
          IconButton(
            icon: const AppIcon(Icons.refresh_rounded),
            tooltip: 'Rescan library',
            onPressed: () => Provider.of<LibraryProvider>(
              context,
              listen: false,
            ).scanLibrary(force: true),
          ),
        Builder(
          builder: (buttonContext) => IconButton(
            icon: const AppIcon(Icons.more_vert_rounded),
            tooltip: 'Library options',
            onPressed: () {
              final box = buttonContext.findRenderObject() as RenderBox?;
              _showLibraryOptions(
                context,
                anchor: box == null
                    ? null
                    : box.localToGlobal(Offset.zero) & box.size,
              );
            },
          ),
        ),
      ],
    );
  }

  void _goToTab(String name) {
    final idx = _tabOrder.indexOf(name);
    if (idx != -1) _tabController.animateTo(idx);
  }

  Widget _statChip(BuildContext context, IconData icon, int count, String label,
      {VoidCallback? onTap}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (usesLiquidGlass(context)) {
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Text('$count $label',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant)),
        ),
      );
    }

    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(rSm),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(icon, size: 18, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(
                '$count',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AppScaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: scheme.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildSearchBar(context),
            Expanded(
              child: _centeredContent(
                Consumer2<LibraryProvider, AudioProvider>(
                  builder: (context, library, audioProvider, child) {
                    if (library.isScanning && library.allTracks.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 220,
                              child: M3EProgressBar(
                                value: library.scanProgress,
                                animate: true,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Scanning library... ${(library.scanProgress * 100).toInt()}%',
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ],
                        ),
                      );
                    }

                    final keyboardHeight =
                        MediaQuery.of(context).viewInsets.bottom;
                    final showMiniPlayer = audioProvider.currentTrack != null &&
                        keyboardHeight == 0;
                    final bottomPadding =
                        contentBottomInset(context, playing: showMiniPlayer);

                    return NestedScrollView(
                      headerSliverBuilder: (context, innerBoxIsScrolled) {
                        final songCount = library.allTracks.length;
                        final albumCount = library.albums.length;
                        final artistCount = library.artists.length;
                        final playlistCount = library.playlists.length;

                        return [
                          SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(20, 8, 20, 12),
                                  child: Text(
                                    'Library',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.5,
                                        ),
                                  ),
                                ),
                                if (!usesLiquidGlass(context))
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 20),
                                    child: Row(
                                      children: [
                                        _statChip(
                                          context,
                                          Icons.music_note_rounded,
                                          songCount,
                                          'songs',
                                          onTap: () => _goToTab('Songs'),
                                        ),
                                        const SizedBox(width: 8),
                                        _statChip(
                                          context,
                                          Icons.album_rounded,
                                          albumCount,
                                          'albums',
                                          onTap: () => _goToTab('Albums'),
                                        ),
                                        const SizedBox(width: 8),
                                        _statChip(
                                          context,
                                          Icons.person_rounded,
                                          artistCount,
                                          'artists',
                                          onTap: () => _goToTab('Artists'),
                                        ),
                                        const SizedBox(width: 8),
                                        _statChip(
                                          context,
                                          Icons.playlist_play_rounded,
                                          playlistCount,
                                          'playlists',
                                          onTap: () => _goToTab('Playlists'),
                                        ),
                                      ],
                                    ),
                                  ),
                                const SizedBox(height: 8),
                              ],
                            ),
                          ),
                          SliverPersistentHeader(
                            pinned: true,
                            delegate: _ChipTabsHeaderDelegate(
                              child: _buildChipTabs(),
                            ),
                          ),
                        ];
                      },
                      body: TabBarView(
                        controller: _tabController,
                        children: [
                          for (final label in _tabOrder)
                            _tabFor(label, library, bottomPadding),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLikedTab(LibraryProvider library, double bottomPadding,
      ScrollController? controller) {
    final favoriteTracks = _sorted(_filtered(library.favoriteTracks));

    if (favoriteTracks.isEmpty) {
      return EmptyShape(
        icon: Icons.favorite_rounded,
        title: 'no liked songs yet',
        body: 'tap the heart on songs you love',
      );
    }

    final localTracks =
        favoriteTracks.where((track) => !track.isOnline).toList();
    final onlineTracks =
        favoriteTracks.where((track) => track.isOnline).toList();

    return _wrapTabScrollable(
      controller,
      ListView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(_rowInset, 16, _rowInset, bottomPadding),
        children: [
          if (onlineTracks.isNotEmpty) ...[
            _buildSectionHeader(
              context,
              title: 'Online Songs',
              subtitle: '${onlineTracks.length} tracks',
            ),
            const SizedBox(height: 8),
            _trackGroup(onlineTracks),
            if (localTracks.isNotEmpty) const SizedBox(height: 24),
          ],
          if (localTracks.isNotEmpty) ...[
            _buildSectionHeader(
              context,
              title: 'Local Songs',
              subtitle: '${localTracks.length} tracks',
            ),
            const SizedBox(height: 8),
            _trackGroup(localTracks),
          ],
        ],
      ),
    );
  }

  Widget _trackGroup(List<Track> tracks) {
    final rows = <Widget>[];
    for (var i = 0; i < tracks.length; i++) {
      if (i > 0) rows.add(const SizedBox(height: 2));
      rows.add(TrackListItem(track: tracks[i], slot: i, count: tracks.length));
    }
    return Column(children: rows);
  }

  Widget _buildSectionHeader(BuildContext context,
      {required String title, required String subtitle}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: SectionHeader(title, subtitle: subtitle),
    );
  }

  Widget _buildSongsTab(LibraryProvider library, double bottomPadding,
      ScrollController? controller) {
    final tracks = _sorted(_searchController.text.isEmpty
        ? library.allTracks
        : library.searchTracks(_searchController.text));

    if (tracks.isEmpty) {
      return EmptyShape(
        icon: _searchController.text.isEmpty
            ? Icons.music_note_rounded
            : Icons.search_off_rounded,
        title:
            _searchController.text.isEmpty ? 'no songs yet' : 'nothing matches',
        body: _searchController.text.isEmpty
            ? 'add some music to get started'
            : 'try a different search',
        action: _searchController.text.isEmpty
            ? FilledButton(
                onPressed: () => library.scanLibrary(force: true),
                child: const Text('scan library'),
              )
            : null,
      );
    }

    return _wrapTabScrollable(
      controller,
      ListView.builder(
        controller: controller,
        padding: EdgeInsets.fromLTRB(_rowInset, 0, _rowInset, bottomPadding),
        itemCount: tracks.length,
        itemBuilder: (context, index) => TrackListItem(
          track: tracks[index],
          slot: index,
          count: tracks.length,
        ),
      ),
    );
  }

  // desktop packs as many cover columns as the centered column allows;
  // mobile keeps the fixed 3-up phone grid
  SliverGridDelegate get _coverGridDelegate => isDesktop
      ? const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 220,
          childAspectRatio: 0.72,
          crossAxisSpacing: 12,
          mainAxisSpacing: 16,
        )
      : const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          childAspectRatio: 0.7,
          crossAxisSpacing: 12,
          mainAxisSpacing: 16,
        );

  Widget _buildAlbumsTab(LibraryProvider library, double bottomPadding,
      ScrollController? controller) {
    final albums = _searchController.text.isEmpty
        ? library.albums
        : library.searchAlbums(_searchController.text);

    if (albums.isEmpty) {
      return EmptyShape(
        icon: _searchController.text.isEmpty
            ? Icons.album_rounded
            : Icons.search_off_rounded,
        title: _searchController.text.isEmpty
            ? 'no albums yet'
            : 'nothing matches',
        body: _searchController.text.isEmpty
            ? 'albums from your files land here'
            : 'try a different search',
      );
    }

    return _wrapTabScrollable(
      controller,
      GridView.builder(
        controller: controller,
        padding: EdgeInsets.fromLTRB(20, 16, 20, bottomPadding),
        gridDelegate: _coverGridDelegate,
        itemCount: albums.length,
        itemBuilder: (context, index) {
          return AlbumCard(album: albums[index]);
        },
      ),
    );
  }

  Widget _buildArtistsTab(LibraryProvider library, double bottomPadding,
      ScrollController? controller) {
    final artists = _searchController.text.isEmpty
        ? library.artists
        : library.searchArtists(_searchController.text);

    if (artists.isEmpty) {
      return EmptyShape(
        icon: _searchController.text.isEmpty
            ? Icons.person_rounded
            : Icons.search_off_rounded,
        title: _searchController.text.isEmpty
            ? 'no artists yet'
            : 'nothing matches',
        body: _searchController.text.isEmpty
            ? 'artists from your files land here'
            : 'try a different search',
      );
    }

    return _wrapTabScrollable(
      controller,
      GridView.builder(
        controller: controller,
        padding: EdgeInsets.fromLTRB(20, 16, 20, bottomPadding),
        gridDelegate: _coverGridDelegate,
        itemCount: artists.length,
        itemBuilder: (context, index) {
          return ArtistCard(artist: artists[index]);
        },
      ),
    );
  }

  Widget _buildDownloadsTab(
      double bottomPadding, ScrollController? controller) {
    return FutureBuilder<List<Track>>(
      future: _downloads ??= DownloadStore.tracks(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: KashouLoader());
        }
        final tracks = _sorted(_filtered(snapshot.data!));
        if (tracks.isEmpty) {
          return const EmptyShape(
            icon: Icons.download_done_rounded,
            title: 'nothing downloaded yet',
            body: 'songs you download play here without internet',
          );
        }
        return _wrapTabScrollable(
          controller,
          ListView.builder(
            controller: controller,
            padding:
                EdgeInsets.fromLTRB(_rowInset, 8, _rowInset, bottomPadding),
            itemCount: tracks.length,
            itemBuilder: (context, index) => TrackListItem(
              track: tracks[index],
              slot: index,
              count: tracks.length,
            ),
          ),
        );
      },
    );
  }

  Widget _buildPlaylistsTab(LibraryProvider library, double bottomPadding,
      ScrollController? controller) {
    final q = _searchController.text.trim().toLowerCase();
    final playlists = q.isEmpty
        ? library.playlists
        : library.playlists
            .where((p) => p.name.toLowerCase().contains(q))
            .toList();
    if (playlists.isEmpty) {
      return EmptyShape(
        icon: Icons.queue_music_rounded,
        title: 'no playlists yet',
        body: 'make one for your favourite songs',
        action: FilledButton(
          onPressed: () => _showCreatePlaylistDialog(context),
          child: const Text('new playlist'),
        ),
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < playlists.length; i++) {
      final playlist = playlists[i];
      final art = _playlistArt(playlist, Theme.of(context).colorScheme);
      final count = '${playlist.tracks.length} songs';
      void options() => _showPlaylistOptions(context, playlist.id);
      void open() => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => TrackListPage(
              title: playlist.name,
              tracks: playlist.tracks,
              cover: playlist.coverImage,
              playlistId: playlist.id,
              onOptions: options,
            ),
          ));

      if (usesLiquidGlass(context)) {
        rows.add(GlassSongRow(
          leading: art,
          title: playlist.name,
          subtitle: count,
          onTap: open,
          onMore: options,
        ));
        continue;
      }
      if (i > 0) rows.add(const SizedBox(height: 2));
      rows.add(
        GestureDetector(
          onSecondaryTapUp: isDesktop ? (_) => options() : null,
          onLongPress: options,
          child: M3EListRow(
            label: playlist.name,
            supportingText: 'Playlist',
            leading: art,
            trailingText: count,
            slot: i,
            count: playlists.length,
            onTap: open,
          ),
        ),
      );
    }

    return _wrapTabScrollable(
      controller,
      ListView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(_rowInset, 16, _rowInset, bottomPadding),
        children: [
          Column(children: rows),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _importFromYouTube() async {
    final library = Provider.of<LibraryProvider>(context, listen: false);
    final linkController = TextEditingController();
    final nameController = TextEditingController();
    var useYtName = true;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
          title: Text(
            'Import from YouTube',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: linkController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Playlist or album link',
                  prefixIcon: const AppIcon(Icons.link_rounded),
                  filled: true,
                  fillColor:
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(rMd),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              SettingsSwitchTile(
                icon: Icons.title,
                title: 'Use YouTube playlist name',
                value: useYtName,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => setState(() => useYtName = v),
              ),
              if (!useYtName)
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    hintText: 'Name here',
                    filled: true,
                    fillColor:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(rMd),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Import'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final id =
        Uri.tryParse(linkController.text.trim())?.queryParameters['list'];
    if (id == null || id.isEmpty) {
      appMessenger.currentState?.showSnackBar(
          const SnackBar(content: Text('That link has no playlist in it')));
      return;
    }

    appMessenger.currentState
        ?.showSnackBar(const SnackBar(content: Text('Importing...')));
    final songs = await const YtMusicService().getPlaylistSongs(id);
    if (songs.isEmpty) {
      appMessenger.currentState?.showSnackBar(
          const SnackBar(content: Text('Could not read that playlist')));
      return;
    }

    const ytm = YtMusicService();
    final name = useYtName
        ? (await ytm.getPlaylistTitle(id) ?? 'YouTube import')
        : nameController.text.trim().isEmpty
            ? 'YouTube import'
            : nameController.text.trim();
    final cover = await ytm.getPlaylistThumb(id);
    await library.importPlaylist(
        name,
        [
          for (final song in songs)
            Track(
              id: song['id'] as String? ?? '',
              title: song['title'] as String? ?? 'Unknown',
              artist: song['channel'] as String? ?? '',
              album: '',
              path: song['url'] as String? ??
                  'https://www.youtube.com/watch?v=${song['id']}',
              duration: Duration(seconds: song['duration'] as int? ?? 0),
              sourceUrl: song['url'] as String? ??
                  'https://www.youtube.com/watch?v=${song['id']}',
              artistId: song['artistId'] as String?,
            ),
        ],
        coverImage: cover);
    appMessenger.currentState?.showSnackBar(
        SnackBar(content: Text('Imported ${songs.length} songs into $name')));
  }

  void _showLibraryOptions(BuildContext context, {Rect? anchor}) {
    if (isDesktop && anchor != null) {
      showM3EMenu(
        context,
        targetRect: anchor,
        alignEnd: true,
        dense: false,
        minWidth: 280,
        maxWidth: 300,
        children: [
          for (final item in _libraryActions(context))
            M3EMenuRow(item: item, dense: false),
        ],
      );
      return;
    }
    showAppSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            sheetHandle(sheetContext),
            Padding(
              padding: usesLiquidGlass(sheetContext)
                  ? const EdgeInsets.only(bottom: 8)
                  : const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: _libraryOptionsCard(sheetContext),
            ),
          ],
        ),
      ),
    );
  }

  List<M3EMenuItem> _libraryActions(BuildContext context) {
    void close() => Navigator.of(context, rootNavigator: true).pop();
    final library = Provider.of<LibraryProvider>(context, listen: false);
    return [
      M3EMenuItem(
        label: 'YouTube History',
        icon: Icons.history_rounded,
        onTap: () {
          close();
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const YoutubeHistoryScreen()),
          );
        },
      ),
      M3EMenuItem(
        label: 'Import from YouTube',
        icon: Icons.link_rounded,
        onTap: () {
          close();
          _importFromYouTube();
        },
      ),
      M3EMenuItem(
        label: 'Import from other apps',
        icon: Icons.playlist_add_rounded,
        onTap: () {
          close();
          showAppSheet(
            context: this.context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (_) => const ImportSheet(),
          );
        },
      ),
      M3EMenuItem(
        label: 'Rescan Library',
        icon: Icons.refresh_rounded,
        onTap: () {
          close();
          library.scanLibrary(force: true);
        },
      ),
      M3EMenuItem(
        label: 'Sort Options',
        icon: Icons.sort_rounded,
        onTap: () {
          close();
          _showSortDialog(context);
        },
      ),
      M3EMenuItem(
        label: 'Reorder Tabs',
        icon: Icons.reorder_rounded,
        onTap: () {
          close();
          _showTabOrderDialog(context);
        },
      ),
    ];
  }

  Widget _libraryOptionsCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Material(
      color: usesLiquidGlass(context)
          ? Colors.transparent
          : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(rLg),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: usesLiquidGlass(context)
                ? const EdgeInsets.fromLTRB(22, 4, 22, 4)
                : const EdgeInsets.fromLTRB(24, 18, 24, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Library',
                style: usesLiquidGlass(context)
                    ? TextStyle(
                        fontSize: glassTitleSize + 4,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface)
                    : theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          for (final item in _libraryActions(context))
            SheetTile(
              leading: AppIcon(item.icon),
              title: Text(item.label),
              onTap: item.onTap,
            ),
          if (!usesLiquidGlass(context)) const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _playlistArt(Playlist playlist, ColorScheme scheme) {
    final fallback = Container(
      width: 52,
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        playlist.name.isNotEmpty ? playlist.name[0].toUpperCase() : '?',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: scheme.onSecondaryContainer,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
    final cover = playlist.coverImage;
    if (cover == null || cover.isEmpty) return fallback;
    final Widget img = cover.startsWith('http')
        ? CachedNetworkImage(
            imageUrl: cover,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => fallback,
          )
        : Image.file(
            File(cover),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallback,
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(width: 52, height: 52, child: img),
    );
  }

  void _showTabOrderDialog(BuildContext context) {
    void refresh() => setState(() {});
    showAppDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: Text(
              'Reorder Tabs',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
            ),
            content: SizedBox(
              width: 360,
              child: ReorderableListView(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                onReorderItem: (old, neu) {
                  setState(() {
                    final moved = _tabOrder.removeAt(old);
                    _tabOrder.insert(neu, moved);
                  });
                },
                children: [
                  for (var i = 0; i < _tabOrder.length; i++)
                    ListTile(
                      key: ValueKey(_tabOrder[i]),
                      leading: AppIcon(_tabIcons[_tabOrder[i]]),
                      title: Text(_tabOrder[i]),
                      trailing: ReorderableDragStartListener(
                        index: i,
                        child: AppIcon(
                          Icons.reorder_rounded,
                          size: 20,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant
                              .withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setStringList('library_tab_order', _tabOrder);
                  if (context.mounted) Navigator.pop(context);
                  refresh();
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showSortDialog(BuildContext context) {
    showAppDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Sort Songs',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
        ),
        content: RadioGroup<String>(
          groupValue: _sortMode,
          onChanged: (v) async {
            if (v == null) return;
            setState(() => _sortMode = v);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('library_sort', v);
            if (context.mounted) Navigator.pop(context);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final m in const [
                ['added', 'Date added'],
                ['title', 'Title'],
                ['artist', 'Artist'],
                ['duration', 'Duration'],
              ])
                RadioListTile<String>(
                  title: Text(m[1]),
                  value: m[0],
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRenameDialog(
      BuildContext context, String playlistId, String current) {
    final controller = TextEditingController(text: current);
    showAppDialog(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
        title: Text(
          'Rename Playlist',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(rMd),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Provider.of<LibraryProvider>(context, listen: false)
                  .renamePlaylist(playlistId, controller.text);
              Navigator.pop(context);
            },
            child: const Text('Rename'),
          ),
        ],
      ),
    );
  }

  void _showCreatePlaylistDialog(BuildContext context) {
    final controller = TextEditingController();

    showAppDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            'New Playlist',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
          ),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: 'Playlist name',
              border: OutlineInputBorder(),
            ),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                if (controller.text.isNotEmpty) {
                  Provider.of<LibraryProvider>(
                    context,
                    listen: false,
                  ).createPlaylist(controller.text);
                  Navigator.pop(context);
                }
              },
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
  }

  void _showPlaylistOptions(BuildContext context, String playlistId) {
    // desktop convention: centered dialog; mobile keeps the bottom sheet
    if (isDesktop) {
      showAppDialog(
        context: context,
        builder: (dialogContext) => Dialog(
          backgroundColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _playlistOptionsCard(dialogContext, playlistId),
          ),
        ),
      );
      return;
    }
    showAppSheet(
      context: context,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: usesLiquidGlass(sheetContext)
                    ? const EdgeInsets.only(bottom: 8)
                    : const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: _playlistOptionsCard(sheetContext, playlistId),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _playlistOptionsCard(BuildContext context, String playlistId) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: usesLiquidGlass(context)
          ? Colors.transparent
          : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(rXl),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTile(
            leading: const AppIcon(Icons.edit_rounded),
            title: const Text('Rename Playlist'),
            onTap: () {
              Navigator.pop(context);
              final current = Provider.of<LibraryProvider>(
                context,
                listen: false,
              ).playlists.firstWhere((p) => p.id == playlistId).name;
              _showRenameDialog(context, playlistId, current);
            },
          ),
          if (!usesLiquidGlass(context))
            Divider(
                height: 1,
                indent: 56,
                color: scheme.outlineVariant.withValues(alpha: 0.4)),
          SheetTile(
            leading: const AppIcon(Icons.image_outlined),
            title: const Text('Change Cover'),
            onTap: () async {
              Navigator.pop(context);
              final picked = await FilePicker.pickFiles(type: FileType.image);
              final src = picked.isEmpty ? null : picked.single.path;
              if (src == null) return;
              final dir = await getApplicationDocumentsDirectory();
              final f = File('${dir.path}/playlist_$playlistId.jpg');
              await f.writeAsBytes(await File(src).readAsBytes());
              if (context.mounted) {
                Provider.of<LibraryProvider>(context, listen: false)
                    .setPlaylistCover(playlistId, f.path);
              }
            },
          ),
          if (!usesLiquidGlass(context))
            Divider(
                height: 1,
                indent: 56,
                color: scheme.outlineVariant.withValues(alpha: 0.4)),
          SheetTile(
            leading: const AppIcon(Icons.delete),
            title: const Text('Delete Playlist'),
            onTap: () async {
              Navigator.pop(context);
              final library = Provider.of<LibraryProvider>(
                context,
                listen: false,
              );
              final name =
                  library.playlists.firstWhere((p) => p.id == playlistId).name;
              final remove = await showAppDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: Text(
                    'Delete playlist?',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                  ),
                  content: Text(name),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
              if (remove == true) {
                library.deletePlaylist(playlistId);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _ChipTabsHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;

  _ChipTabsHeaderDelegate({required this.child});

  @override
  double get minExtent => 64;

  @override
  double get maxExtent => 64;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _ChipTabsHeaderDelegate oldDelegate) =>
      oldDelegate.child != child;
}
