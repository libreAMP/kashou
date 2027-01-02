import 'dart:convert';
import 'dart:typed_data';

String khz(int rate) =>
    '${(rate / 1000).toStringAsFixed(rate % 1000 == 0 ? 0 : 1)} kHz';

String clock(Duration duration) {
  String twoDigits(int n) => n.toString().padLeft(2, '0');
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60);

  if (hours > 0) {
    return '$hours:${twoDigits(minutes)}:${twoDigits(seconds)}';
  }
  return '$minutes:${twoDigits(seconds)}';
}

class Track {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String path;
  final Duration duration;
  final Uint8List? albumArt;
  final String? thumbnailUrl;
  final int? trackNumber;
  final int? year;
  final String? genre;
  final int? bitrate;
  final int? sampleRate;
  final int? bitDepth;
  final String? codec;
  final String? sourceUrl;
  final String? artistId;
  final double? loudnessDb;
  final String? views;

  // streams keep a cdn url in path while downloads stay local files
  bool get isOnline => path.startsWith('http') || isServer;
  bool get isServer => path.startsWith('subsonic:');
  String get source => !isOnline
      ? 'Local'
      : isServer
          ? 'Server'
          : 'YouTube';

  String? get quality {
    final rate = sampleRate ?? 0;
    if (rate == 0) return null;
    return [
      if (codec != null) codec,
      if (bitDepth != null) '$bitDepth-bit',
      khz(rate),
    ].join(' ');
  }

  String? get losslessTag {
    if (codec != 'FLAC') return null;
    final rate = sampleRate ?? 0;
    if ((bitDepth ?? 16) <= 16 && rate <= 48000) return codec;
    final khz = (rate / 1000).toStringAsFixed(rate % 1000 == 0 ? 0 : 1);
    return 'FLAC ${bitDepth ?? 16}/$khz';
  }

  String? get videoId {
    final uri = Uri.tryParse(sourceUrl ?? path);
    if (uri == null) return null;
    if (uri.host.contains('youtu.be')) {
      return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
    }
    return uri.queryParameters['v'];
  }

  String? get artUrl => isServer || videoId == null
      ? thumbnailUrl
      : 'https://i.ytimg.com/vi/$videoId/mqdefault.jpg';

  Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.path,
    required this.duration,
    this.albumArt,
    this.thumbnailUrl,
    this.trackNumber,
    this.year,
    this.genre,
    this.bitrate,
    this.sampleRate,
    this.bitDepth,
    this.codec,
    this.sourceUrl,
    this.artistId,
    this.loudnessDb,
    this.views,
  });

  factory Track.fromVideo(Map<String, dynamic> video) {
    final id = video['id']?.toString() ?? '';
    final url =
        video['url'] as String? ?? 'https://www.youtube.com/watch?v=$id';
    return Track(
      id: id,
      title: video['title'] as String? ?? 'Unknown',
      artist: video['channel'] as String? ?? 'Unknown',
      album: '',
      path: url,
      sourceUrl: url,
      duration: Duration(seconds: video['duration'] as int? ?? 0),
      artistId: video['artistId'] as String?,
      views: video['views'] as String?,
      thumbnailUrl: video['thumbnail'] as String?,
    );
  }

  Track copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    String? path,
    Duration? duration,
    Uint8List? albumArt,
    String? thumbnailUrl,
    int? trackNumber,
    int? year,
    String? genre,
    int? bitrate,
    int? sampleRate,
    int? bitDepth,
    String? codec,
    String? sourceUrl,
    String? artistId,
    double? loudnessDb,
    String? views,
  }) {
    return Track(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      path: path ?? this.path,
      duration: duration ?? this.duration,
      albumArt: albumArt ?? this.albumArt,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      trackNumber: trackNumber ?? this.trackNumber,
      year: year ?? this.year,
      genre: genre ?? this.genre,
      bitrate: bitrate ?? this.bitrate,
      sampleRate: sampleRate ?? this.sampleRate,
      bitDepth: bitDepth ?? this.bitDepth,
      codec: codec ?? this.codec,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      artistId: artistId ?? this.artistId,
      loudnessDb: loudnessDb ?? this.loudnessDb,
      views: views ?? this.views,
    );
  }

  factory Track.fromMap(Map<String, dynamic> map) {
    return Track(
      id: map['id'] as String,
      title: map['title'] as String,
      artist: map['artist'] as String,
      album: map['album'] as String,
      path: map['path'] as String,
      duration: Duration(milliseconds: map['duration'] as int),
      albumArt: switch (map['albumArt']) {
        Uint8List b => b,
        String s => base64Decode(s),
        List l => Uint8List.fromList(l.cast<int>()),
        _ => null,
      },
      thumbnailUrl: map['thumbnailUrl'] as String?,
      trackNumber: map['trackNumber'] as int?,
      year: map['year'] as int?,
      genre: map['genre'] as String?,
      bitrate: map['bitrate'] as int?,
      sampleRate: map['sampleRate'] as int?,
      bitDepth: map['bitDepth'] as int?,
      codec: map['codec'] as String?,
      sourceUrl: map['sourceUrl'] as String?,
      artistId: map['artistId'] as String?,
      loudnessDb: (map['loudnessDb'] as num?)?.toDouble(),
      views: map['views'] as String?,
    );
  }

  Map<String, dynamic> toMap({bool art = true}) {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'path': path,
      'duration': duration.inMilliseconds,
      if (art) 'albumArt': albumArt == null ? null : base64Encode(albumArt!),
      'thumbnailUrl': thumbnailUrl,
      'trackNumber': trackNumber,
      'year': year,
      'genre': genre,
      'bitrate': bitrate,
      'sampleRate': sampleRate,
      'bitDepth': bitDepth,
      'codec': codec,
      'sourceUrl': sourceUrl,
      'artistId': artistId,
      'loudnessDb': loudnessDb,
      'views': views,
    };
  }
}
