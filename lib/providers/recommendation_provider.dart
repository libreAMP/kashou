import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/mixes.dart';
import '../services/play_log.dart';
import '../services/ytmusic_service.dart';
import 'audio_provider.dart';
import 'library_provider.dart';
import 'settings_provider.dart';

class RecommendationProvider extends ChangeNotifier {
  RecommendationProvider([this._settings, this._library]);

  final YtMusicService _ytm = const YtMusicService();
  final SettingsProvider? _settings;
  final LibraryProvider? _library;

  Map<String, String> get _dislikes => _library?.dislikes ?? const {};

  // off by default, the fan-out (searches + 10 fetches per play) trips youtube's bot detection
  bool get _autoQueueRecommendations => _settings?.autoplay ?? true;

  List<Map<String, dynamic>> _recommendations = [];
  List<Map<String, dynamic>> _relatedVideos = [];
  List<Map<String, dynamic>> _tasteShelves = [];
  List<Map<String, dynamic>> _mixes = [];
  List<String> _topArtists = [];
  bool _isLoading = false;
  String? _lastVideoId;

  List<Map<String, dynamic>> get recommendations => wanted(_recommendations);
  List<Map<String, dynamic>> get relatedVideos => wanted(_relatedVideos);
  List<Map<String, dynamic>> get tasteShelves => [
        if (_mixes.isNotEmpty) {'title': 'Made for you', 'items': _mixes},
        ..._tasteShelves,
      ];
  List<String> get topArtists => _topArtists;
  bool get isLoading => _isLoading;

  List<Map<String, dynamic>> wanted(Iterable<Map<String, dynamic>> songs) =>
      dropDisliked(songs, _dislikes);

  static List<Map<String, dynamic>> dropDisliked(
      Iterable<Map<String, dynamic>> songs, Map<String, String> dislikes) {
    final tired = tiredArtists(dislikes);
    final kept = songs.where((s) => !dislikes.containsKey(s['id'])).toList();
    bool isTired(Map<String, dynamic> s) =>
        tired.contains((s['channel'] as String? ?? '').toLowerCase());
    return [
      ...kept.where((s) => !isTired(s)),
      ...kept.where(isTired),
    ];
  }

  static Set<String> tiredArtists(Map<String, String> dislikes) {
    final counts = <String, int>{};
    for (final artist in dislikes.values) {
      counts.update(artist.toLowerCase(), (n) => n + 1, ifAbsent: () => 1);
    }
    return {
      for (final e in counts.entries)
        if (e.value >= 3) e.key
    };
  }

