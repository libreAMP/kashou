import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_chrome_cast/flutter_chrome_cast.dart';

import '../models/track.dart';
import '../utils/platform.dart';
import '../utils/toast.dart';
import 'local_media_server.dart';

class CastService extends ChangeNotifier {
  CastService._();
  static final CastService instance = CastService._();

  GoogleCastSession? _session;
  bool _casting = false;
  Timer? _dropTimer;
  StreamSubscription? _sessionSub;
  StreamSubscription? _mediaStatusSub;
  StreamSubscription? _positionSub;

  Duration _castPosition = Duration.zero;
  Duration _castDuration = Duration.zero;
  bool _isCastPlaying = false;
  VoidCallback? onTrackEnded;

  GoogleCastSession? get session => _session;
  bool get isCasting => _casting;
  bool get isCastPlaying => _isCastPlaying;
  Duration get castPosition => _castPosition;
  Duration get castDuration => _castDuration;

  void initialize() {
    if (!isMobile) return;

    _sessionSub = GoogleCastSessionManager.instance.currentSessionStream
        .listen(onSession);
  }

  @visibleForTesting
  void onSession(GoogleCastSession? session) {
    final before = _session?.connectionState;
    _session = session;
    switch (session?.connectionState) {
      case GoogleCastConnectState.connected:
        _dropTimer?.cancel();
        if (_casting) return;
        _casting = true;
        _castPosition = Duration.zero;
        _attachMediaListeners();
        notifyListeners();
      case GoogleCastConnectState.connecting:
        return;
      case GoogleCastConnectState.disconnected
          when _casting && before != GoogleCastConnectState.disconnecting:
        _dropTimer?.cancel();
        _dropTimer = Timer(const Duration(seconds: 20), _ended);
      case GoogleCastConnectState.disconnecting:
        return;
      default:
        if (before == GoogleCastConnectState.connecting && !_casting) {
          showToast('Couldnt connect to that device');
        }
        _ended();
    }
  }

  void _ended() {
    _dropTimer?.cancel();
    if (!_casting) return;
    _casting = false;
    _isCastPlaying = false;
    _mediaStatusSub?.cancel();
    _positionSub?.cancel();
    LocalMediaServer.instance.stop();
    notifyListeners();
  }

  @override
  void dispose() {
    _sessionSub?.cancel();
    _mediaStatusSub?.cancel();
    _positionSub?.cancel();
    super.dispose();
  }

  void _attachMediaListeners() {
    _mediaStatusSub?.cancel();
    _mediaStatusSub =
        GoogleCastRemoteMediaClient.instance.mediaStatusStream.listen((status) {
      final isPlaying = status?.playerState == CastMediaPlayerState.playing ||
          status?.playerState == CastMediaPlayerState.loading ||
          status?.playerState == CastMediaPlayerState.buffering;
      final dur = status?.mediaInformation?.duration;
      if (dur != null && dur > Duration.zero) _castDuration = dur;
      if (status?.playerState == CastMediaPlayerState.idle &&
          status?.idleReason == GoogleCastMediaIdleReason.finished &&
          _isCastPlaying) {
        _isCastPlaying = false;
        onTrackEnded?.call();
      }
      if (status?.playerState == CastMediaPlayerState.idle &&
          status?.idleReason == GoogleCastMediaIdleReason.error &&
          _isCastPlaying) {
        showToast('The cast device couldnt play this');
      }
      if (_isCastPlaying != isPlaying) {
        _isCastPlaying = isPlaying;
        notifyListeners();
      }
    });

    _positionSub?.cancel();
    _positionSub =
        GoogleCastRemoteMediaClient.instance.playerPositionStream.listen((pos) {
      _castPosition = pos;
      notifyListeners();
    });
  }

  Future<void> togglePlayPause() async {
    if (!isCasting) return;
    try {
      if (_isCastPlaying) {
        await GoogleCastRemoteMediaClient.instance.pause();
        _isCastPlaying = false;
      } else {
        await GoogleCastRemoteMediaClient.instance.play();
        _isCastPlaying = true;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> play() async {
    if (!isCasting) return;
    try {
      await GoogleCastRemoteMediaClient.instance.play();
      _isCastPlaying = true;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> pause() async {
    if (!isCasting) return;
    try {
      await GoogleCastRemoteMediaClient.instance.pause();
      _isCastPlaying = false;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> seek(Duration position) async {
    if (!isCasting) return;
    try {
      await GoogleCastRemoteMediaClient.instance.seek(
        GoogleCastMediaSeekOption(position: position),
      );
      _castPosition = position;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> stop() async {
    if (!isCasting) return;
    try {
      await GoogleCastRemoteMediaClient.instance.stop();
    } catch (_) {}
  }

  Future<void> loadTrack(Track track,
      {Duration startPosition = Duration.zero}) async {
    if (!isCasting) return;
    if (track.isServer) return showToast('Server songs cant be cast yet');
    try {
      String streamUrl;
      final isRemote =
          track.path.startsWith('http://') || track.path.startsWith('https://');

      if (isRemote) {
        streamUrl = track.path;
      } else {
        final server = LocalMediaServer.instance;
        final baseUrl = await server.ensureStarted();
        final serverUrl =
            baseUrl != null ? server.buildStreamUrl(track.path) : null;
        if (serverUrl == null) {
          return showToast('Connect to wifi to cast this song');
        }
        streamUrl = serverUrl;
      }

      final contentType = _inferTrackMimeType(track.path) ?? 'audio/mpeg';
      final thumb = track.thumbnailUrl;
      final metadata = GoogleCastGenericMediaMetadata(
        title: track.title,
        subtitle: track.artist,
        images: [
          if (thumb != null && thumb.startsWith('http'))
            GoogleCastImage(url: Uri.parse(thumb)),
        ],
      );

      await GoogleCastRemoteMediaClient.instance.loadMedia(
        GoogleCastMediaInformationIOS(
          contentId: streamUrl,
          streamType: CastMediaStreamType.buffered,
          contentUrl: Uri.parse(streamUrl),
          contentType: contentType,
          metadata: metadata,
          duration: track.duration > Duration.zero ? track.duration : null,
        ),
        autoPlay: true,
        playPosition: startPosition,
        playbackRate: 1.0,
      );

      _isCastPlaying = true;
      _castPosition = startPosition;
      _castDuration = track.duration;
      notifyListeners();
    } catch (_) {
      showToast('Couldnt cast ${track.title}');
    }
  }

  Future<void> endSession() async {
    if (!isCasting) return;
    _mediaStatusSub?.cancel();
    _positionSub?.cancel();
    try {
      await GoogleCastSessionManager.instance.endSessionAndStopCasting();
    } catch (_) {}
    _ended();
  }

  String? _inferTrackMimeType(String path) {
    final mime = Uri.tryParse(path)?.queryParameters['mime'];
    if (mime != null && mime.startsWith('audio/')) return mime;
    final lower = path.toLowerCase();
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.m4a') || lower.endsWith('.aac')) return 'audio/mp4';
    if (lower.endsWith('.flac')) return 'audio/flac';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.opus') || lower.endsWith('.webm')) return 'audio/webm';
    return null;
  }
}
