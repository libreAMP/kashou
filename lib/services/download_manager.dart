import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audiotags/audiotags.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import '../services/download_store.dart';
import '../services/ytdl_service.dart';
import '../utils/toast.dart';

class DownloadJob {
  DownloadJob({
    required this.track,
    this.thumbUrl,
    this.progress = 0,
    this.status = 'queued',
    this.artFailed = false,
    this.error,
  });

  Track track;
  final String? thumbUrl;
  String get id => track.sourceUrl ?? track.path;
  double progress;
  String status;
  bool artFailed;
  String? error;

  Map<String, dynamic> toJson() => {
        'id': track.id,
        'title': track.title,
        'artist': track.artist,
        'album': track.album,
        'path': track.path,
        'duration': track.duration.inMilliseconds,
        'sourceUrl': track.sourceUrl,
        'artistId': track.artistId,
        'thumbnailUrl': track.thumbnailUrl,
        'thumbUrl': thumbUrl,
        'progress': progress,
        'status': status,
        'artFailed': artFailed,
        'error': error,
      };

  factory DownloadJob.fromJson(Map<String, dynamic> json) {
    return DownloadJob(
      track: Track(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? 'Unknown',
        artist: json['artist'] as String? ?? 'Unknown',
        album: json['album'] as String? ?? '',
        path: json['path'] as String? ?? '',
        duration: Duration(milliseconds: json['duration'] as int? ?? 0),
        sourceUrl: json['sourceUrl'] as String?,
        artistId: json['artistId'] as String?,
        thumbnailUrl: json['thumbnailUrl'] as String?,
      ),
      thumbUrl: json['thumbUrl'] as String?,
      progress: (json['progress'] as num?)?.toDouble() ?? 0,
      status: json['status'] as String? ?? 'done',
      artFailed: json['artFailed'] as bool? ?? false,
      error: json['error'] as String?,
    );
  }
}

class DownloadManager extends ChangeNotifier {
  DownloadManager._() {
    _init();
  }
  static final DownloadManager instance = DownloadManager._();