  Future<void> loadInitialRecommendations({bool force = false}) async {
    if (!force && _recommendations.isNotEmpty) return; // Already loaded

    _isLoading = true;
    notifyListeners();

    try {
      _recommendations = await _ytm.searchSongs('top songs today', limit: 15);
      debugPrint(
          '[Recommendations] Loaded ${_recommendations.length} initial recommendations');
    } catch (e) {
      debugPrint('Error loading initial recommendations: $e');
      _recommendations = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateRecommendations(Track? currentTrack,
      {AudioProvider? audioProvider}) async {
    if (currentTrack == null) return;

    _isLoading = true;
    notifyListeners();

    try {
      final videoId = _extractVideoId(currentTrack);

      if (videoId != null && videoId != _lastVideoId) {
        _lastVideoId = videoId;

        await _fetchRelatedVideos(videoId);

        if (_autoQueueRecommendations && audioProvider != null) {
          await _queueRecommendations(audioProvider);
        }
      } else if (!_isYouTubeTrack(currentTrack)) {
        await _fetchLocalTrackRecommendations(currentTrack);
      }
    } catch (e) {
      debugPrint('Error updating recommendations: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _fetchRelatedVideos(String videoId) async {
    try {
      final radio = await _ytm.getSongRadio(videoId);
      _relatedVideos =
          wanted(radio.where((v) => v['id'] != videoId)).take(15).toList();
      debugPrint(
          '[Recommendations] Found ${_relatedVideos.length} related tracks');
    } catch (e) {
      debugPrint('Error fetching related tracks: $e');
      _relatedVideos = [];
    }
  }

  Future<void> fetchPersonalizedFromHistory(
      List<Map<String, dynamic>> recentHistory) async {
    if (recentHistory.isEmpty) {
      _recommendations = [];
      return;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final personalized = <Map<String, dynamic>>[];
      final seen = <String>{};

      // random picks from recent history, always seeding the newest two got stale
      final ids = {
        ...recentHistory.map(_historyVideoId),
        for (final t in _library?.favoriteTracks ?? const <Track>[]) t.videoId,
      }.whereType<String>().where((id) => !_dislikes.containsKey(id)).toList()
        ..shuffle();
      final seeds = ids.take(3);

      for (final seed in seeds) {
        final radio = await _ytm.getSongRadio(seed, limit: 12);
        for (final t in radio) {
          if (seen.add(t['id'] as String? ?? '')) personalized.add(t);
        }
      }

      // no ids to seed from, fall back to the top artists
      if (personalized.isEmpty) {
        final artists = recentHistory
            .map((e) => e['artist'] as String?)
            .where((a) => a != null && a != 'Unknown' && a.isNotEmpty)
            .cast<String>()
            .toSet()
            .take(2);
        for (final artist in artists) {
          for (final t in await _ytm.searchSongs(artist, limit: 8)) {
            if (seen.add(t['id'] as String? ?? '')) personalized.add(t);
          }
        }
      }

      personalized.shuffle();
      _recommendations = wanted(personalized).take(15).toList();

      debugPrint(
          '[Recommendations] Generated ${_recommendations.length} personalized from history');
    } catch (e) {
      debugPrint('Error fetching personalized recommendations: $e');
      _recommendations = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadMixes() async {
    try {
      _mixes = buildMixes(
        await PlayLog.instance.read(),
        now: DateTime.now(),
        skip: (song) => _dislikes.containsKey(song['id']),
      );
      notifyListeners();
    } catch (e) {
      debugPrint('Error building mixes: $e');
    }
  }

  Future<List<Map<String, dynamic>>> mixSongs(Map<String, dynamic> mix) async {
    final songs = (mix['songs'] as List).cast<Map<String, dynamic>>();
    final seed = mix['seed'] as String?;
    if (seed == null) return songs;
    return blend(songs, wanted(await _ytm.getSongRadio(seed)));
  }

  Future<void> fetchTasteShelves(List<Map<String, dynamic>> history) async {
    await _loadMixes();
    _topArtists = pickTopArtists(history, skip: tiredArtists(_dislikes));
    final pages = await Future.wait(_topArtists.map((name) async {
      final id = await _ytm.findArtistId(name);
      return id == null ? null : await _ytm.getArtist(id);
    }));
    _tasteShelves = buildTasteShelves(pages.whereType<Map<String, dynamic>>());
    notifyListeners();
  }

  static List<Map<String, dynamic>> rankShelves(
      List<Map<String, dynamic>> shelves, List<String> artists) {
    final names = artists.map((a) => a.toLowerCase()).toList();
    int hits(Map<String, dynamic> shelf) =>
        (shelf['items'] as List).where((it) {
          final sub = (it['subtitle'] as String? ?? '').toLowerCase();
          return names.any(sub.contains);
        }).length;
    final scored = [for (final s in shelves) (s, hits(s))];
    final matched = scored.where((e) => e.$2 > 0).toList()
      ..sort((a, b) => b.$2 - a.$2);
    return [
      for (final e in matched) e.$1,
      for (final e in scored.where((e) => e.$2 == 0)) e.$1,
    ];
  }

  static List<String> pickTopArtists(List<Map<String, dynamic>> history,
      {int count = 3, Set<String> skip = const {}}) {
    final plays = <String, int>{};
    for (final e in history) {
      final name = (e['artist'] as String? ?? '')
          .replaceAll(RegExp(r'\s*-\s*Topic$'), '')
          .trim();
      if (name.isEmpty || name == 'Unknown') continue;
      if (skip.contains(name.toLowerCase())) continue;
      plays[name] = (plays[name] ?? 0) + 1;
    }
    final names = plays.keys.toList()
      ..sort((a, b) => plays[b]!.compareTo(plays[a]!));
    return names.take(count).toList();
  }

  // round robin across artists so one of them cannot fill a shelf
  static List<Map<String, dynamic>> buildTasteShelves(
      Iterable<Map<String, dynamic>> artistPages) {
    final pages = artistPages.toList();
    final own = {for (final p in pages) p['name']};
    List<Map<String, dynamic>> pick(String type) {
      final lists = [
        for (final p in pages)
          [
            for (final shelf in (p['shelves'] as List? ?? const []))
              for (final it in (shelf['items'] as List))
                if (it['type'] == type)
                  {
                    ...it as Map<String, dynamic>,
                    if (type == 'album')
                      'subtitle': '${p['name']} • ${it['subtitle']}',
                  }
          ]
      ];
      final seen = <String>{};
      final out = <Map<String, dynamic>>[];
      for (var i = 0; lists.any((l) => i < l.length); i++) {
        for (final l in lists) {
          if (i < l.length &&
              !own.contains(l[i]['title']) &&
              seen.add(l[i]['playlistId'] as String)) {
            out.add(l[i]);
          }
        }
      }
      return out.take(12).toList();
    }

    return [
      {'title': 'Albums for you', 'items': pick('album')},
      {'title': 'Artists for you', 'kind': 'artists', 'items': pick('artist')},
      {'title': 'Playlists for you', 'items': pick('playlist')},
    ].where((s) => (s['items'] as List).isNotEmpty).toList();
  }

  Future<void> _fetchLocalTrackRecommendations(Track track) async {
    try {
      final query = track.artist != 'Unknown' && track.artist.isNotEmpty
          ? '${track.artist} ${track.title}'
          : track.title;
      _recommendations = await _ytm.searchSongs(query, limit: 15);

      debugPrint(
          '[Recommendations] Found ${_recommendations.length} recommendations for local track');
    } catch (e) {
      debugPrint('Error fetching local track recommendations: $e');
      _recommendations = [];
    }
  }

  void clearRecommendations() {
    _recommendations = [];
    _relatedVideos = [];
    _lastVideoId = null;
    notifyListeners();
  }

  bool _isYouTubeTrack(Track track) {
    return track.path.contains('youtube.com') ||
        track.path.contains('youtu.be') ||
        track.sourceUrl?.contains('youtube') == true;
  }

  final Map<String, List<Map<String, dynamic>>> _radioCache = {};
  String? _lastQueuedVideoId;

  Future<void> queueRadioFor(Track track, AudioProvider audioProvider) async {
    if (!_autoQueueRecommendations) return;
    final videoId = _extractVideoId(track);
    if (videoId == null || videoId == _lastQueuedVideoId) return;
    _lastQueuedVideoId = videoId;
    try {
      var radio = _radioCache[videoId];
      if (radio == null) {
        radio = await _ytm.getSongRadio(videoId);
        _radioCache[videoId] = radio;
      }
      final tracks = <Track>[];
      for (final video
          in wanted(radio.where((v) => v['id'] != videoId)).take(8)) {
        final t = await _convertVideoToTrack(video);
        if (t != null) tracks.add(t);
      }
      if (tracks.isNotEmpty) audioProvider.addTracksToQueue(tracks);
    } catch (e) {
      debugPrint('Error queuing radio: $e');
    }
  }

  Future<void> _queueRecommendations(AudioProvider audioProvider) async {
    try {
      final tracksToQueue = <Map<String, dynamic>>[
        ...relatedVideos.take(5),
        ...recommendations.take(5),
      ];

      if (tracksToQueue.isEmpty) return;

      final tracks = <Track>[];
      for (final video in tracksToQueue) {
        final track = await _convertVideoToTrack(video);
        if (track != null) {
          tracks.add(track);
        }
      }

      if (tracks.isNotEmpty) {
        audioProvider.addTracksToQueue(tracks);
        debugPrint('[Recommendations] Added ${tracks.length} tracks to queue');
      }
    } catch (e) {
      debugPrint('Error queuing recommendations: $e');
    }
  }

  Future<Track?> _convertVideoToTrack(Map<String, dynamic> video) async {
    try {
      final videoId = video['id']?.toString() ?? '';
      if (videoId.isEmpty) return null;

      final videoUrl =
          video['url'] ?? 'https://www.youtube.com/watch?v=$videoId';
      final durationSeconds = _asInt(video['duration']) ?? 0;

      final track = Track(
        id: videoId,
        title: video['title'] as String? ?? 'Unknown',
        artist: video['channel'] as String? ?? 'Unknown',
        album: '',
        path: videoUrl,
        duration: Duration(seconds: durationSeconds),
        sourceUrl: videoUrl,
        artistId: video['artistId'] as String?,
        views: video['views'] as String?,
        thumbnailUrl: video['thumbnail'] as String?,
      );

      return track;
    } catch (e) {
      debugPrint('Error converting video to track: $e');
      return null;
    }
  }

  int? _asInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  String? _extractVideoId(Track track) {
    if (track.id.length == 11 && !track.id.contains('/')) {
      return track.id;
    }
    final url = track.sourceUrl ?? track.path;
    if (!url.contains('youtube') && !url.contains('youtu.be')) {
      return null;
    }

    final uri = Uri.tryParse(url);
    if (uri == null) return null;

    // From youtu.be short URLs
    if (uri.host.contains('youtu.be')) {
      return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
    }

    // From query parameter
    final videoId = uri.queryParameters['v'];
    if (videoId != null && videoId.isNotEmpty) {
      return videoId;
    }

    // From embed or shorts URLs
    if (uri.pathSegments.length >= 2) {
      if (uri.pathSegments[0] == 'embed' || uri.pathSegments[0] == 'shorts') {
        return uri.pathSegments[1];
      }
    }

    return null;
  }

  String? _historyVideoId(Map<String, dynamic> entry) {
    final id = entry['id'] as String?;
    if (id != null && id.length == 11) return id;
    final url = entry['sourceUrl'] as String? ?? entry['url'] as String?;
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    if (uri.host.contains('youtu.be')) {
      return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
    }
    return uri.queryParameters['v'];
  }
}
