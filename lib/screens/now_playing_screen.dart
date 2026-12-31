import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart'
    show CupertinoActivityIndicator, CupertinoIcons;
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:material_new_shapes/material_new_shapes.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../providers/audio_provider.dart';
import '../theme/radii.dart';
import '../widgets/equalizer_widget.dart';
import 'metadata_editor_screen.dart';
import 'dart:ui';
import '../services/download_manager.dart';
import '../services/waveform.dart';
import '../services/equalizer.dart';
import '../services/lyrics_service.dart';
import '../utils/toast.dart';

import '../models/track.dart';
import '../providers/library_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/hero_transitions.dart';
import '../theme/app_theme.dart';
import '../widgets/adaptive_controls.dart';
import '../widgets/loading_indicator.dart';
import '../widgets/lyric_peek.dart';
import '../widgets/lyrics_view.dart';
import '../widgets/morph_shape.dart';
import '../widgets/pressable.dart';
import '../widgets/scrolling_text.dart';
import '../widgets/sheet_handle.dart';
import '../widgets/sleep_timer_sheet.dart';
import '../widgets/square_art.dart';
import '../widgets/stream_song_row.dart';
import '../widgets/squiggly_slider.dart';
import '../widgets/wave_seek_bar.dart';
import '../widgets/track_info_sheet.dart';
import '../widgets/glass_scrubber.dart';
import '../services/ytmusic_service.dart';
import '../utils/app_messenger.dart';
import '../utils/platform.dart';
import 'artist_screen.dart';
import '../widgets/app_sheet.dart';
import '../widgets/audio_path_sheet.dart';
import '../widgets/app_icon.dart';

class NowPlayingScreen extends StatefulWidget {
  final VoidCallback? onCollapse;
  final ValueChanged<double>? onCollapseDragUpdate;
  final ValueChanged<double>? onCollapseDragEnd;

  const NowPlayingScreen({
    super.key,
    this.onCollapse,
    this.onCollapseDragUpdate,
    this.onCollapseDragEnd,
  });

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  // feed thumbs are tiny so ask for a big one
  String? _bigThumb(Track track) {
    final u = track.thumbnailUrl;
    if (u == null || track.isServer || u.contains('ytimg.com')) return null;
    return u
        .replaceFirst(RegExp(r'=w\d+-h\d+[^/]*$'), '=w1200-h1200-l90-rj')
        .replaceFirst(RegExp(r'=s\d+[^/]*$'), '=s1200');
  }

  bool _findingArtist = false;
  final _down = <String>{};
  bool _seekBack = false;
  double? _scrub;
  double _artDx = 0;
  bool _artHeld = false;
  int _seekFlash = 1;
  bool _seekFlashOn = false;
  int _seekDown = 0;
  Timer? _seekFlashTimer;
  bool _lyricsOpen = false;
  LyricsResult? _lyrics;
  (String, int)? _lyricsFor;

  (String, int) _lyricsKey(Track t) => (t.id, t.duration.inSeconds);

  @override
  void dispose() {
    _seekFlashTimer?.cancel();
    super.dispose();
  }

  Future<void> _toggleLyrics(Track track) async {
    if (_lyricsOpen) {
      setState(() => _lyricsOpen = false);
      return;
    }
    setState(() => _lyricsOpen = true);
    if (_lyrics?.failed ?? false) _loadLyrics(track);
  }

  Future<void> _loadLyrics(Track track) async {
    final res = await LyricsService.fetch(track.title, track.artist,
        duration: track.duration);
    if (!mounted || _lyricsFor != _lyricsKey(track)) return;
    setState(() => _lyrics = res);
  }

  Widget _miniArt(Track track) {
    final scheme = Theme.of(context).colorScheme;
    final fallback =
        AppIcon(Icons.music_note, size: 16, color: scheme.onSurfaceVariant);
    if (track.albumArt != null) {
      return Image.memory(
        track.albumArt!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => fallback,
      );
    }
    if (_bigThumb(track) != null) {
      return CachedNetworkImage(
        imageUrl: _bigThumb(track)!,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => fallback,
      );
    }
    final id = _extractYouTubeId(track.sourceUrl ?? track.path);
    if (id != null) {
      return CachedNetworkImage(
        imageUrl: 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => fallback,
      );
    }
    return fallback;
  }

  Widget _buildLyricsView(
      BuildContext context, AudioProvider audio, Track track) {
    return LyricsView(
      lyrics: _lyrics,
      position: () => audio.smoothPosition,
      playing: audio.isPlaying,
      onSeek: audio.seek,
      latin: context.select<SettingsProvider, bool>((s) => s.latinLyrics),
    );
  }

