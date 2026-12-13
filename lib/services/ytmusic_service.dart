import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:http/http.dart' as http;

// youtube music browse endpoints
class YtMusicService {
  static const _base =
      'https://music.youtube.com/youtubei/v1/browse?prettyPrint=false';
  static const _clientVersion = '1.20260213.01.00';

  static final Map<String, _Cached> _cache = HashMap();
  static const _ttl = Duration(minutes: 15);

  static void clearCache() {
    _cache.clear();
  }

  const YtMusicService();

  Future<Map<String, dynamic>?> _browse(String browseId,
      {String? params}) async {
    try {
      final res = await http
          .post(
            Uri.parse(_base),
            headers: const {
              'Content-Type': 'application/json',
              'User-Agent': 'Mozilla/5.0',
              'X-Goog-Api-Format-Version': '1',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': _clientVersion,
                  // follow the device locale
                  'hl': PlatformDispatcher.instance.locale.languageCode,
                  if (PlatformDispatcher.instance.locale.countryCode != null)
                    'gl': PlatformDispatcher.instance.locale.countryCode,
                }
              },
              'browseId': browseId,
              if (params != null) 'params': params,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getHomeShelves() async {
    final hit = _get('home');
    if (hit != null) return hit;

    final json = await _browse('FEmusic_home');
    if (json == null) return const [];

    final shelves = <Map<String, dynamic>>[];
    final raw = <dynamic>[];
    _collect(json, 'musicCarouselShelfRenderer', raw);
    for (final shelf in raw) {
      final header = shelf['header']?['musicCarouselShelfBasicHeaderRenderer'];
      final title = _text(header?['title']);
      final strapline = _text(header?['strapline']);
      final headerThumb = _lastThumb(header?['thumbnail']
          ?['musicThumbnailRenderer']?['thumbnail']?['thumbnails']);
      final items = _playlistItems(shelf['contents']);
      if (items.isNotEmpty) {
        final isArtistShelf = items.every((it) => it['type'] == 'artist') ||
            (strapline != null && strapline.toUpperCase().contains('SIMILAR'));
        shelves.add({
          'title': title ?? 'For you',
          if (strapline != null) 'strapline': strapline,
          if (headerThumb != null) 'headerThumb': headerThumb,
          if (isArtistShelf) 'kind': 'artists',
          'items': items,
        });
        continue;
      }
      final songs = <Map<String, dynamic>>[];
      final rows = <dynamic>[];
      _collect(shelf['contents'], 'musicResponsiveListItemRenderer', rows);
      for (final r in rows) {
        final song = _songFromRow(r);
        if (song != null) songs.add(song);
      }
      if (songs.isNotEmpty) {
        shelves.add({
          'title': title ?? 'Songs for you',
          'kind': 'songs',
          'items': songs,
        });
      }
    }
    _put('home', shelves);
    return shelves;
  }

  Future<List<Map<String, dynamic>>> getMoodsAndGenres() async {
    final hit = _get('moods');
    if (hit != null) return hit;

    final json = await _browse('FEmusic_moods_and_genres');
    if (json == null) return const [];

    final sections = <Map<String, dynamic>>[];
    final grids = <dynamic>[];
    _collect(json, 'gridRenderer', grids);
    for (final grid in grids) {
      final section = _text(grid['header']?['gridHeaderRenderer']?['title']);
      final items = <Map<String, dynamic>>[];
      final btns = <dynamic>[];
      _collect(grid, 'musicNavigationButtonRenderer', btns);
      for (final b in btns) {
        final title = _text(b['buttonText']);
        final params = b['clickCommand']?['browseEndpoint']?['params'];
        if (title != null && params is String) {
          items.add({
            'title': title,
            'params': params,
            'color': b['solid']?['leftStripeColor'],
          });
        }
      }
      if (items.isNotEmpty) {
        sections.add({'section': section ?? '', 'items': items});
      }
    }
    _put('moods', sections);
    return sections;
  }

  Future<List<Map<String, dynamic>>> getMoodCategory(String params) async {
    final key = 'cat_$params';
    final hit = _get(key);
    if (hit != null) return hit;

    final json =
        await _browse('FEmusic_moods_and_genres_category', params: params);
    if (json == null) return const [];

    final shelves = <Map<String, dynamic>>[];
    final raw = <dynamic>[];
    _collect(json, 'musicCarouselShelfRenderer', raw);
    for (final shelf in raw) {
      final title = _text(
          shelf['header']?['musicCarouselShelfBasicHeaderRenderer']?['title']);
      final items = _playlistItems(shelf['contents']);
      if (items.isNotEmpty) {
        shelves.add({'title': title ?? '', 'items': items});
      }
    }
    // some categories lay playlists out in a grid instead of a carousel
    if (shelves.isEmpty) {
      final grids = <dynamic>[];
      _collect(json, 'gridRenderer', grids);
      for (final grid in grids) {
        final items = _playlistItems(grid['items']);
        if (items.isNotEmpty) {
          shelves.add({
            'title':
                _text(grid['header']?['gridHeaderRenderer']?['title']) ?? '',
            'items': items
          });
        }
      }
    }
    _put(key, shelves);
    return shelves;
  }

  // music search, songs filter
  Future<List<Map<String, dynamic>>> searchSongs(String query,
      {int limit = 20}) async {
    final key = 'ssong_${query.trim().toLowerCase()}';
    final hit = _get(key);
    if (hit != null) return hit;

    try {
      final res = await http
          .post(
            Uri.parse(
                'https://music.youtube.com/youtubei/v1/search?prettyPrint=false'),
            headers: const {
              'Content-Type': 'application/json',
              'User-Agent': 'Mozilla/5.0',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': _clientVersion,
                  'hl': PlatformDispatcher.instance.locale.languageCode,
                  if (PlatformDispatcher.instance.locale.countryCode != null)
                    'gl': PlatformDispatcher.instance.locale.countryCode,
                }
              },
              'query': query,
              'params': 'EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D',
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return const [];

      final rows = <dynamic>[];
      _collect(jsonDecode(res.body), 'musicResponsiveListItemRenderer', rows);
      final out = <Map<String, dynamic>>[];
      for (final r in rows) {
        final song = _songFromRow(r);
        if (song != null) out.add(song);
        if (out.length >= limit) break;
      }
      _put(key, out);
      return out;
    } catch (_) {
      return const [];
    }
  }

  // a played song seeds a radio of genuinely related tracks
  Future<List<Map<String, dynamic>>> getSongRadio(String videoId,
      {int limit = 25}) async {
    final key = 'radio_$videoId';
    final hit = _get(key);
    if (hit != null) return hit;

    try {
      final res = await http
          .post(
            Uri.parse(
                'https://music.youtube.com/youtubei/v1/next?prettyPrint=false'),
            headers: const {
              'Content-Type': 'application/json',
              'User-Agent': 'Mozilla/5.0',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': _clientVersion,
                  'hl': PlatformDispatcher.instance.locale.languageCode,
                  if (PlatformDispatcher.instance.locale.countryCode != null)
                    'gl': PlatformDispatcher.instance.locale.countryCode,
                }
              },
              'videoId': videoId,
              'playlistId': 'RDAMVM$videoId',
              'isAudioOnly': true,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return const [];

      final panel = <dynamic>[];
      _collect(jsonDecode(res.body), 'playlistPanelVideoRenderer', panel);
      final out = <Map<String, dynamic>>[];
      for (final p in panel) {
        final id = p['videoId'];
        if (id is! String || id == videoId) continue;
        final title = _text(p['title']);
        if (title == null) continue;
        final by = _text(p['longBylineText']) ?? _text(p['shortBylineText']);
        final views = _viewsFromByline(by);
        final dur = _clock(_text(p['lengthText']));
        out.add({
          'id': id,
          'title': title,
          'url': 'https://www.youtube.com/watch?v=$id',
          'channel': by?.split(' • ').first ?? '',
          if (dur != null) 'duration': dur,
          if (views != null) 'views': views,
          'artistId': _artistIdFromRuns(p['longBylineText']) ??
              _artistIdFromRuns(p['shortBylineText']),
          'thumbnail': _lastThumb(p['thumbnail']?['thumbnails']),
        });
        if (out.length >= limit) break;
      }
      _put(key, out);
      return out;
    } catch (_) {
      return const [];
    }
  }

  Map<String, dynamic>? _songFromRow(Map r) {
    final videoId = _videoId(r);
    if (videoId == null) return null;
    final cols = r['flexColumns'] as List?;
    if (cols == null || cols.isEmpty) return null;
    final title =
        _text(cols[0]['musicResponsiveListItemFlexColumnRenderer']?['text']);
    if (title == null) return null;
    final artist = cols.length > 1
        ? _text(cols[1]['musicResponsiveListItemFlexColumnRenderer']?['text'])
        : null;
    final plays = cols.length > 2
        ? _text(cols[2]['musicResponsiveListItemFlexColumnRenderer']?['text'])
        : null;
    final dur = _duration(r);
    return {
      'id': videoId,
      'title': title,
      'url': 'https://www.youtube.com/watch?v=$videoId',
      'channel': artist?.split(' • ').first ?? '',
      if (dur != null) 'duration': dur,
      if (plays != null && plays.toLowerCase().contains('play')) 'views': plays,
      if (cols.length > 1) 'artistId': _artistIdFrom(cols[1]),
      'thumbnail': _lastThumb(r['thumbnail']?['musicThumbnailRenderer']
          ?['thumbnail']?['thumbnails']),
    };
  }

  // artist search filter, top hit is good enough for a name lookup
  Future<String?> findArtistId(String name) async {
    // topic channels are just the artist with a suffix
    name = name.replaceAll(RegExp(r'\s*-\s*Topic$'), '').trim();
    if (name.isEmpty || name == 'Unknown') return null;
    final key = 'sart_${name.toLowerCase()}';
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.at) < _ttl) {
      return hit.value.isEmpty ? null : hit.value.first['browseId'] as String?;
    }

    try {
      final res = await http
          .post(
            Uri.parse(
                'https://music.youtube.com/youtubei/v1/search?prettyPrint=false'),
            headers: const {
              'Content-Type': 'application/json',
              'User-Agent': 'Mozilla/5.0',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': _clientVersion,
                  'hl': PlatformDispatcher.instance.locale.languageCode,
                  if (PlatformDispatcher.instance.locale.countryCode != null)
                    'gl': PlatformDispatcher.instance.locale.countryCode,
                }
              },
              'query': name,
              'params': 'EgWKAQIgAWoKEAkQChAFEAMQBA%3D%3D',
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;

      final rows = <dynamic>[];
      _collect(jsonDecode(res.body), 'musicResponsiveListItemRenderer', rows);
      for (final r in rows) {
        final bid = r['navigationEndpoint']?['browseEndpoint']?['browseId'];
        if (bid is String && bid.startsWith('UC')) {
          _cache[key] = _Cached([
            {'browseId': bid}
          ]);
          return bid;
        }
      }
      _cache[key] = _Cached(const []);
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> findArtistThumb(String name) async {
    name = name.replaceAll(RegExp(r'\s*-\s*Topic$'), '').trim();
    if (name.isEmpty ||
        name.toLowerCase() == 'unknown' ||
        name.toLowerCase() == 'unknown artist') {
      return null;
    }
    final key = 'arthumb_${name.toLowerCase()}';
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.at) < _ttl) {
      return hit.value.isEmpty ? null : hit.value.first['url'] as String?;
    }

    try {
      final res = await http
          .post(
            Uri.parse(
                'https://music.youtube.com/youtubei/v1/search?prettyPrint=false'),
            headers: const {
              'Content-Type': 'application/json',
              'User-Agent': 'Mozilla/5.0',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': _clientVersion,
                  'hl': PlatformDispatcher.instance.locale.languageCode,
                  if (PlatformDispatcher.instance.locale.countryCode != null)
                    'gl': PlatformDispatcher.instance.locale.countryCode,
                }
              },
              'query': name,
              'params': 'EgWKAQIgAWoKEAkQChAFEAMQBA%3D%3D',
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;

      final rows = <dynamic>[];
      _collect(jsonDecode(res.body), 'musicResponsiveListItemRenderer', rows);
      for (final r in rows) {
        final bid = r['navigationEndpoint']?['browseEndpoint']?['browseId'];
        if (bid is String && bid.startsWith('UC')) {
          final thumbs = r['thumbnail']?['musicThumbnailRenderer']?['thumbnail']
              ?['thumbnails'];
          if (thumbs is List && thumbs.isNotEmpty) {
            var url = thumbs.last['url'] as String?;
            if (url != null) {
              if (url.contains('=w120-h120')) {
                url = url.replaceAll('=w120-h120', '=w512-h512');
              }
              _cache[key] = _Cached([
                {'url': url}
              ]);
              return url;
            }
          }
        }
      }
      _cache[key] = _Cached(const []);
      return null;
    } catch (_) {
      return null;
    }
  }