  static const _storageKey = 'download_jobs';
  final List<DownloadJob> jobs = [];
  static const int _maxConcurrent = 2;
  int _activeCount = 0;

  Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null) {
        final list = jsonDecode(raw) as List<dynamic>;
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            final job = DownloadJob.fromJson(item);
            if (job.status == 'downloading' || job.status == 'queued') {
              job.status = 'failed';
            }
            if (job.status == 'done' &&
                job.track.path.isNotEmpty &&
                !File(job.track.path).existsSync()) {
              continue;
            }
            if (!jobs.any((j) => j.id == job.id)) {
              jobs.add(job);
            }
          }
        }
      }

      final diskTracks = await DownloadStore.tracks();
      for (final t in diskTracks) {
        final id = t.sourceUrl ?? t.path;
        final exists = jobs.any((j) =>
            j.id == id || (j.track.path.isNotEmpty && j.track.path == t.path));
        if (!exists) {
          jobs.add(DownloadJob(
            track: t,
            status: 'done',
            progress: 1.0,
          ));
        }
      }

      notifyListeners();
    } catch (_) {}
  }

  Future<void> refresh() async {
    try {
      final diskTracks = await DownloadStore.tracks();
      var changed = false;
      for (final t in diskTracks) {
        final id = t.sourceUrl ?? t.path;
        final exists = jobs.any((j) =>
            j.id == id || (j.track.path.isNotEmpty && j.track.path == t.path));
        if (!exists) {
          jobs.add(DownloadJob(
            track: t,
            status: 'done',
            progress: 1.0,
          ));
          changed = true;
        }
      }
      if (changed) {
        notifyListeners();
        _save();
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = jobs.map((j) => j.toJson()).toList();
      await prefs.setString(_storageKey, jsonEncode(data));
    } catch (_) {}
  }

  String? localPathFor(Track track) {
    String? vid(String? url) =>
        url == null ? null : Uri.tryParse(url)?.queryParameters['v'];
    final id = vid(track.sourceUrl ?? track.path);
    if (id == null) return null;
    for (final j in jobs) {
      if (j.status == 'done' &&
          vid(j.id) == id &&
          File(j.track.path).existsSync()) {
        return j.track.path;
      }
    }
    return null;
  }

  bool enqueue(Track track, {String? thumbUrl}) {
    final id = track.sourceUrl ?? track.path;
    if (jobs.any((j) => j.id == id && j.status != 'failed')) return false;
    jobs.removeWhere((j) => j.id == id);
    jobs.insert(0, DownloadJob(track: track, thumbUrl: thumbUrl));
    notifyListeners();
    _save();
    _pump();
    return true;
  }

  void retry(DownloadJob job) {
    job.status = 'queued';
    job.progress = 0;
    job.error = null;
    notifyListeners();
    _save();
    _pump();
  }

  void remove(DownloadJob job) {
    if (job.status == 'downloading') job.status = 'canceled';
    jobs.remove(job);
    if (job.status == 'done') {
      try {
        final f = File(job.track.path);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    notifyListeners();
    _save();
  }

  void _pump() {
    while (_activeCount < _maxConcurrent) {
      DownloadJob? next;
      for (final j in jobs.reversed) {
        if (j.status == 'queued') {
          next = j;
          break;
        }
      }
      if (next == null) break;
      _activeCount++;
      final job = next;
      job.status = 'downloading';
      notifyListeners();
      _run(job).then((_) {
        if (!jobs.contains(job)) {
          File(job.track.path).delete().ignore();
          return;
        }
        job.status = 'done';
        job.progress = 1.0;
        showToast(job.artFailed
            ? 'Audio saved, album art extraction failed'
            : 'Saved ${job.track.title}');
        _save();
      }).catchError((e, st) {
        debugPrint('[Download] job failed for ${job.track.title}: $e\n$st');
        if (!jobs.contains(job)) return;
        job.status = 'failed';
        job.error = _reason(e);
        showToast('Download failed: ${job.track.title}');
        _save();
      }).whenComplete(() {
        _activeCount--;
        notifyListeners();
        _pump();
      });
    }
  }

  static String? _reason(Object e) {
    if (e is! FileSystemException) return null;
    return e.osError?.errorCode == 28 ? 'storage full' : 'cannot save file';
  }

  Future<void> _run(DownloadJob job, {bool fresh = false}) async {
    const ytdlService = YtdlWrapperService();
    final track = job.track;
    final uri = Uri.tryParse(track.sourceUrl ?? track.path);
    final vid = uri?.queryParameters['v'] ??
        (uri != null &&
                uri.host.contains('youtu.be') &&
                uri.pathSegments.isNotEmpty
            ? uri.pathSegments.first
            : null);
    if (vid == null) throw Exception('Not a youtube track');

    final stream = await YtdlWrapperService.resolveAudioStream(
        'https://www.youtube.com/watch?v=$vid',
        forceRefresh: fresh);
    if (stream == null) throw Exception('No audio streams');
    final title = stream.title ?? track.title;
    final webm =
        Uri.tryParse(stream.url)?.queryParameters['mime']?.contains('webm') ??
            false;

    String safe(String s, int max) {
      final out = s.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_').trim();
      final kept = StringBuffer();
      var bytes = 0;
      for (final r in out.runes) {
        final c = String.fromCharCode(r);
        bytes += utf8.encode(c).length;
        if (bytes > max) break;
        kept.write(c);
      }
      return kept.toString().trim();
    }

    final ext = webm ? '.webm' : '.m4a';
    final stem = '${safe(title, 140)} - ${safe(track.artist, 80)}';
    final downloadDir = await DownloadStore.writableDir();
    var filePath = '${downloadDir.path}/$stem$ext';
    if (await File(filePath).exists()) {
      filePath = '${downloadDir.path}/$stem ($vid)$ext';
    }
    final part = File('$filePath.part');
    try {
      if (stream.url.contains('.m3u8')) {
        await _hls(stream.url, part, job);
      } else {
        await _direct(stream.url, part, job);
      }
      await part.rename(filePath);
    } catch (e) {
      if (await part.exists()) await part.delete();
      if (fresh || job.status != 'downloading' || _reason(e) != null) rethrow;
      return _run(job, fresh: true);
    }

    await DownloadStore.rememberArt(filePath, vid);

    Uint8List? art;
    try {
      art = track.albumArt ??
          await ytdlService
              .fetchVideoArt(vid, preferred: job.thumbUrl)
              .timeout(const Duration(seconds: 15));
    } catch (_) {}
    job.artFailed = art == null;
    job.track = job.track.copyWith(
      path: filePath,
      albumArt: art,
    );

    if (!webm) {
      // tags so the file stands on its own offline
      try {
        await AudioTags.write(
          filePath,
          Tag(
            title: title,
            trackArtist: track.artist,
            album: track.album.isEmpty ? null : track.album,
            pictures: [
              if (art != null)
                Picture(
                  bytes: art,
                  mimeType: MimeType.jpeg,
                  pictureType: PictureType.coverFront,
                ),
            ],
          ),
        ).timeout(const Duration(seconds: 15));
      } catch (e) {
        debugPrint('[Download] tagging failed: $e');
      }
    }
  }

  Future<void> _hls(
      String playlistUrl, File outputFile, DownloadJob job) async {
    final client = http.Client();
    try {
      final playlistResponse = await client.get(Uri.parse(playlistUrl));
      if (playlistResponse.statusCode != 200) {
        throw Exception('Failed to download playlist');
      }

      final segmentUrls = <String>[];
      for (final line in playlistResponse.body.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.isNotEmpty &&
            !trimmed.startsWith('#') &&
            (trimmed.endsWith('.ts') ||
                trimmed.endsWith('.aac') ||
                trimmed.endsWith('.mp4'))) {
          segmentUrls.add(trimmed.startsWith('http')
              ? trimmed
              : Uri.parse(playlistUrl).resolve(trimmed).toString());
        }
      }
      if (segmentUrls.isEmpty) {
        throw Exception('No segments in playlist');
      }

      final out = await outputFile.open(mode: FileMode.write);
      var done = 0;
      try {
        for (final segmentUrl in segmentUrls) {
          if (job.status != 'downloading') throw Exception('canceled');
          final segment = await client.get(Uri.parse(segmentUrl));
          if (segment.statusCode != 200) {
            throw Exception('segment HTTP ${segment.statusCode}');
          }
          await out.writeFrom(segment.bodyBytes);
          done++;
          job.progress = (done / segmentUrls.length).clamp(0.0, 1.0);
          notifyListeners();
        }
      } finally {
        await out.close();
      }
    } finally {
      client.close();
    }
  }

  static const _chunk = 4 << 20;

  Future<void> _direct(String fileUrl, File outputFile, DownloadJob job) async {
    final out = await outputFile.open(mode: FileMode.write);
    final client = http.Client();
    var at = 0;
    int? total;
    var fails = 0;
    try {
      while (total == null || at < total) {
        final from = at;
        try {
          final request = http.Request('GET', Uri.parse(fileUrl));
          request.headers['User-Agent'] = 'Mozilla/5.0';
          request.headers['Range'] = 'bytes=$at-${at + _chunk - 1}';
          final response =
              await client.send(request).timeout(const Duration(seconds: 20));
          if (response.statusCode != 206) {
            throw HttpException('HTTP ${response.statusCode}');
          }
          total = int.parse(response.headers['content-range']!.split('/').last);
          await for (final bytes
              in response.stream.timeout(const Duration(seconds: 20))) {
            if (job.status != 'downloading') throw Exception('canceled');
            await out.writeFrom(bytes);
            at += bytes.length;
            final p = (at / total).clamp(0.0, 1.0);
            if ((p * 100).floor() == (job.progress * 100).floor()) continue;
            job.progress = p;
            notifyListeners();
          }
          if (at == from) throw const HttpException('empty response');
          fails = 0;
        } on Exception catch (e) {
          if (job.status != 'downloading' ||
              e is FileSystemException ||
              e is HttpException && at == 0 ||
              ++fails > 3) {
            rethrow;
          }
          await Future.delayed(Duration(seconds: fails));
        }
      }
    } finally {
      client.close();
      await out.close();
    }
  }
}