  Widget _buildLyricPeek(
      BuildContext context, AudioProvider audio, Track track) {
    final lines = _lyrics?.lines ?? const [];
    final glass = usesLiquidGlass(context);
    return AnimatedSize(
      duration: EMotion.medium,
      curve: EMotion.standard,
      child: _lyricsOpen || lines.isEmpty
          ? const SizedBox(width: double.infinity)
          : LyricPeek(
              key: ObjectKey(lines),
              lines: lines,
              position: () => audio.smoothPosition,
              onTap: () => _toggleLyrics(track),
              color: glass
                  ? Colors.white.withValues(alpha: 0.85)
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
    );
  }

  Widget _buildUpNext(BuildContext context, AudioProvider audio) {
    final next = audio.upNext;
    if (next == null) return const SizedBox(height: 20);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showQueueSheet(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Text(
            'Up next · ${next.title} · ${next.artist}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Colors.white.withValues(alpha: 0.6)),
          ),
        ),
      ),
    );
  }

  Future<void> _openArtist(Track track) async {
    if (_findingArtist) return;
    // reuse the id we already have, search is only the fallback
    var browseId = track.artistId;
    if (browseId == null) {
      _findingArtist = true;
      browseId = await const YtMusicService().findArtistId(track.artist);
      _findingArtist = false;
    }
    if (!mounted) return;
    final id = browseId;
    if (id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Artist not found on YouTube Music')),
      );
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ArtistScreen(browseId: id, name: track.artist),
    ));
  }

  void _toggleDislike(Track track) {
    final library = context.read<LibraryProvider>();
    if (library.isDisliked(track)) {
      library.toggleDislike(track);
      return;
    }
    final audio = context.read<AudioProvider>();
    final liked = library.isTrackFavorite(track.id);
    final queue = List.of(audio.queue);
    final index = audio.currentIndex;
    final at = audio.position;
    library.toggleDislike(track);
    showToast('Less like this', onUndo: () {
      if (library.isDisliked(track)) library.toggleDislike(track);
      if (liked) library.toggleFavorite(track);
      audio.restoreQueue(queue, index, at);
    });
    audio.skipNext();
  }

  Future<void> _downloadTrack(BuildContext context, Track track) async {
    final isOnlineTrack = track.isOnline;

    if (!isOnlineTrack) {
      showToast('Only online tracks can be downloaded');
      return;
    }

    final started = DownloadManager.instance.enqueue(
      track,
      thumbUrl: _bigThumb(track) ?? _buildYoutubeThumbnailUrl(track),
    );
    showToast(
        started ? 'Download started, see Downloads' : 'Already downloading');
  }

  @override
  Widget build(BuildContext context) {
    final screen = Material(
      color: Colors.transparent,
      child: Consumer2<AudioProvider, LibraryProvider>(
        builder: (context, audio, library, child) {
          final track = audio.currentTrack;

          if (track == null) {
            return const Center(child: Text('No track playing'));
          }

          if (_lyricsFor != _lyricsKey(track)) {
            _lyricsFor = _lyricsKey(track);
            _scrub = null;
            _lyrics = null;
            _loadLyrics(track);
          }

          final mediaQuery = MediaQuery.of(context);
          final size = mediaQuery.size;
          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;
          // wide desktop windows and landscape phones get a side-by-side player
          final wideLayout = size.width > size.height && size.width >= 640 ||
              (isDesktop && size.width >= 920);

          return Container(
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                // Ambient background covering entire screen
                Positioned.fill(
                    child: RepaintBoundary(
                        child: usesLiquidGlass(context)
                            ? _buildGlassBackdrop(track)
                            : _buildAmbientBackground(context, track))),

                // Content overlay
                Column(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: widget.onCollapseDragUpdate == null
                          ? null
                          : (details) => widget
                              .onCollapseDragUpdate!(details.primaryDelta ?? 0),
                      onVerticalDragEnd: widget.onCollapseDragEnd == null
                          ? null
                          : (details) => widget
                              .onCollapseDragEnd!(details.primaryVelocity ?? 0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!isDesktop)
                            Padding(
                              padding: EdgeInsets.only(
                                // ios inset has dead space under the clock
                                top: math.max(
                                      MediaQuery.paddingOf(context).top,
                                      MediaQuery.viewPaddingOf(context).top,
                                    ) -
                                    (Platform.isIOS ? 14 : 0),
                              ),
                              child: Center(
                                child: Container(
                                  margin:
                                      const EdgeInsets.only(top: 8, bottom: 4),
                                  width: 40,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.4),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            )
                          else
                            const SizedBox(height: 12),
                          if (usesLiquidGlass(context))
                            const SizedBox(height: 14)
                          else
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                              child: _buildTopBar(context, track),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SafeArea(
                        top: false,
                        bottom: false,
                        child: Column(
                          children: [
                            Expanded(
                              child: wideLayout
                                  ? _buildWideLayout(
                                      context, audio, library, track, size)
                                  : AnimatedSwitcher(
                                      duration: EMotion.medium,
                                      switchInCurve: Curves.easeOutCubic,
                                      switchOutCurve: Curves.easeInCubic,
                                      transitionBuilder: (child, anim) =>
                                          FadeTransition(
                                        opacity: anim,
                                        child: ScaleTransition(
                                          scale:
                                              Tween<double>(begin: 0.9, end: 1)
                                                  .animate(anim),
                                          child: child,
                                        ),
                                      ),
                                      layoutBuilder: (current, previous) =>
                                          Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          ...previous,
                                          if (current != null) current,
                                        ],
                                      ),
                                      child: _lyricsOpen
                                          ? KeyedSubtree(
                                              key: const ValueKey('lyrics'),
                                              child: _buildLyricsView(
                                                  context, audio, track),
                                            )
                                          : usesLiquidGlass(context)
                                              ? _buildBleedStage(
                                                  context, audio, track, size)
                                              : KeyedSubtree(
                                                  key: const ValueKey('art'),
                                                  child: LayoutBuilder(
                                                    builder:
                                                        (context, constraints) {
                                                      final maxW =
                                                          (size.width - 40) *
                                                              0.92;
                                                      final availableH =
                                                          constraints.maxHeight;
                                                      final dimension = isDesktop
                                                          ? math.min(
                                                              maxW, 460.0)
                                                          : (availableH > 0
                                                              ? math.min(maxW,
                                                                  availableH)
                                                              : maxW);
                                                      return GestureDetector(
                                                        behavior:
                                                            HitTestBehavior
                                                                .translucent,
                                                        // onDoubleTap has no position
                                                        onDoubleTapDown: (d) =>
                                                            _seekBack = d
                                                                    .localPosition
                                                                    .dx <
                                                                constraints
                                                                        .maxWidth /
                                                                    2,
                                                        onDoubleTap:
                                                            _doubleTapSeek,
                                                        onVerticalDragUpdate: widget
                                                                    .onCollapseDragUpdate ==
                                                                null
                                                            ? null
                                                            : (details) => widget
                                                                    .onCollapseDragUpdate!(
                                                                details.primaryDelta ??
                                                                    0),
                                                        onVerticalDragEnd: widget
                                                                    .onCollapseDragEnd ==
                                                                null
                                                            ? null
                                                            : (details) => widget
                                                                    .onCollapseDragEnd!(
                                                                details.primaryVelocity ??
                                                                    0),
                                                        child: Center(
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                                    horizontal:
                                                                        20),
                                                            child:
                                                                RepaintBoundary(
                                                              child:
                                                                  _buildArtworkCard(
                                                                context,
                                                                track,
                                                                size,
                                                                artSize:
                                                                    dimension,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                ),
                                    ),
                            ),
                            if (!wideLayout)
                              SafeArea(
                                top: false,
                                minimum: const EdgeInsets.only(bottom: 12),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(24, 4, 24, 8),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (usesLiquidGlass(context)) ...[
                                        AnimatedSize(
                                          duration: EMotion.medium,
                                          curve: Curves.easeInOutCubic,
                                          alignment: Alignment.topCenter,
                                          child: _lyricsOpen
                                              ? const SizedBox.shrink()
                                              : Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 12, bottom: 30),
                                                  child: Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        _buildLyricPeek(context,
                                                            audio, track),
                                                        _buildImmersiveMeta(
                                                            context,
                                                            track,
                                                            library)
                                                      ]),
                                                ),
                                        ),
                                        RepaintBoundary(
                                            child: _buildProgressStrip(
                                                context, audio,
                                                onArt: true)),
                                        const SizedBox(height: 30),
                                        _buildImmersiveControls(context, audio),
                                        const SizedBox(height: 26),
                                        _buildVolumeRow(context, audio),
                                        _buildUpNext(context, audio),
                                        _buildImmersiveBottomRow(
                                            context, audio, library),
                                      ] else ...[
                                        AnimatedSize(
                                          duration: EMotion.medium,
                                          curve: Curves.easeInOutCubic,
                                          alignment: Alignment.topCenter,
                                          child: _lyricsOpen
                                              ? const SizedBox.shrink()
                                              : Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    const SizedBox(height: 14),
                                                    _buildLyricPeek(
                                                        context, audio, track),
                                                    GestureDetector(
                                                      onTap: () =>
                                                          _toggleLyrics(track),
                                                      child: _buildTrackMeta(
                                                          context,
                                                          track,
                                                          library),
                                                    ),
                                                    const SizedBox(height: 16),
                                                  ],
                                                ),
                                        ),
                                        RepaintBoundary(
                                            child: _buildProgressStrip(
                                                context, audio)),
                                        const SizedBox(height: 18),
                                        _buildPrimaryControls(context, audio),
                                        const SizedBox(height: 24),
                                        _buildSecondaryControlRow(
                                            context, audio),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
    final player = usesLiquidGlass(context) ? GlassPage(child: screen) : screen;
    if (!isDesktop) return player;
    // desktop: keyboard transport controls for the player window
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          final audio = context.read<AudioProvider>();
          if (audio.currentTrack != null && !audio.isLoadingTrack) {
            audio.togglePlayPause();
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _seekBy(context, -5),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _seekBy(context, 5),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
            () => context.read<AudioProvider>().skipPrevious(),
        const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
            () => context.read<AudioProvider>().skipNext(),
      },
      child: Focus(autofocus: true, child: player),
    );
  }

  void _seekBy(BuildContext context, int seconds) {
    final audio = context.read<AudioProvider>();
    if (audio.currentTrack == null || audio.isLoadingTrack) return;
    var target = audio.position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > audio.duration) target = audio.duration;
    audio.seek(target);
  }

  Widget _buildBleedStage(
      BuildContext context, AudioProvider audio, Track track, Size size) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          // onDoubleTap has no position
          onDoubleTapDown: (d) =>
              _seekBack = d.localPosition.dx < constraints.maxWidth / 2,
          onDoubleTap: _doubleTapSeek,
          onHorizontalDragStart: (_) => setState(() => _artHeld = true),
          onHorizontalDragUpdate: (d) => setState(() => _artDx += d.delta.dx),
          onHorizontalDragEnd: (details) {
            final v = details.primaryVelocity ?? 0;
            if (_artDx.abs() > size.width * 0.3 || v.abs() > 800) {
              (v.abs() > 800 ? v < 0 : _artDx < 0)
                  ? audio.skipNext()
                  : audio.skipPrevious();
            }
            setState(() {
              _artHeld = false;
              _artDx = 0;
            });
          },
          onVerticalDragUpdate: widget.onCollapseDragUpdate == null
              ? null
              : (details) =>
                  widget.onCollapseDragUpdate!(details.primaryDelta ?? 0),
          onVerticalDragEnd: widget.onCollapseDragEnd == null
              ? null
              : (details) =>
                  widget.onCollapseDragEnd!(details.primaryVelocity ?? 0),
          child: Stack(children: [
            if (usesLiquidGlass(context))
              Positioned.fill(child: _buildGlassArt(audio, track, constraints)),
            _buildSeekFlash(context),
          ]),
        );
      },
    );
  }

  // side-by-side player for wide desktop windows and landscape phones: art
  // (or lyrics) on the left, metadata and transport controls on the right
  Widget _buildWideLayout(BuildContext context, AudioProvider audio,
      LibraryProvider library, Track track, Size size) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scheme = Theme.of(context).colorScheme;
        // landscape phones are short, so the art yields height to the controls
        final isShort = constraints.maxHeight < 480;
        final artSize = math.min(
          math.min(
            constraints.maxWidth * (isShort ? 0.34 : 0.44),
            constraints.maxHeight * (isShort ? 0.9 : 0.85),
          ),
          520.0,
        );
        final thumb = math.min(constraints.maxHeight - 470, 220.0);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                isShort ? 20 : 36,
                4,
                isShort ? 20 : 36,
                isShort ? 8 : 24,
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: isShort ? 4 : 5,
                    child: AnimatedSwitcher(
                      duration: EMotion.medium,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale:
                              Tween<double>(begin: 0.9, end: 1).animate(anim),
                          child: child,
                        ),
                      ),
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.center,
                        children: [
                          ...previous,
                          if (current != null) current,
                        ],
                      ),
                      child: _lyricsOpen
                          ? KeyedSubtree(
                              key: const ValueKey('lyrics'),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHigh
                                      .withValues(alpha: 0.4),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: scheme.outlineVariant
                                        .withValues(alpha: 0.3),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: _buildLyricsView(context, audio, track),
                              ),
                            )
                          : KeyedSubtree(
                              key: const ValueKey('art'),
                              child: Center(
                                child: RepaintBoundary(
                                  child: _buildArtworkCard(context, track, size,
                                      artSize: artSize),
                                ),
                              ),
                            ),
                    ),
                  ),
                  SizedBox(width: isShort ? 16 : 40),
                  Expanded(
                    flex: isShort ? 6 : 5,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedSize(
                                duration: EMotion.medium,
                                curve: EMotion.standard,
                                child: AnimatedSwitcher(
                                  duration: EMotion.medium,
                                  child: _lyricsOpen && thumb >= 72
                                      ? Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 28),
                                          child: SizedBox.square(
                                            dimension: thumb,
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(rLg),
                                              child: _artImage(context, track),
                                            ),
                                          ),
                                        )
                                      : const SizedBox(width: double.infinity),
                                ),
                              ),
                              if (usesLiquidGlass(context)) ...[
                                _buildLyricPeek(context, audio, track),
                                _buildImmersiveMeta(context, track, library),
                                const SizedBox(height: 22),
                                RepaintBoundary(
                                    child: _buildProgressStrip(context, audio,
                                        onArt: true)),
                                const SizedBox(height: 22),
                                _buildImmersiveControls(context, audio),
                                const SizedBox(height: 22),
                                _buildVolumeRow(context, audio),
                                _buildUpNext(context, audio),
                                _buildImmersiveBottomRow(
                                    context, audio, library),
                              ] else ...[
                                _buildLyricPeek(context, audio, track),
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () => _toggleLyrics(track),
                                    child: _buildTrackMeta(
                                        context, track, library),
                                  ),
                                ),
                                const SizedBox(height: 24),
                                RepaintBoundary(
                                    child: _buildProgressStrip(context, audio)),
                                const SizedBox(height: 24),
                                _buildPrimaryControls(context, audio),
                                const SizedBox(height: 24),
                                _buildSecondaryControlRow(context, audio),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar(BuildContext context, Track track) {
    final theme = Theme.of(context);

    return Row(
      children: [
        _buildBarIcon(
          context,
          icon: Icons.keyboard_arrow_down_rounded,
          tooltip: 'Collapse player',
          first: true,
          onTap: () => widget.onCollapse != null
              ? widget.onCollapse!()
              : Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: 4),
        ListenableBuilder(
          listenable: Equalizer.instance,
          builder: (context, _) => _buildBarIcon(
            context,
            icon: Icons.equalizer,
            active: Equalizer.instance.on,
            tooltip: 'Equalizer',
            first: false,
            onTap: () => _showEqualizerSheet(context),
          ),
        ),
        Expanded(
          child: GestureDetector(
            onTap: () => _toggleLyrics(track),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRect(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: _lyricsOpen ? 1 : 0),
                    duration: EMotion.medium,
                    curve: Curves.easeInOutCubic,
                    builder: (context, v, child) => Opacity(
                      opacity: v,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: v,
                        child: child,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                              width: 28, height: 28, child: _miniArt(track)),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ),
                ),
                Text(
                  '',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        _buildBarIcon(
          context,
          icon: Icons.share,
          tooltip: 'Share',
          first: true,
          onTap: () => _shareTrack(context, track),
        ),
        const SizedBox(width: 4),
        _buildBarIcon(
          context,
          icon: Icons.more_vert,
          tooltip: 'More options',
          first: false,
          onTap: () => _showMoreOptions(context),
        ),
      ],
    );
  }

  Widget _buildBarIcon(BuildContext context,
      {required IconData icon,
      required String tooltip,
      required bool first,
      required VoidCallback onTap,
      bool active = false}) {
    final scheme = Theme.of(context).colorScheme;
    final inner = Radius.circular(_down.contains(tooltip) ? 19 : 8);
    const outer = Radius.circular(19);
    final radius = BorderRadius.horizontal(
      left: first ? outer : inner,
      right: first ? inner : outer,
    );
    return PressableScale(
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            onHighlightChanged: (down) => setState(
                () => down ? _down.add(tooltip) : _down.remove(tooltip)),
            child: AnimatedContainer(
              duration: EMotion.medium,
              curve: EMotion.emphasized,
              width: 44,
              height: 38,
              decoration: BoxDecoration(
                color: active
                    ? scheme.secondaryContainer
                    : scheme.surfaceContainerHigh,
                borderRadius: radius,
              ),
              child: AppIcon(
                icon,
                size: 20,
                color: active
                    ? scheme.onSecondaryContainer
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _artImage(BuildContext context, Track track) {
    final colorScheme = Theme.of(context).colorScheme;
    Widget buildFallback() {
      return Container(
        color: colorScheme.surfaceContainerHigh,
        alignment: Alignment.center,
        child: AppIcon(
          Icons.music_note_rounded,
          size: 96,
          color: colorScheme.onSurfaceVariant,
        ),
      );
    }

    final String? videoId = _extractYouTubeId(track.sourceUrl ?? track.path);

    final online = videoId != null;

    Widget lowArt() {
      if (online) {
        // mqdefault has no bars
        return CachedNetworkImage(
          imageUrl: 'https://i.ytimg.com/vi/$videoId/mqdefault.jpg',
          fit: BoxFit.cover,
          placeholder: (_, __) => buildFallback(),
          errorWidget: (_, __, ___) => buildFallback(),
        );
      }
      if (track.albumArt != null) {
        return Image.memory(
          track.albumArt!,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          cacheWidth: 1200,
          filterQuality: FilterQuality.medium,
        );
      }
      return buildFallback();
    }

    if (_bigThumb(track) != null) {
      return CachedNetworkImage(
        imageUrl: _bigThumb(track)!,
        fit: BoxFit.cover,
        placeholder: (_, __) => buildFallback(),
        errorWidget: (_, __, ___) => lowArt(),
      );
    }

    if (online) {
      return CachedNetworkImage(
        imageUrl: 'https://i.ytimg.com/vi/$videoId/maxresdefault.jpg',
        fit: BoxFit.cover,
        placeholder: (_, __) => lowArt(),
        errorWidget: (_, __, ___) => lowArt(),
      );
    }
    return lowArt();
  }

  Widget _buildArtworkCard(BuildContext context, Track track, Size size,
      {double? artSize}) {
    final dimension = artSize ?? (size.width - 40) * 0.92;

    final image = _artImage(context, track);

    final card = GestureDetector(
      onDoubleTapDown: (d) => _seekBack = d.localPosition.dx < dimension / 2,
      onDoubleTap: _doubleTapSeek,
      // right-click mirrors the more-vert menu on desktop
      onSecondaryTap: isDesktop ? () => _showMoreOptions(context) : null,
      onHorizontalDragStart: (_) => setState(() => _artHeld = true),
      onHorizontalDragUpdate: (d) => setState(() => _artDx += d.delta.dx),
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (_artDx.abs() > dimension * 0.3 || v.abs() > 800) {
          final audio = context.read<AudioProvider>();
          (v.abs() > 800 ? v < 0 : _artDx < 0)
              ? audio.skipNext()
              : audio.skipPrevious();
        }
        setState(() {
          _artHeld = false;
          _artDx = 0;
        });
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedScale(
            scale: context.watch<AudioProvider>().isPlaying ? 1 : 0.9,
            duration: EMotion.medium,
            curve: EMotion.emphasized,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: _artDx),
              duration: _artHeld ? Duration.zero : EMotion.medium,
              curve: Curves.easeOutBack,
              builder: (context, dx, child) {
                final k = (dx / dimension).clamp(-1.0, 1.0);
                return Transform.translate(
                  offset: Offset(dx, 0),
                  child: Transform.rotate(
                    angle: k * 0.12,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                          (usesLiquidGlass(context) ? 12 : rXl + 8) +
                              k.abs() * 90),
                      child: child,
                    ),
                  ),
                );
              },
              child: Hero(
                tag: 'album_art_${track.id}',
                createRectTween: albumArtRectTween,
                flightShuttleBuilder: albumArtFlightShuttleBuilder,
                child:
                    SizedBox(width: dimension, height: dimension, child: image),
              ),
            ),
          ),
          _buildSeekFlash(context),
        ],
      ),
    );
    if (!isDesktop) return card;
    return MouseRegion(cursor: SystemMouseCursors.click, child: card);
  }

  void _triggerSeekFlash(bool left) {
    _seekFlashTimer?.cancel();
    setState(() {
      _seekFlash = left ? 1 : 2;
      _seekFlashOn = true;
    });
    _seekFlashTimer = Timer(const Duration(milliseconds: 550), () {
      if (mounted) setState(() => _seekFlashOn = false);
    });
  }

  Widget _buildSeekFlash(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: _seekFlashOn ? 1 : 0,
          child: Align(
            alignment:
                _seekFlash == 1 ? Alignment.centerLeft : Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(rXl),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIcon(
                      _seekFlash == 1
                          ? Icons.fast_rewind_rounded
                          : Icons.fast_forward_rounded,
                      size: 30,
                      color: scheme.onSurface,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _seekFlash == 1 ? '-5s' : '+5s',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _doubleTapSeek() {
    _triggerSeekFlash(_seekBack);
    _seekBy(context, _seekBack ? -5 : 5);
  }

  Widget _ambientArt(Track track, String? youtubeThumbnailUrl,
      {required int? cacheWidth, required BoxFit fit}) {
    final colorScheme = Theme.of(context).colorScheme;
    final fallbackGradient = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colorScheme.primaryContainer.withValues(alpha: 0.3),
            colorScheme.surface,
            colorScheme.tertiaryContainer.withValues(alpha: 0.2),
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
      ),
    );

    if (track.albumArt != null) {
      return Image.memory(
        track.albumArt!,
        fit: fit,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => fallbackGradient,
      );
    } else if (_bigThumb(track) != null) {
      return Image.network(
        _bigThumb(track)!,
        fit: fit,
        cacheWidth: cacheWidth,
        frameBuilder: (context, child, frame, wasSync) =>
            frame != null || wasSync ? child : fallbackGradient,
        errorBuilder: (_, __, ___) => fallbackGradient,
      );
    } else if (youtubeThumbnailUrl != null) {
      return Image.network(
        youtubeThumbnailUrl,
        fit: fit,
        frameBuilder: (context, child, frame, wasSync) =>
            frame != null || wasSync ? child : fallbackGradient,
        errorBuilder: (_, __, ___) => fallbackGradient,
      );
    }
    return fallbackGradient;
  }

  Widget _buildGlassBackdrop(Track track) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Transform.scale(
          scale: 1.6,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(
                sigmaX: 70, sigmaY: 70, tileMode: TileMode.mirror),
            child: _ambientArt(track, _buildYoutubeThumbnailUrl(track),
                cacheWidth: 200, fit: BoxFit.cover),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x40000000), Color(0x66000000), Color(0x99000000)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGlassArt(
      AudioProvider audio, Track track, BoxConstraints constraints) {
    final side =
        math.min(constraints.maxWidth - 48, constraints.maxHeight - 24);
    return Center(
      child: AnimatedScale(
        scale: audio.isPlaying || audio.isLoadingTrack ? 1 : 0.9,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutBack,
        child: Transform.translate(
          offset: Offset(_artDx, 0),
          child: Container(
            width: side,
            height: side,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black
                      .withValues(alpha: audio.isPlaying ? 0.45 : 0.25),
                  blurRadius: audio.isPlaying ? 40 : 18,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Hero(
                tag: 'album_art_${track.id}',
                child: _artImage(context, track),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAmbientBackground(BuildContext context, Track track) {
    final colorScheme = Theme.of(context).colorScheme;
    final String? youtubeThumbnailUrl = _buildYoutubeThumbnailUrl(track);

    Widget fallbackGradient = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colorScheme.primaryContainer.withValues(alpha: 0.3),
            colorScheme.surface,
            colorScheme.tertiaryContainer.withValues(alpha: 0.2),
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
      ),
    );

    final scrim = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colorScheme.surface.withValues(alpha: 0.45),
            colorScheme.surface.withValues(alpha: 0.7),
            colorScheme.surface,
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
    );

    Widget? art;
    if (track.albumArt != null) {
      art = Image.memory(
        track.albumArt!,
        fit: BoxFit.cover,
        cacheWidth: 160,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => fallbackGradient,
      );
    } else if (youtubeThumbnailUrl != null) {
      art = Image.network(
        youtubeThumbnailUrl,
        fit: BoxFit.cover,
        cacheWidth: 160,
        frameBuilder: (context, child, frame, wasSync) =>
            frame != null || wasSync ? child : fallbackGradient,
        errorBuilder: (_, __, ___) => fallbackGradient,
      );
    }
    if (art == null) return fallbackGradient;
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(
              sigmaX: 48, sigmaY: 48, tileMode: TileMode.decal),
          child: art,
        ),
        scrim,
      ],
    );
  }

  Widget _buildTrackMeta(
      BuildContext context, Track track, LibraryProvider library) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final liked = library.isTrackFavorite(track.id);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ScrollingText(
                text: track.title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  fontSize: 28,
                  height: 1.2,
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _openArtist(track),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        _buildThumb(context,
            up: true, on: liked, onTap: () => library.toggleFavorite(track)),
        const SizedBox(width: 3),
        _buildThumb(context,
            up: false,
            on: library.isDisliked(track),
            onTap: () => _toggleDislike(track)),
      ],
    );
  }

  Widget _buildThumb(BuildContext context,
      {required bool up, required bool on, required VoidCallback onTap}) {
    final scheme = Theme.of(context).colorScheme;
    const outer = Radius.circular(24);
    final inner = Radius.circular(on ? 24 : 8);
    final radius = BorderRadius.horizontal(
      left: up ? outer : inner,
      right: up ? inner : outer,
    );
    return Tooltip(
      message: up
          ? (on ? 'Remove from likes' : 'Add to likes')
          : (on ? 'Suggest again' : 'Suggest less'),
      child: AnimatedContainer(
        duration: EMotion.medium,
        curve: EMotion.spring,
        width: on ? 64 : 50,
        height: 48,
        decoration: BoxDecoration(
          color: on ? scheme.primary : scheme.secondaryContainer,
          borderRadius: radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: AppIcon(
              up
                  ? (on ? Icons.thumb_up_rounded : Icons.thumb_up_outlined)
                  : (on ? Icons.thumb_down_rounded : Icons.thumb_down_outlined),
              size: 22,
              color: on ? scheme.onPrimary : scheme.onSecondaryContainer,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImmersiveMeta(
      BuildContext context, Track track, LibraryProvider library) {
    final isFavorite = library.isTrackFavorite(track.id);
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => _toggleLyrics(track),
            behavior: HitTestBehavior.opaque,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ScrollingText(
                  text: track.title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 21,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                ),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () => _openArtist(track),
                  child: Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        _buildOverlayCircleButton(
          context,
          icon: isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
          tooltip: isFavorite ? 'Remove from likes' : 'Add to likes',
          onTap: () => library.toggleFavorite(track),
        ),
        const SizedBox(width: 8),
        _buildOverlayCircleButton(
          context,
          icon: Icons.more_horiz_rounded,
          tooltip: 'More options',
          onTap: () => _showMoreOptions(context),
        ),
      ],
    );
  }

  Widget _buildOverlayCircleButton(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Widget? child,
  }) {
    return PressableScale(
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.18),
              ),
              child: child ??
                  AppIcon(icon,
                      size: 20, color: Colors.white.withValues(alpha: 0.9)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImmersiveControls(BuildContext context, AudioProvider audio) {
    final isLoading = audio.isLoadingTrack;
    final isPlaying = audio.isPlaying;
    Widget transport(VoidCallback onTap, IconData icon,
        {String tooltip = '', double size = 30}) {
      return PressableScale(
        child: Tooltip(
          message: tooltip,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 56,
                height: 56,
                child: AppIcon(icon, size: size, color: Colors.white),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 18),
          child: transport(
            audio.skipPrevious,
            CupertinoIcons.backward_fill,
            tooltip: 'Previous',
          ),
        ),
        Expanded(
          child: PressableScale(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: isLoading ? null : audio.togglePlayPause,
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: isLoading
                      ? (usesLiquidGlass(context)
                          ? const CupertinoActivityIndicator(
                              radius: 14, color: Colors.white)
                          : const KashouLoader(size: 28, color: Colors.white))
                      : AppIcon(
                          isPlaying
                              ? CupertinoIcons.pause_fill
                              : CupertinoIcons.play_fill,
                          size: 52,
                          color: Colors.white,
                        ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 18),
          child: transport(audio.skipNext, CupertinoIcons.forward_fill,
              tooltip: 'Next'),
        ),
      ],
    );
  }

  Widget _buildVolumeRow(BuildContext context, AudioProvider audio) {
    return Row(
      children: [
        const SizedBox(width: 8),
        AppIcon(Icons.volume_down_rounded,
            size: 22, color: Colors.white.withValues(alpha: 0.75)),
        if (usesLiquidGlass(context))
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: GlassScrubber(
                value: audio.masterVolume,
                max: 1,
                onSeek: audio.setMasterVolume,
              ),
            ),
          )
        else
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.5,
                thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6, elevation: 0),
                overlayShape: SliderComponentShape.noOverlay,
                trackShape: const RoundedRectSliderTrackShape(),
              ),
              child: Slider(
                value: audio.masterVolume,
                activeColor: Colors.white,
                inactiveColor: Colors.white.withValues(alpha: 0.32),
                onChanged: (value) => audio.setMasterVolume(value),
              ),
            ),
          ),
        AppIcon(Icons.volume_up_rounded,
            size: 22, color: Colors.white.withValues(alpha: 0.75)),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildImmersiveBottomRow(
      BuildContext context, AudioProvider audio, LibraryProvider library) {
    final isShuffle = audio.shuffleMode != ShuffleMode.off;
    final isRepeatActive = audio.repeatMode != RepeatMode.off;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _buildPlainIconButton(
          context,
          icon: _getShuffleIcon(audio.shuffleMode),
          tooltip: 'Shuffle',
          active: isShuffle,
          onTap: () => audio.setShuffleMode(
            isShuffle ? ShuffleMode.off : ShuffleMode.songs,
          ),
        ),
        _buildPlainIconButton(
          context,
          icon: _lyricsOpen ? Icons.lyrics_rounded : Icons.lyrics_outlined,
          tooltip: _lyricsOpen ? 'Hide lyrics' : 'Lyrics',
          active: _lyricsOpen,
          onTap: () => _toggleLyrics(audio.currentTrack!),
        ),
        _buildPlainIconButton(
          context,
          icon: _getRepeatIcon(audio.repeatMode),
          tooltip: _repeatLabel(audio.repeatMode),
          active: isRepeatActive,
          onTap: () {
            final modes = RepeatMode.values;
            final next = (modes.indexOf(audio.repeatMode) + 1) % modes.length;
            audio.setRepeatMode(modes[next]);
          },
        ),
        _buildPlainIconButton(
          context,
          icon: Icons.queue_music_rounded,
          tooltip: 'View queue',
          onTap: () => _showQueueSheet(context),
        ),
      ],
    );
  }

  Widget _buildPlainIconButton(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return PressableScale(
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: isDesktop ? 38 : 46,
              height: isDesktop ? 38 : 46,
              child: AppIcon(
                icon,
                size: isDesktop ? 20 : 24,
                color: Colors.white.withValues(alpha: active ? 1 : 0.85),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _endScrub(AudioProvider audio, double v) async {
    await audio.seek(Duration(milliseconds: v.toInt()));
    if (mounted) setState(() => _scrub = null);
  }

  Widget _buildProgressStrip(BuildContext context, AudioProvider audio,
          {bool onArt = false}) =>
      ValueListenableBuilder(
        valueListenable: audio.positionTick,
        builder: (context, _, __) =>
            _progressStrip(context, audio, onArt: onArt),
      );

  Widget _progressStrip(BuildContext context, AudioProvider audio,
      {bool onArt = false}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isLoading = audio.isLoadingTrack;
    final trackDur = audio.currentTrack?.duration ?? Duration.zero;
    final liveDur = audio.duration > Duration.zero ? audio.duration : trackDur;
    final position = isLoading ? 0.0 : audio.position.inMilliseconds.toDouble();
    final duration = isLoading
        ? 1.0
        : liveDur.inMilliseconds.toDouble().clamp(1.0, double.infinity);
    final displayPos = isLoading
        ? Duration.zero
        : (liveDur > Duration.zero && audio.position > liveDur
            ? liveDur
            : audio.position);
    final active = onArt ? Colors.white : colorScheme.primary;
    final inactive = onArt
        ? Colors.white.withValues(alpha: 0.32)
        : colorScheme.surfaceContainerHighest;
    final timeColor = onArt
        ? Colors.white.withValues(alpha: 0.72)
        : colorScheme.onSurfaceVariant;
    final remainingMs =
        ((liveDur - (isLoading ? Duration.zero : audio.position))
                .inMilliseconds)
            .clamp(0, liveDur.inMilliseconds > 0 ? liveDur.inMilliseconds : 0);
    final remaining = Duration(milliseconds: remainingMs);

    final songFile = Waveform.supported &&
            context.select<SettingsProvider, bool>((s) => s.waveSeekBar)
        ? audio.songFile
        : null;
    final bar = onArt && usesLiquidGlass(context)
        ? GlassScrubber(
            value: position.clamp(0, duration),
            max: duration,
            onSeek: isLoading
                ? null
                : (value) => audio.seek(Duration(milliseconds: value.toInt())),
          )
        : onArt
            ? SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2.5,
                  thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5, elevation: 0),
                  overlayShape: SliderComponentShape.noOverlay,
                  trackShape: const RoundedRectSliderTrackShape(),
                ),
                child: Slider(
                  value: (_scrub ?? position).clamp(0, duration),
                  max: duration,
                  activeColor: active,
                  inactiveColor: inactive,
                  onChanged:
                      isLoading ? null : (v) => setState(() => _scrub = v),
                  onChangeEnd: (v) => _endScrub(audio, v),
                ),
              )
            : usesLiquidGlass(context)
                ? AppSlider(
                    value: (_scrub ?? position).clamp(0, duration),
                    max: duration,
                    activeColor: active,
                    inactiveColor: inactive,
                    onChanged:
                        isLoading ? null : (v) => setState(() => _scrub = v),
                    onChangeEnd: (v) => _endScrub(audio, v),
                  )
                : SquigglySlider(
                    value: position.clamp(0, duration),
                    max: duration,
                    animate: audio.isPlaying && !isLoading,
                    onChanged: isLoading
                        ? null
                        : (value) =>
                            audio.seek(Duration(milliseconds: value.toInt())),
                  );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (songFile != null)
          WaveSeekBar(
            path: songFile,
            value: position.clamp(0, duration),
            max: duration,
            active: active,
            inactive: onArt
                ? inactive
                : colorScheme.onSurfaceVariant.withValues(alpha: 0.28),
            onSeek: isLoading
                ? null
                : (value) => audio.seek(Duration(milliseconds: value.toInt())),
            fallback: bar,
          )
        else
          bar,
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Text(
              _formatDuration(displayPos),
              style: theme.textTheme.labelSmall?.copyWith(
                color: timeColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _showAudioPath(context),
                child: Center(
                  child: Container(
                    padding: usesLiquidGlass(context)
                        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
                        : EdgeInsets.zero,
                    decoration: BoxDecoration(
                      color: usesLiquidGlass(context)
                          ? Colors.white.withValues(alpha: 0.14)
                          : null,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _trackSourceLabel(audio.currentTrack),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: timeColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Text(
              '-${_formatDuration(remaining)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: timeColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPrimaryControls(BuildContext context, AudioProvider audio) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        PressableScale(
          child: _buildSeekButton(
            context,
            icon: Icons.skip_previous_rounded,
            prev: true,
            tooltip: 'Previous',
            onTap: audio.skipPrevious,
          ),
        ),
        const SizedBox(width: 8),
        PressableScale(child: _buildPlayButton(context, audio)),
        const SizedBox(width: 8),
        PressableScale(
          child: _buildSeekButton(
            context,
            icon: Icons.skip_next_rounded,
            prev: false,
            tooltip: 'Next',
            onTap: audio.skipNext,
          ),
        ),
      ],
    );
  }

  Widget _buildSeekButton(BuildContext context,
      {required IconData icon,
      required bool prev,
      required String tooltip,
      required VoidCallback onTap}) {
    final colorScheme = Theme.of(context).colorScheme;
    if (usesLiquidGlass(context)) {
      final button = GlassButton(
        icon: AppIcon(
          prev ? CupertinoIcons.backward_fill : CupertinoIcons.forward_fill,
        ),
        label: tooltip,
        width: 72,
        height: 64,
        iconSize: 30,
        shape: const LiquidRoundedSuperellipse(borderRadius: 24),
        onTap: onTap,
      );
      if (!isDesktop) return button;
      return Tooltip(message: tooltip, child: button);
    }
    const outer = Radius.circular(32);
    final inner = Radius.circular(_seekDown == (prev ? -1 : 1) ? 32 : 12);
    final radius = BorderRadius.horizontal(
      left: prev ? outer : inner,
      right: prev ? inner : outer,
    );

    final base = isDesktop ? 56.0 : 72.0;
    final button = AnimatedContainer(
      duration: EMotion.medium,
      curve: EMotion.spring,
      width: _seekDown == 0
          ? base
          : _seekDown == (prev ? -1 : 1)
              ? base + 14
              : base - 14,
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer,
        borderRadius: radius,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onHighlightChanged: (v) =>
              setState(() => _seekDown = v ? (prev ? -1 : 1) : 0),
          onTap: onTap,
          child: SizedBox(
            height: isDesktop ? 48 : 64,
            child: AppIcon(icon,
                size: isDesktop ? 24 : 30,
                color: colorScheme.onSecondaryContainer),
          ),
        ),
      ),
    );
    if (!isDesktop) return button;
    return Tooltip(message: tooltip, child: button);
  }

  Widget _buildPlayButton(BuildContext context, AudioProvider audio) {
    final colorScheme = Theme.of(context).colorScheme;
    final isLoading = audio.isLoadingTrack;
    final isPlaying = audio.isPlaying;

    if (usesLiquidGlass(context)) {
      final button = GlassButton.custom(
        label: isPlaying ? 'Pause' : 'Play',
        width: 96,
        height: 96,
        enabled: !isLoading,
        style: GlassButtonStyle.prominent,
        settings: LiquidGlassSettings(
          blur: 18,
          thickness: 38,
          glassColor: colorScheme.primary.withValues(alpha: 0.56),
        ),
        onTap: audio.togglePlayPause,
        child: isLoading
            ? KashouLoader(size: 26, color: colorScheme.onPrimary)
            : AppIcon(
                isPlaying
                    ? CupertinoIcons.pause_fill
                    : CupertinoIcons.play_fill,
                size: 44,
                color: colorScheme.onPrimary,
              ),
      );
      if (!isDesktop) return button;
      return Tooltip(
        message: isPlaying ? 'Pause' : 'Play',
        child: button,
      );
    }

    final button = Stack(
      alignment: Alignment.center,
      children: [
        MorphShape(
          from: MaterialShapes.square,
          to: MaterialShapes.cookie9Sided,
          morphed: isPlaying,
          spin: isPlaying,
          size: isDesktop ? 72 : 96,
          color: colorScheme.primary,
          onTap: isLoading ? null : audio.togglePlayPause,
          child: AnimatedSwitcher(
            duration: EMotion.medium,
            switchInCurve: EMotion.standard,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: ScaleTransition(
                scale: Tween(begin: 0.7, end: 1.0).animate(anim),
                child: child,
              ),
            ),
            child: isLoading
                ? KashouLoader(
                    key: const ValueKey('pl_load'),
                    size: 26,
                    color: colorScheme.onPrimary)
                : AppIcon(
                    isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    key: ValueKey(isPlaying),
                    size: isDesktop ? 34 : 44,
                    color: colorScheme.onPrimary,
                  ),
          ),
        ),
      ],
    );
    if (!isDesktop) return button;
    return Tooltip(
      message: isPlaying ? 'Pause' : 'Play',
      child: button,
    );
  }

  Widget _buildSecondaryControlRow(BuildContext context, AudioProvider audio) {
    final isShuffle = audio.shuffleMode != ShuffleMode.off;
    final isRepeatActive = audio.repeatMode != RepeatMode.off;

    final colorScheme = Theme.of(context).colorScheme;
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSecondaryIconButton(
          context,
          icon: _getShuffleIcon(audio.shuffleMode),
          tooltip: 'Shuffle',
          active: isShuffle,
          tileShape: const BorderRadius.horizontal(
            left: Radius.circular(30),
            right: Radius.circular(16),
          ),
          onTap: () {
            final newMode = audio.shuffleMode == ShuffleMode.off
                ? ShuffleMode.songs
                : ShuffleMode.off;
            audio.setShuffleMode(newMode);
          },
        ),
        _buildSecondaryIconButton(
          context,
          icon: _getRepeatIcon(audio.repeatMode),
          tooltip: _repeatLabel(audio.repeatMode),
          active: isRepeatActive,
          onTap: () {
            final modes = RepeatMode.values;
            final currentIndex = modes.indexOf(audio.repeatMode);
            final nextIndex = (currentIndex + 1) % modes.length;
            audio.setRepeatMode(modes[nextIndex]);
          },
        ),
        _buildSecondaryIconButton(
          context,
          icon: _lyricsOpen ? Icons.lyrics_rounded : Icons.lyrics_outlined,
          tooltip: _lyricsOpen ? 'Hide lyrics' : 'Lyrics',
          active: _lyricsOpen,
          tileShape: const BorderRadius.horizontal(
            left: Radius.circular(16),
            right: Radius.circular(30),
          ),
          onTap: () {
            final track = audio.currentTrack;
            if (track != null) _toggleLyrics(track);
          },
        ),
      ],
    );
    final next = audio.upNext;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(rXl),
          ),
          child: controls,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Tooltip(
            message: 'View queue',
            child: Material(
              color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(rXl),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _showQueueSheet(context),
                child: Container(
                  height: 60,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Row(
                    children: [
                      AppIcon(Icons.queue_music_rounded,
                          size: 22, color: colorScheme.onSurfaceVariant),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              next == null ? 'Queue' : 'Up next',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                      color: colorScheme.onSurfaceVariant),
                            ),
                            if (next != null)
                              Text(
                                next.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelLarge,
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
        ),
      ],
    );
  }

  Widget _buildSecondaryIconButton(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
    BorderRadius? tileShape,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final shape = active || _down.contains(tooltip)
        ? BorderRadius.circular(rFull)
        : tileShape ?? BorderRadius.circular(16);
    return PressableScale(
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: shape,
            onTap: onTap,
            onHighlightChanged: (down) => setState(
                () => down ? _down.add(tooltip) : _down.remove(tooltip)),
            child: AnimatedContainer(
              duration: EMotion.medium,
              curve: EMotion.emphasized,
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              padding: isDesktop
                  ? EdgeInsets.symmetric(
                      horizontal: active ? 13 : 8, vertical: 8)
                  : EdgeInsets.symmetric(
                      horizontal: active ? 17 : 11, vertical: 11),
              decoration: BoxDecoration(
                color: active
                    ? colorScheme.primaryContainer
                    : colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.5),
                borderRadius: shape,
              ),
              child: AppIcon(
                icon,
                size: 22,
                color: active
                    ? colorScheme.onPrimaryContainer
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _trackSourceLabel(Track? track) {
    if (track == null) return '';
    if (track.isOnline && !track.isServer) return 'YouTube';
    if (track.quality case final quality?) return quality;
    if (track.isServer) return track.source;
    final saved =
        DownloadManager.instance.jobs.any((j) => j.track.path == track.path);
    return saved ? 'Downloaded' : 'Local';
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '$hours:${twoDigits(minutes)}:${twoDigits(seconds)}';
    }
    return '$minutes:${twoDigits(seconds)}';
  }

  String _repeatLabel(RepeatMode mode) {
    switch (mode) {
      case RepeatMode.off:
        return 'Repeat off';
      case RepeatMode.all:
        return 'Repeat all';
      case RepeatMode.one:
        return 'Repeat one';
    }
  }

  IconData _getShuffleIcon(ShuffleMode mode) {
    switch (mode) {
      case ShuffleMode.off:
        return Icons.shuffle;
      case ShuffleMode.songs:
        return Icons.shuffle_on_outlined;
      case ShuffleMode.categories:
        return Icons.shuffle_on;
    }
  }

  IconData _getRepeatIcon(RepeatMode mode) {
    switch (mode) {
      case RepeatMode.off:
        return Icons.repeat;
      case RepeatMode.all:
        return Icons.repeat;
      case RepeatMode.one:
        return Icons.repeat_one;
    }
  }

  // desktop presents what mobile shows as bottom sheets in a dialog instead
  Future<T?> _showAdaptiveDialog<T>(BuildContext context, WidgetBuilder builder,
      {double maxWidth = 480}) {
    return showAppDialog<T>(
      context: context,
      builder: (dialogContext) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxWidth,
            maxHeight: MediaQuery.of(dialogContext).size.height * 0.85,
          ),
          child: Builder(builder: builder),
        ),
      ),
    );
  }

  void _showAudioPath(BuildContext context) =>
      showAudioPath(context, onEqualizer: () => _showEqualizerSheet(context));

  void _showEqualizerSheet(BuildContext context) {
    if (isDesktop) {
      _showAdaptiveDialog(
        context,
        (dialogContext) => SizedBox(
          width: double.infinity,
          height: MediaQuery.of(dialogContext).size.height * 0.8,
          child: const EqualizerWidget(),
        ),
        maxWidth: 560,
      );
      return;
    }
    showAppSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.9,
          minChildSize: 0.5,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, scrollController) {
            return EqualizerWidget(controller: scrollController);
          },
        );
      },
    );
  }

  void _showQueueSheet(BuildContext context) {
    if (isDesktop) {
      _showAdaptiveDialog(
        context,
        (dialogContext) => SizedBox(
          width: double.infinity,
          height: MediaQuery.of(dialogContext).size.height * 0.75,
          child: _buildQueueBody(dialogContext),
        ),
        maxWidth: 520,
      );
      return;
    }
    showAppSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          minChildSize: 0.5,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, scrollController) {
            return _buildQueueBody(context, scrollController: scrollController);
          },
        );
      },
    );
  }

  Widget _buildQueueBody(BuildContext context,
      {ScrollController? scrollController}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Consumer<AudioProvider>(
      builder: (context, audio, child) {
        final count = audio.queue.length;
        return Column(
          children: [
            if (!isDesktop) sheetHandle(context),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Queue',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$count track${count == 1 ? '' : 's'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const AppIcon(Icons.bedtime_outlined),
                    isSelected: audio.sleepAt != null || audio.sleepAfterTrack,
                    tooltip: 'Sleep timer',
                    onPressed: () => showSleepTimerSheet(context),
                  ),
                  if (count > 1)
                    IconButton(
                      icon: const AppIcon(Icons.clear_all_rounded),
                      tooltip: 'Clear queue',
                      onPressed: () async {
                        final ok = await showAppDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: const Text('Clear queue?'),
                            content: const Text(
                                'Everything except the current song goes.'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: const Text('Clear'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) audio.clearQueueAfterCurrent();
                      },
                    ),
                  if (isDesktop)
                    IconButton(
                      icon: const AppIcon(Icons.close_rounded),
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                    ),
                ],
              ),
            ),
            if (isDesktop)
              const Divider(height: 1, thickness: 0.5)
            else
              const SizedBox(height: 6),
            Expanded(
              child: count == 0
                  ? Center(
                      child: Text(
                        'Queue is empty',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      scrollController: scrollController,
                      padding:
                          EdgeInsets.symmetric(vertical: isDesktop ? 6 : 8),
                      itemCount: count,
                      onReorderItem: audio.moveQueueItem,
                      proxyDecorator: (child, _, lift) => ScaleTransition(
                        scale: Tween(begin: 1.0, end: 1.03).animate(lift),
                        child: Material(
                            type: MaterialType.transparency, child: child),
                      ),
                      itemBuilder: (context, index) {
                        final track = audio.queue[index];
                        final isCurrent = index == audio.currentIndex;
                        final glass = usesLiquidGlass(context);
                        final radius = isDesktop || glass
                            ? BorderRadius.circular(isDesktop ? rSm : rMd)
                            : groupedRadius(index, count, lifted: isCurrent);
                        final artSize = isDesktop ? 44.0 : 48.0;

                        return Dismissible(
                          key: ValueKey(track.id),
                          direction: isCurrent
                              ? DismissDirection.none
                              : DismissDirection.endToStart,
                          onDismissed: (_) => audio.removeQueueItem(index),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: isDesktop ? 12 : 16,
                                vertical: isDesktop || glass ? 2 : 1),
                            child: Material(
                              color: glass
                                  ? Colors.transparent
                                  : isCurrent
                                      ? scheme.primaryContainer
                                      : isDesktop
                                          ? Colors.transparent
                                          : scheme.surfaceContainerHighest,
                              borderRadius: radius,
                              child: InkWell(
                                onTap: isCurrent
                                    ? null
                                    : () => audio.playAt(index),
                                borderRadius: radius,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: isDesktop ? 8 : 10,
                                      vertical: isDesktop ? 6 : 8),
                                  child: Row(
                                    children: [
                                      MorphArt(
                                        art: SquareArt(
                                          bytes: track.albumArt,
                                          url: track.isServer
                                              ? track.thumbnailUrl
                                              : _buildYoutubeThumbnailUrl(
                                                  track),
                                          size: artSize,
                                          radius: 0,
                                        ),
                                        current: isCurrent,
                                        playing: isCurrent && audio.isPlaying,
                                        size: artSize,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              track.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                color: isCurrent
                                                    ? (glass
                                                        ? scheme.primary
                                                        : scheme
                                                            .onPrimaryContainer)
                                                    : scheme.onSurface,
                                                fontWeight: isCurrent
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              track.views != null &&
                                                      track.views!.isNotEmpty
                                                  ? '${track.artist} · ${track.views}'
                                                  : track.artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                color: isCurrent
                                                    ? (glass
                                                            ? scheme.primary
                                                            : scheme
                                                                .onPrimaryContainer)
                                                        .withValues(alpha: 0.8)
                                                    : scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      ReorderableDragStartListener(
                                        index: index,
                                        child: Padding(
                                          padding: EdgeInsets.symmetric(
                                              horizontal: isDesktop ? 8 : 12,
                                              vertical: isDesktop ? 8 : 12),
                                          child: AppIcon(
                                            Icons.reorder_rounded,
                                            size: 20,
                                            color: scheme.onSurfaceVariant
                                                .withValues(alpha: 0.7),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<String?> _promptPlaylistName(BuildContext context) {
    final controller = TextEditingController();
    return showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'New playlist',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Playlist name'),
          onSubmitted: (v) => Navigator.pop(dialogContext, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showAddToPlaylist(BuildContext context, Track track) {
    if (isDesktop) {
      _showAdaptiveDialog(
        context,
        (dialogContext) => _buildAddToPlaylistBody(dialogContext, track),
      );
      return;
    }
    showAppSheet(
      context: context,
      builder: (sheetContext) => _buildAddToPlaylistBody(sheetContext, track),
    );
  }

  Widget _buildAddToPlaylistBody(BuildContext sheetContext, Track track) {
    return SafeArea(
      child: Consumer<LibraryProvider>(
        builder: (context, library, _) {
          Future<void> add(String playlistId, String name) async {
            final playlist =
                library.playlists.firstWhere((p) => p.id == playlistId);
            if (playlist.tracks.any((t) => t.id == track.id)) {
              appMessenger.currentState
                  ?.showSnackBar(SnackBar(content: Text('Already in $name')));
            } else {
              await library.addToPlaylist(playlistId, track);
              appMessenger.currentState
                  ?.showSnackBar(SnackBar(content: Text('Added to $name')));
            }
            if (sheetContext.mounted) Navigator.pop(sheetContext);
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isDesktop)
                sheetHandle(sheetContext)
              else
                const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Add to playlist',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              SheetTile(
                leading: const AppIcon(Icons.add_rounded),
                title: const Text('New playlist'),
                onTap: () async {
                  final name = await _promptPlaylistName(sheetContext);
                  if (name == null || name.trim().isEmpty) return;
                  await library.createPlaylist(name.trim());
                  await add(library.playlists.last.id, name.trim());
                },
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final p in library.playlists)
                      SheetTile(
                        leading: const AppIcon(Icons.queue_music_rounded),
                        title: Text(p.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${p.trackCount} songs'),
                        onTap: () => add(p.id, p.name),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          );
        },
      ),
    );
  }

  void _showMoreOptions(BuildContext context) {
    final rootContext = context;

    if (isDesktop) {
      _showAdaptiveDialog(
        context,
        (dialogContext) => _buildMoreOptionsBody(dialogContext, rootContext),
      );
      return;
    }
    showAppSheet(
      context: context,
      builder: (sheetContext) =>
          _buildMoreOptionsBody(sheetContext, rootContext),
    );
  }

  Widget _buildMoreOptionsBody(
      BuildContext sheetContext, BuildContext rootContext) {
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isDesktop)
              sheetHandle(sheetContext)
            else
              const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Consumer<AudioProvider>(
                builder: (context, audio, _) {
                  final current = audio.currentTrack;
                  if (current == null) return const SizedBox.shrink();
                  final isOnline = current.isOnline;
                  final disliked =
                      context.read<LibraryProvider>().isDisliked(current);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _sheetNowPlayingCard(context, current),
                      const SizedBox(height: 12),
                      _sheetCard(context, [
                        if (!isOnline)
                          SheetTile(
                            leading: const AppIcon(Icons.edit_rounded),
                            title: const Text('Edit Metadata'),
                            onTap: () {
                              Navigator.pop(sheetContext);
                              Navigator.push(
                                rootContext,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      MetadataEditorScreen(track: current),
                                ),
                              );
                            },
                          ),
                        if (usesLiquidGlass(rootContext))
                          SheetTile(
                            leading: const AppIcon(Icons.equalizer_rounded),
                            title: const Text('Equalizer'),
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _showEqualizerSheet(rootContext);
                            },
                          ),
                        if (usesLiquidGlass(rootContext))
                          SheetTile(
                            leading: AppIcon(disliked
                                ? Icons.thumb_down_rounded
                                : Icons.thumb_down_outlined),
                            title: Text(
                                disliked ? 'Suggest again' : 'Suggest less'),
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _toggleDislike(current);
                            },
                          ),
                        SheetTile(
                          leading: const AppIcon(Icons.playlist_add_rounded),
                          title: const Text('Add to Playlist'),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            _showAddToPlaylist(rootContext, current);
                          },
                        ),
                        if (isOnline && !current.isServer)
                          SheetTile(
                            leading: const AppIcon(Icons.download_rounded),
                            title: const Text('Download'),
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _downloadTrack(rootContext, current);
                            },
                          ),
                        SheetTile(
                          leading: const AppIcon(Icons.share_rounded),
                          title: const Text('Share'),
                          onTap: () async {
                            Navigator.pop(sheetContext);
                            await _shareTrack(rootContext, current);
                          },
                        ),
                        SheetTile(
                          leading: const AppIcon(Icons.person_rounded),
                          title: const Text('View artist'),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            _openArtist(current);
                          },
                        ),
                        SheetTile(
                          leading: const AppIcon(Icons.route_rounded),
                          title: const Text('Audio path'),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            _showAudioPath(rootContext);
                          },
                        ),
                        SheetTile(
                          leading: const AppIcon(Icons.info_outline),
                          title: const Text('Track Info'),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            showTrackInfoModal(rootContext, current);
                          },
                        ),
                      ]),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetNowPlayingCard(BuildContext context, Track track) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(rXl),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 48,
              height: 48,
              child: track.albumArt != null
                  ? Image.memory(
                      track.albumArt!,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    )
                  : Container(
                      color: scheme.surfaceContainerHighest,
                      child: AppIcon(Icons.music_note,
                          color: scheme.onSurfaceVariant),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Now Playing',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                Text(
                  track.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sheetCard(BuildContext context, List<Widget> children) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(rXl),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  Future<void> _shareTrack(BuildContext context, Track? track) async {
    if (track == null) return;

    final url = _buildYoutubeMusicUrl(track);

    if (isDesktop) {
      if (url != null) {
        await Clipboard.setData(ClipboardData(text: url));
        showToast('Link copied to clipboard');
        return;
      }
      final file = File(track.path);
      if (!file.existsSync()) {
        showToast('File not found');
        return;
      }
      final dir = file.parent.path;
      if (Platform.isLinux) {
        await Process.run('xdg-open', [dir]);
      } else if (Platform.isWindows) {
        await Process.run('explorer.exe', [dir]);
      } else if (Platform.isMacOS) {
        await Process.run('open', ['-R', file.path]);
      }
      showToast('Opened in file manager');
      return;
    }

    try {
      if (url != null) {
        final by = track.artist.isNotEmpty ? ' by ${track.artist}' : '';
        const repo = 'https://github.com/libreAMP/kashou';
        await SharePlus.instance.share(
          ShareParams(
            text: 'Listen to ${track.title}$by on Kashou:\n$url\n$repo',
            subject: 'Share ${track.title}',
          ),
        );
      } else {
        final file = File(track.path);
        if (file.existsSync()) {
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(track.path)],
              subject: 'Share ${track.title}',
            ),
          );
        } else {
          showToast('File not found');
        }
      }
    } catch (_) {
      showToast('Unable to share track');
    }
  }

  String? _buildYoutubeMusicUrl(Track track) {
    final sourceUrl =
        (track.sourceUrl?.isNotEmpty ?? false) ? track.sourceUrl : null;
    final urlToUse = sourceUrl ?? track.path;
    final videoId = _extractYouTubeId(urlToUse);
    if (videoId == null) return null;

    final uri = Uri.tryParse(urlToUse);
    final playlistId = uri?.queryParameters['list'];

    if (playlistId != null && playlistId.isNotEmpty) {
      return 'https://music.youtube.com/watch?v=$videoId&list=$playlistId';
    }
    return 'https://music.youtube.com/watch?v=$videoId';
  }

  String? _buildYoutubeThumbnailUrl(Track track) {
    if (track.isServer) return null;
    final sourceUrl = track.sourceUrl ?? track.path;
    final videoId = _extractYouTubeId(sourceUrl);
    if (videoId == null) return null;
    return 'https://i.ytimg.com/vi/$videoId/mqdefault.jpg';
  }

  String? _extractYouTubeId(String? url) {
    if (url == null || url.isEmpty) {
      return null;
    }

    final uri = Uri.tryParse(url);
    if (uri == null) {
      return null;
    }

    final host = uri.host.toLowerCase();

    if (host.contains('youtu.be')) {
      return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
    }

    final idFromQuery = uri.queryParameters['v'];
    if (idFromQuery != null && idFromQuery.isNotEmpty) {
      return idFromQuery;
    }

    if (uri.pathSegments.isNotEmpty) {
      if (uri.pathSegments.first == 'embed' && uri.pathSegments.length >= 2) {
        return uri.pathSegments[1];
      }
      if (uri.pathSegments.first == 'shorts' && uri.pathSegments.length >= 2) {
        return uri.pathSegments[1];
      }
    }

    return null;
  }
}
