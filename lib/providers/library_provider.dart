import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import '../models/album.dart';
import '../models/artist.dart';
import '../models/playlist.dart';
import '../services/music_scanner_service.dart';

List<Track> decodeTracks(String raw) {
  final covers = <String, Uint8List>{};
  return [
    for (final item in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
      Track.fromMap({
        ...item,
        if (item['albumArt'] case final String art)
          'albumArt': covers.putIfAbsent(art, () => base64Decode(art)),
      }),
  ];
}

String _encodeTracks(List<Track> tracks) =>
    jsonEncode([for (final t in tracks) t.toMap()]);

Future<File> _libraryFile() async =>
    File('${(await getApplicationSupportDirectory()).path}/library_cache.json');

class LibraryProvider extends ChangeNotifier {
  List<Track> _allTracks = [];
  List<Album> _albums = [];
  List<Artist> _artists = [];
  List<Playlist> _playlists = [];

  List<Track> _favoriteTracks = [];

  bool _isScanning = false;
  double _scanProgress = 0.0;

  static const _libraryCacheKey = 'library_cache_v1';
  static const _favoriteTracksKey = 'favorite_tracks_v2';
  static const _playlistsKey = 'playlists_v1';

  // Getters
  List<Track> get allTracks => _allTracks;
  List<Album> get albums => _albums;
  List<Artist> get artists => _artists;
  List<Playlist> get playlists => _playlists;
  bool get isScanning => _isScanning;
  double get scanProgress => _scanProgress;
  Set<String> _favoriteIds = {};
  Set<String> get favoriteTrackIds => _favoriteIds;
  List<Track> get favoriteTracks => _favoriteTracks;
  static const _dislikesKey = 'disliked_songs';
  Map<String, String> _dislikes = {};
  Map<String, String> get dislikes => _dislikes;

  late final Future<void> loaded;

  LibraryProvider() {
    loaded = Future.wait(
        [_loadLibrary(), _loadFavorites(), _loadDislikes(), _loadPlaylists()]);
  }

  Future<void> reload() async {
    _favoriteTracks = [];
    _favoriteIds = {};
    _dislikes = {};
    _playlists = [];
    await Future.wait([_loadFavorites(), _loadDislikes(), _loadPlaylists()]);
    notifyListeners();
  }

  Future<void> _loadPlaylists() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_playlistsKey);
      if (stored == null) return;
      final data = jsonDecode(stored) as List<dynamic>;
      _playlists = [
        for (final p in data) Playlist.fromMap(Map<String, dynamic>.from(p)),
      ];
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading playlists: $e');
    }
  }

  Future<void> _savePlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _playlistsKey, jsonEncode([for (final p in _playlists) p.toMap()]));
  }

  Future<void> _loadLibrary() async {
    try {
      final file = await _libraryFile();
      final prefs = await SharedPreferences.getInstance();
      final cached = await file.exists()
          ? await file.readAsString()
          : prefs.getString(_libraryCacheKey);
      if (cached != null && cached.isNotEmpty) {
        _allTracks = await compute(decodeTracks, cached);
        _rebuildCollections();
        _scanProgress = 1.0;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error loading cached library: $e');
    }
  }

  void _linkFavorites() {
    final byId = {for (final t in _allTracks) t.id: t};
    _favoriteTracks = [for (final t in _favoriteTracks) byId[t.id] ?? t];
  }

  void _rebuildCollections() {
    _linkFavorites();
    final Map<String, List<Track>> albumMap = {};
    final Map<String, List<Track>> artistMap = {};

    for (final track in _allTracks) {
      final albumKey = '${track.album}_${track.artist}';
      albumMap.putIfAbsent(albumKey, () => <Track>[]).add(track);
      artistMap.putIfAbsent(track.artist, () => <Track>[]).add(track);
    }

    _albums = albumMap.entries.map((entry) {
      final tracks = entry.value;
      return Album(
        id: entry.key,
        name: tracks.first.album,
        artist: tracks.first.artist,
        tracks: tracks,
        albumArt: tracks.first.albumArt,
        year: tracks.first.year,
      );
    }).toList();

    _artists = artistMap.entries.map((entry) {
      final tracks = entry.value;
      final byAlbum = <String, List<Track>>{};
      for (final track in tracks) {
        byAlbum.putIfAbsent(track.album, () => []).add(track);
      }
      return Artist(
        id: entry.key,
        name: entry.key,
        albums: [
          for (final MapEntry(key: name, value: songs) in byAlbum.entries)
            Album(
              id: name,
              name: name,
              artist: entry.key,
              tracks: songs,
              albumArt: songs.first.albumArt,
              year: songs.first.year,
            ),
        ],
        tracks: tracks,
      );
    }).toList();
  }

  Future<void> _saveLibraryCache() async {
    try {
      final payload = await compute(_encodeTracks, _allTracks);
      final file = await _libraryFile();
      final tmp = await File('${file.path}.tmp').writeAsString(payload);
      await tmp.rename(file.path);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_libraryCacheKey);
    } catch (e) {
      debugPrint('Error saving library cache: $e');
    }
  }

  Future<void> _loadFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_favoriteTracksKey);
      if (cached != null && cached.isNotEmpty) {
        final List<dynamic> data = jsonDecode(cached) as List<dynamic>;
        _favoriteTracks = data
            .map(
                (item) => Track.fromMap(Map<String, dynamic>.from(item as Map)))
            .toList();
        _favoriteIds = {for (final t in _favoriteTracks) t.id};
        _linkFavorites();
        debugPrint('Loaded ${_favoriteTracks.length} favorite tracks');
        notifyListeners();
      } else {
        debugPrint('No cached favorites found');
      }
    } catch (e) {
      debugPrint('Error loading favorite tracks: $e');
    }
  }

  bool isTrackFavorite(String trackId) => _favoriteIds.contains(trackId);

  static String _songKey(Track track) => track.videoId ?? track.id;

  bool isDisliked(Track track) => _dislikes.containsKey(_songKey(track));

  Future<void> toggleDislike(Track track) async {
    if (_dislikes.remove(_songKey(track)) == null) {
      _dislikes[_songKey(track)] = track.artist;
      if (isTrackFavorite(track.id)) await toggleFavorite(track);
    }
    notifyListeners();
    await _saveDislikes();
  }

  Future<void> _saveDislikes() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dislikesKey, jsonEncode(_dislikes));
  }

  Future<void> _loadDislikes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_dislikesKey);
      if (saved == null) return;
      _dislikes = Map<String, String>.from(jsonDecode(saved) as Map);
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading dislikes: $e');
    }
  }

  Future<void> toggleFavorite(Track track) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final index = _favoriteTracks.indexWhere((t) => t.id == track.id);

      if (index != -1) {
        _favoriteTracks.removeAt(index);
        _favoriteIds.remove(track.id);
        debugPrint('Removed from favorites: ${track.title}');
      } else {
        _favoriteTracks.add(track);
        _favoriteIds.add(track.id);
        if (_dislikes.remove(_songKey(track)) != null) await _saveDislikes();
        debugPrint('Added to favorites: ${track.title}');
      }

      notifyListeners();
      // Save to storage
      final known = {for (final t in _allTracks) t.id};
      final payload = jsonEncode([
        for (final t in _favoriteTracks)
          t.toMap(art: !t.isOnline && !known.contains(t.id)),
      ]);
      await prefs.setString(_favoriteTracksKey, payload);
      debugPrint('Saved ${_favoriteTracks.length} favorites to storage');
    } catch (e) {
      debugPrint('Error toggling favorite: $e');
    }
  }

  Future<void> scanLibrary({bool force = false, bool quick = false}) async {
    if (_isScanning) return;
    if (!force && _allTracks.isNotEmpty && _scanProgress == 1.0) {
      return;
    }
    _isScanning = true;
    _scanProgress = 0.0;
    notifyListeners();

    try {
      if (quick) await loaded;
      final scanner = MusicScannerService();

      final saved = await _libraryFile();
      final known = quick && await saved.exists() ? _allTracks : <Track>[];
      await for (final progress in scanner.scanMusic(
          known: known,
          since: known.isEmpty ? null : await saved.lastModified())) {
        _scanProgress = progress.progress;
        notifyListeners();
      }

      if (scanner.failed) throw Exception('scan failed');
      if (scanner.changed) {
        _allTracks = scanner.tracks;
        _rebuildCollections();
        await _saveLibraryCache();
      }
      _scanProgress = 1.0;
      _isScanning = false;
      notifyListeners();
    } catch (e) {
      debugPrint('Error scanning library: $e');
      _isScanning = false;
      notifyListeners();
    }
  }

  Future<void> createPlaylist(String name) async {
    final playlist = Playlist(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
      tracks: [],
      createdAt: DateTime.now(),
    );

    _playlists.add(playlist);
    notifyListeners();
    await _savePlaylists();
  }

  Future<void> importPlaylist(String name, List<Track> tracks,
      {String? coverImage}) async {
    _playlists.add(Playlist(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
      tracks: List<Track>.from(tracks),
      createdAt: DateTime.now(),
      coverImage: coverImage,
    ));
    notifyListeners();
    await _savePlaylists();
  }

  Future<void> setPlaylistCover(String playlistId, String? cover) async {
    final i = _playlists.indexWhere((p) => p.id == playlistId);
    if (i == -1) return;
    final old = _playlists[i];
    _playlists[i] = Playlist(
      id: old.id,
      name: old.name,
      tracks: old.tracks,
      createdAt: old.createdAt,
      coverImage: cover,
    );
    await _savePlaylists();
    notifyListeners();
  }

  Future<bool> addToPlaylist(String playlistId, Track track) async {
    final index = _playlists.indexWhere((p) => p.id == playlistId);
    if (index == -1) return false;
    final tracks = _playlists[index].tracks;
    if (tracks.any((t) => t.id == track.id)) return false;
    tracks.add(track);
    notifyListeners();
    await _savePlaylists();
    return true;
  }

  Future<void> removeFromPlaylist(String playlistId, Track track) async {
    final index = _playlists.indexWhere((p) => p.id == playlistId);
    if (index != -1) {
      final p = _playlists[index];
      _playlists[index] = Playlist(
        id: p.id,
        name: p.name,
        tracks: p.tracks.where((t) => t.id != track.id).toList(),
        createdAt: p.createdAt,
        coverImage: p.coverImage,
      );
      notifyListeners();
      await _savePlaylists();
    }
  }

  Future<void> renamePlaylist(String playlistId, String name) async {
    final i = _playlists.indexWhere((p) => p.id == playlistId);
    final trimmed = name.trim();
    if (i == -1 || trimmed.isEmpty) return;
    final old = _playlists[i];
    _playlists[i] = Playlist(
      id: old.id,
      name: trimmed,
      tracks: old.tracks,
      createdAt: old.createdAt,
      coverImage: old.coverImage,
    );
    await _savePlaylists();
    notifyListeners();
  }

  Future<void> deletePlaylist(String playlistId) async {
    _playlists.removeWhere((p) => p.id == playlistId);
    notifyListeners();
    await _savePlaylists();
  }

  List<Track> searchTracks(String query) {
    if (query.isEmpty) return _allTracks;

    final lowerQuery = query.toLowerCase();
    return _allTracks.where((track) {
      return track.title.toLowerCase().contains(lowerQuery) ||
          track.artist.toLowerCase().contains(lowerQuery) ||
          track.album.toLowerCase().contains(lowerQuery);
    }).toList();
  }

  List<Album> searchAlbums(String query) {
    if (query.isEmpty) return _albums;

    final lowerQuery = query.toLowerCase();
    return _albums.where((album) {
      return album.name.toLowerCase().contains(lowerQuery) ||
          album.artist.toLowerCase().contains(lowerQuery);
    }).toList();
  }

  List<Artist> searchArtists(String query) {
    if (query.isEmpty) return _artists;

    final lowerQuery = query.toLowerCase();
    return _artists.where((artist) {
      return artist.name.toLowerCase().contains(lowerQuery);
    }).toList();
  }

  Future<void> updateTrackMetadata(Track updatedTrack) async {
    final index = _allTracks.indexWhere((track) => track.id == updatedTrack.id);
    if (index == -1) return;

    _allTracks[index] = updatedTrack;
    _rebuildCollections();
    await _saveLibraryCache();
    notifyListeners();
  }
}