  // the artist run in a flex column links to their channel browse
  String? _artistIdFrom(dynamic col) => _artistIdFromRuns(
      col['musicResponsiveListItemFlexColumnRenderer']?['text']);

  String? _artistIdFromRuns(dynamic node) {
    final runs = node?['runs'];
    if (runs is! List) return null;
    for (final run in runs) {
      final bid = run['navigationEndpoint']?['browseEndpoint']?['browseId'];
      if (bid is String && bid.startsWith('UC')) return bid;
    }
    return null;
  }

  Future<Map<String, dynamic>?> getArtist(String browseId) async {
    final key = 'artist_$browseId';
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.at) < _ttl) {
      return hit.value.isEmpty ? null : hit.value.first;
    }

    final json = await _browse(browseId);
    if (json == null) return null;

    final header = json['header'];
    final name = _text(header?['musicImmersiveHeaderRenderer']?['title']) ??
        _text(header?['musicVisualHeaderRenderer']?['title']);
    final thumb = _deepThumbs(header);

    final sections = <dynamic>[];
    _collect(json, 'sectionListRenderer', sections);
    final contents = sections.isNotEmpty ? sections.first['contents'] : null;

    final songs = <Map<String, dynamic>>[];
    final shelves = <Map<String, dynamic>>[];
    if (contents is List) {
      for (final c in contents) {
        final shelf = c['musicShelfRenderer'];
        if (shelf != null) {
          final rows = <dynamic>[];
          _collect(shelf['contents'], 'musicResponsiveListItemRenderer', rows);
          for (final r in rows) {
            final s = _songFromRow(r);
            if (s != null) songs.add(s);
          }
          continue;
        }
        final carousel = c['musicCarouselShelfRenderer'];
        if (carousel != null) {
          final title = _text(carousel['header']
              ?['musicCarouselShelfBasicHeaderRenderer']?['title']);
          final items = _playlistItems(carousel['contents']);
          if (items.isNotEmpty) {
            shelves.add({'title': title ?? '', 'items': items});
          }
        }
      }
    }

    final artist = {
      'name': name,
      'thumbnail': thumb,
      'songs': songs,
      'shelves': shelves,
    };
    _cache[key] = _Cached([artist]);
    return artist;
  }

  String? _deepThumbs(dynamic node) {
    final t = <dynamic>[];
    _collect(node, 'thumbnails', t);
    for (final list in t) {
      if (list is List && list.isNotEmpty) return list.last['url'] as String?;
    }
    return null;
  }

  // community playlists filter
  Future<List<Map<String, dynamic>>> searchPlaylists(String query,
      {int limit = 12}) async {
    final key = 'spl_${query.trim().toLowerCase()}';
    final hit = _get(key);
    if (hit != null) return hit;

    try {
      final res = await http
          .post(
            Uri.parse(
                'https://music.youtube.com/youtubei/v1/search?prettyPrint=false'),
            headers: const {
              'Content-Type': 'application/json',
              'User-Agent': 'Mozilla/5.0',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': _clientVersion,
                  'hl': PlatformDispatcher.instance.locale.languageCode,
                  if (PlatformDispatcher.instance.locale.countryCode != null)
                    'gl': PlatformDispatcher.instance.locale.countryCode,
                }
              },
              'query': query,
              'params': 'EgeKAQQoAEABagoQAxAEEAoQCRAF',
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return const [];

      final rows = <dynamic>[];
      _collect(jsonDecode(res.body), 'musicResponsiveListItemRenderer', rows);

      final out = <Map<String, dynamic>>[];
      for (final r in rows) {
        final browseId =
            r['navigationEndpoint']?['browseEndpoint']?['browseId'];
        if (browseId is! String || !browseId.startsWith('VL')) continue;
        final cols = r['flexColumns'] as List?;
        final title = cols != null && cols.isNotEmpty
            ? _text(
                cols[0]['musicResponsiveListItemFlexColumnRenderer']?['text'])
            : null;
        if (title == null) continue;
        final subtitle = cols != null && cols.length > 1
            ? _text(
                cols[1]['musicResponsiveListItemFlexColumnRenderer']?['text'])
            : null;
        out.add({
          'playlistId': browseId,
          'title': title,
          'subtitle': subtitle ?? '',
          'thumbnail': _lastThumb(r['thumbnail']?['musicThumbnailRenderer']
              ?['thumbnail']?['thumbnails']),
        });
        if (out.length >= limit) break;
      }
      _put(key, out);
      return out;
    } catch (_) {
      return const [];
    }
  }

  // songs inside a playlist
  Future<List<Map<String, dynamic>>> getPlaylistSongs(String playlistId,
      {int limit = 100}) async {
    final id =
        playlistId.startsWith('VL') ? playlistId.substring(2) : playlistId;
    final key = 'pl_$id';
    final hit = _get(key);
    if (hit != null) return hit;

    final json = await _browse('VL$id');
    if (json == null) return const [];

    final rows = <dynamic>[];
    _collect(json, 'musicResponsiveListItemRenderer', rows);

    final songs = <Map<String, dynamic>>[];
    for (final r in rows) {
      final videoId = _videoId(r);
      if (videoId == null) continue;
      final cols = r['flexColumns'] as List?;
      final title = cols != null && cols.isNotEmpty
          ? _text(cols[0]['musicResponsiveListItemFlexColumnRenderer']?['text'])
          : null;
      if (title == null) continue;
      final artist = cols != null && cols.length > 1
          ? _text(cols[1]['musicResponsiveListItemFlexColumnRenderer']?['text'])
          : null;
      final artistId =
          cols != null && cols.length > 1 ? _artistIdFrom(cols[1]) : null;
      final thumb = _lastThumb(r['thumbnail']?['musicThumbnailRenderer']
          ?['thumbnail']?['thumbnails']);
      songs.add({
        'id': videoId,
        'title': title,
        'url': 'https://www.youtube.com/watch?v=$videoId',
        'channel': artist ?? '',
        'thumbnail': thumb,
        'duration': _duration(r),
        if (artistId != null) 'artistId': artistId,
      });
      if (songs.length >= limit) break;
    }
    _put(key, songs);
    return songs;
  }

  Future<String?> getPlaylistTitle(String playlistId) async {
    final id =
        playlistId.startsWith('VL') ? playlistId.substring(2) : playlistId;
    final json = await _browse('VL$id');
    if (json == null) return null;
    final header = json['header'];
    final h = header?['musicDetailHeaderRenderer'] ??
        header?['musicEditableHeaderRenderer']?['header']
            ?['musicDetailHeaderRenderer'] ??
        header?['musicResponsiveHeaderRenderer'];
    final t = _text(h?['title']);
    if (t != null && t.isNotEmpty) return t;
    // microformat keeps the title when signed out
    return json['microformat']?['microformatDataRenderer']?['title'] as String?;
  }

  Future<String?> getPlaylistThumb(String playlistId) async {
    final id =
        playlistId.startsWith('VL') ? playlistId.substring(2) : playlistId;
    final json = await _browse('VL$id');
    final thumbs = json?['microformat']?['microformatDataRenderer']
        ?['thumbnail']?['thumbnails'];
    if (thumbs is List && thumbs.isNotEmpty) {
      return (thumbs.last as Map<String, dynamic>)['url'] as String?;
    }
    return null;
  }

  List<Map<String, dynamic>> _playlistItems(dynamic contents) {
    final out = <Map<String, dynamic>>[];
    if (contents is! List) return out;
    for (final c in contents) {
      final r = c['musicTwoRowItemRenderer'];
      if (r == null) continue;
      final nav = r['navigationEndpoint']?['browseEndpoint'];
      final browseId = nav?['browseId'] as String?;
      if (browseId == null) continue;
      final isArtist = browseId.startsWith('UC') ||
          r['thumbnailRenderer']?['musicThumbnailRenderer']?['thumbnailCrop'] ==
              'MUSIC_THUMBNAIL_CROP_CIRCLE';
      final isAlbum = browseId.startsWith('MPRE');
      final isPlaylist = browseId.startsWith('VL') ||
          browseId.startsWith('PL') ||
          browseId.startsWith('RD');
      if (!isAlbum && !isPlaylist && !isArtist) continue;
      out.add({
        'playlistId': browseId,
        'type': isArtist ? 'artist' : (isAlbum ? 'album' : 'playlist'),
        'title': _text(r['title']) ?? '',
        'subtitle': _text(r['subtitle']) ?? '',
        'thumbnail': _lastThumb(r['thumbnailRenderer']
            ?['musicThumbnailRenderer']?['thumbnail']?['thumbnails']),
      });
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> searchAlbums(String query,
      {int limit = 12}) async {
    final key = 'sal_${query.trim().toLowerCase()}';
    final hit = _get(key);
    if (hit != null) return hit;

    try {
      final res = await http
          .post(
            Uri.parse(
                'https://music.youtube.com/youtubei/v1/search?prettyPrint=false'),
            headers: const {
              'Content-Type': 'application/json',
              'User-Agent': 'Mozilla/5.0',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': _clientVersion,
                  'hl': PlatformDispatcher.instance.locale.languageCode,
                  if (PlatformDispatcher.instance.locale.countryCode != null)
                    'gl': PlatformDispatcher.instance.locale.countryCode,
                }
              },
              'query': query,
              'params': 'EgWKAQIYAWoKEAkQChAFEAMQBA%3D%3D',
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return const [];

      final rows = <dynamic>[];
      _collect(jsonDecode(res.body), 'musicResponsiveListItemRenderer', rows);

      final out = <Map<String, dynamic>>[];
      for (final r in rows) {
        final browseId =
            r['navigationEndpoint']?['browseEndpoint']?['browseId'];
        if (browseId is! String || !browseId.startsWith('MPRE')) continue;
        final cols = r['flexColumns'] as List?;
        final title = cols != null && cols.isNotEmpty
            ? _text(
                cols[0]['musicResponsiveListItemFlexColumnRenderer']?['text'])
            : null;
        if (title == null) continue;
        final subtitle = cols != null && cols.length > 1
            ? _text(
                cols[1]['musicResponsiveListItemFlexColumnRenderer']?['text'])
            : null;
        out.add({
          'playlistId': browseId,
          'type': 'album',
          'title': title,
          'subtitle': subtitle ?? '',
          'thumbnail': _lastThumb(r['thumbnail']?['musicThumbnailRenderer']
              ?['thumbnail']?['thumbnails']),
        });
        if (out.length >= limit) break;
      }
      _put(key, out);
      return out;
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> getNewReleaseAlbums() async {
    final hit = _get('newalb');
    if (hit != null) return hit;

    final json = await _browse('FEmusic_new_releases_albums');
    if (json == null) return const [];

    final grids = <dynamic>[];
    _collect(json, 'gridRenderer', grids);
    final out = <Map<String, dynamic>>[];
    for (final grid in grids) {
      out.addAll(_playlistItems(grid['items']));
    }
    _put('newalb', out);
    return out;
  }

  // an albums songs live behind its canonical playlist
  Future<List<Map<String, dynamic>>> getAlbumSongs(String browseId) async {
    final key = 'alb_$browseId';
    final hit = _get(key);
    if (hit != null) return hit;

    final json = await _browse(browseId);
    if (json == null) return const [];

    final canonical = json['microformat']?['microformatDataRenderer']
        ?['urlCanonical'] as String?;
    final listId = canonical?.split('list=').last;
    if (listId == null || listId.isEmpty || listId == canonical) {
      return const [];
    }

    final songs = await getPlaylistSongs(listId);
    _put(key, songs);
    return songs;
  }

  String? _videoId(Map r) {
    final fromData = r['playlistItemData']?['videoId'];
    if (fromData is String) return fromData;
    final ov = <dynamic>[];
    _collect(r['overlay'], 'watchEndpoint', ov);
    if (ov.isNotEmpty) return ov.first['videoId'] as String?;
    return null;
  }

  int? _duration(Map r) {
    final fixed = r['fixedColumns'] as List?;
    if (fixed != null && fixed.isNotEmpty) {
      final t = _text(
          fixed.last['musicResponsiveListItemFixedColumnRenderer']?['text']);
      final d = _clock(t);
      if (d != null) return d;
    }
    final cols = r['flexColumns'] as List?;
    if (cols == null) return null;
    for (final c in cols) {
      final t = _text(c['musicResponsiveListItemFlexColumnRenderer']?['text']);
      if (t == null) continue;
      for (final p in t.split(' • ')) {
        final d = _clock(p.trim());
        if (d != null) return d;
      }
    }
    return null;
  }

  String? _text(dynamic node) {
    if (node == null) return null;
    final runs = node['runs'];
    if (runs is List && runs.isNotEmpty) {
      return runs.map((e) => e['text'] ?? '').join();
    }
    return node['simpleText'] as String?;
  }

  String? _viewsFromByline(String? byline) {
    if (byline == null) return null;
    for (final part in byline.split(' • ')) {
      final l = part.toLowerCase();
      if (l.contains('views') || l.contains('plays')) return part.trim();
    }
    return null;
  }

  String? _lastThumb(dynamic thumbs) {
    if (thumbs is List && thumbs.isNotEmpty) {
      return thumbs.last['url'] as String?;
    }
    return null;
  }

  int? _clock(String? c) {
    if (c == null) return null;
    final parts = c.split(':');
    if (parts.length < 2 || parts.length > 3) return null;
    var total = 0;
    for (final p in parts) {
      final n = int.tryParse(p.trim());
      if (n == null) return null;
      total = total * 60 + n;
    }
    return total;
  }

  static void _collect(dynamic node, String key, List out) {
    if (node is Map) {
      final v = node[key];
      if (v != null) out.add(v);
      for (final e in node.values) {
        _collect(e, key, out);
      }
    } else if (node is List) {
      for (final e in node) {
        _collect(e, key, out);
      }
    }
  }

  List<Map<String, dynamic>>? _get(String key) {
    final c = _cache[key];
    if (c != null && DateTime.now().difference(c.at) < _ttl) return c.value;
    return null;
  }

  void _put(String key, List<Map<String, dynamic>> value) {
    _cache[key] = _Cached(value);
  }
}

class _Cached {
  final List<Map<String, dynamic>> value;
  final DateTime at;
  _Cached(this.value) : at = DateTime.now();
}
