import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import '../models/track.dart';
import '../providers/audio_provider.dart';
import '../providers/library_provider.dart';
import 'audio_service.dart';
import 'download_store.dart';
import 'ytmusic_service.dart';

String _norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class MediaLibrary {
  static final MediaLibrary instance = MediaLibrary();

  final _attached = Completer<void>();
  late final AudioProvider _audio;
  late final LibraryProvider _library;
  List<Track> _found = const [];
  List<String> _queued = const [];

  void attach(AudioProvider audio, LibraryProvider library) {
    _audio = audio;
    _library = library;
    if (Platform.isAndroid) audio.addListener(_pushQueue);
    _attached.complete();
  }

  Future<void> get _ready => _attached.future.then((_) => _library.loaded);

  void _pushQueue() {
    final handler = AudioPlayerService.audioHandler;
    if (handler is! AudioPlayerHandler) return;
    final next = _audio.queue.skip(_audio.currentIndex).take(100).toList();
    final ids = [for (final t in next) t.id];
    if (listEquals(ids, _queued)) return;
    _queued = ids;
    handler.queue.add([for (final t in next) _item('queue', t)]);
  }

  Future<void> skipTo(int index) => _audio.playAt(_audio.currentIndex + index);

  Future<List<MediaItem>> children(String id) async {
    await _ready;
    switch (id) {
      case AudioService.browsableRootId:
        return [
          _folder('recents', 'Recent'),
          _folder('liked', 'Liked songs'),
          _folder('playlists', 'Playlists'),
          _folder('library', 'Library'),
        ];
      case AudioService.recentRootId:
        await _audio.restoreSession(_library.allTracks);
        final track = _audio.currentTrack;
        return [if (track != null) _item('recents', track)];
      case 'library':
        return [
          _folder('songs', 'Songs'),
          _folder('albums', 'Albums'),
          _folder('artists', 'Artists'),
          _folder('downloads', 'Downloads'),
        ];
      case 'playlists':
        return [
          for (final p in _library.playlists)
            _folder('playlist:${p.id}', p.name)
        ];
      case 'albums':
        return [
          for (final a in _library.albums)
            _folder('album:${a.id}', a.name, a.artist)
        ];
      case 'artists':
        return [
          for (final a in _library.artists) _folder('artist:${a.id}', a.name)
        ];
    }
    return [for (final t in (await _tracks(id)).take(500)) _item(id, t)];
  }

  Future<List<Track>> _tracks(String folder) async {
    final id = folder.substring(folder.indexOf(':') + 1);
    return switch (folder.split(':').first) {
      'recents' => [for (final e in _audio.streamHistoryEntries) e.track],
      'liked' => _library.favoriteTracks,
      'songs' => _library.allTracks,
      'downloads' => await DownloadStore.tracks(),
      'found' => _found,
      'playlist' => [
          for (final p in _library.playlists)
            if (p.id == id) ...p.tracks
        ],
      'album' => [
          for (final a in _library.albums)
            if (a.id == id) ...a.tracks
        ],
      'artist' => [
          for (final a in _library.artists)
            if (a.id == id) ...a.tracks
        ],
      _ => const [],
    };
  }

  MediaItem _folder(String id, String title, [String? artist]) =>
      MediaItem(id: id, title: title, artist: artist, playable: false);

  MediaItem _item(String folder, Track t) {
    final thumb = (t.isServer ? null : t.thumbnailUrl) ??
        (t.videoId == null
            ? null
            : 'https://i.ytimg.com/vi/${t.videoId}/mqdefault.jpg');
    return MediaItem(
      id: '$folder\n${t.id}',
      title: t.title,
      artist: t.artist,
      album: t.album,
      duration: t.duration > Duration.zero ? t.duration : null,
      artUri: thumb == null
          ? null
          : Uri(
              scheme: 'content',
              host: 'com.libreamp.kashou.art',
              path: '/art',
              queryParameters: {'u': thumb}),
    );
  }

  Future<bool> playId(String mediaId) async {
    await _ready;
    final cut = mediaId.indexOf('\n');
    if (cut == -1) return false;
    final folder = mediaId.substring(0, cut);
    final id = mediaId.substring(cut + 1);
    final tracks = await _tracks(folder);
    final track = tracks.where((t) => t.id == id).firstOrNull;
    if (track == null) return false;
    return _audio.playTrack(track, playlist: folder == 'found' ? null : tracks);
  }

  Future<List<MediaItem>> search(String query) async {
    await _ready;
    _found = [
      ..._containing(query).take(10),
      ...await _online(query),
    ];
    return [for (final t in _found) _item('found', t)];
  }

  Future<bool> playSearch(String query) async {
    await _ready;
    if (_norm(query).isEmpty) return _resume();
    final hit = match(query, _library);
    final track = hit.firstOrNull ??
        (await _online(query)).firstOrNull ??
        _containing(query).firstOrNull;
    if (track == null) return false;
    await _audio.playTrack(track, playlist: hit.length > 1 ? hit : null);
    return true;
  }

  Future<void> press(String button) async {
    await _ready;
    if (button == 'toggle' && !_audio.isPlaying) {
      await _resume();
      return;
    }
    await _audio.restoreSession(_library.allTracks);
    await switch (button) {
      'toggle' => _audio.togglePlayPause(),
      'next' => _audio.skipNext(),
      _ => _audio.skipPrevious(),
    };
  }

  Future<bool> _resume() async {
    await _audio.restoreSession(_library.allTracks);
    if (_audio.currentTrack != null) {
      if (!_audio.isPlaying) await _audio.togglePlayPause();
      return true;
    }
    for (final folder in ['recents', 'liked', 'songs']) {
      final tracks = await _tracks(folder);
      if (tracks.isNotEmpty) {
        return _audio.playTrack(tracks.first, playlist: tracks);
      }
    }
    return false;
  }

  Iterable<Track> _containing(String query) {
    final q = _norm(query);
    return _library.allTracks
        .where((t) => _norm('${t.title} ${t.artist}').contains(q));
  }

  Future<List<Track>> _online(String query) async => [
        for (final v in await const YtMusicService().searchSongs(query))
          Track.fromVideo(v)
      ];

  @visibleForTesting
  static List<Track> match(String query, LibraryProvider library) {
    final q = _norm(query).replaceFirst(RegExp(r' (on|in) kashou$'), '');
    if (RegExp(r'^(my )?(liked|likes|favou?rites?)( songs| music)?$')
        .hasMatch(q)) {
      return library.favoriteTracks;
    }
    final name = q
        .replaceFirst(RegExp(r'^(the |my )?(playlist|album|artist) '), '')
        .replaceFirst(RegExp(r' (playlist|album)$'), '');
    for (final p in library.playlists) {
      if (_norm(p.name) == name && p.tracks.isNotEmpty) return p.tracks;
    }
    for (final a in library.artists) {
      if (_norm(a.name) == name) return a.tracks;
    }
    for (final a in library.albums) {
      if (_norm(a.name) == name) return a.tracks;
    }
    for (final t in library.allTracks) {
      final title = _norm(t.title);
      final artist = _norm(t.artist);
      if ([title, '$title $artist', '$title by $artist'].contains(q)) {
        return [t];
      }
    }
    return const [];
  }
}
