import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_session/audio_session.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../models/track.dart';
import '../services/audio_service.dart' as audio_svc;
import '../services/ytdl_service.dart';
import '../providers/settings_provider.dart';
import '../providers/recommendation_provider.dart';
import '../providers/library_provider.dart';
import '../services/cast_service.dart';
import '../services/download_manager.dart';
import '../services/custom_equalizer.dart';
import '../services/skip_segments.dart';
import '../models/stream_history_entry.dart';
import '../utils/toast.dart';

enum RepeatMode { off, all, one }

enum ShuffleMode { off, songs, categories }

class AudioProvider extends ChangeNotifier {
  AudioPlayer? _audioPlayer;
  audio_svc.AudioPlayerHandler? _audioHandler;
  SettingsProvider? _settingsProvider;
  RecommendationProvider? _recProvider;
  List<AudioSource>? _playlistSources;
  List<String> _gaplessIds = [];
  bool _mirroring = false;
  bool _mirrorAgain = false;
  List<Track>? _unshuffled;

  final List<StreamSubscription> _playerSubs = [];
  // re-subscribed on each gapless setup
  StreamSubscription<int?>? _gaplessIndexSub;

  AudioPlayer get audioPlayer {
    if (_audioPlayer == null) {
      _initializeAudioService();
    }
    return _audioPlayer!;
  }

  Track? _currentTrack;
  Track? _pendingTrack;
  int _playSeq = 0;
  Track? _lastCommittedTrack;
  List<Track>? _queueBeforePending;
  int? _indexBeforePending;
  List<Track> _queue = [];
  int _currentIndex = 0;
  bool _pendingShouldUseExistingSource = false;

  bool _isPlaying = false;
  final positionTick = ValueNotifier(Duration.zero);
  bool _pausedByInterruption = false;
  Duration _position = Duration.zero;
  Duration _bufferedPosition = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isLoadingTrack = false;
  bool _isAutoAdvancing = false;

  RepeatMode _repeatMode = RepeatMode.off;
  ShuffleMode _shuffleMode = ShuffleMode.off;

  static const int _maxRecentTracks = 20;
  static const int _maxStreamHistory = 50;
  List<String> _recentTrackIds = [];
  List<Map<String, dynamic>> _streamHistory = [];
  static const String _streamHistoryKey = 'stream_history_v1';

  List<int> _bandFreqs = [60, 230, 910, 3600, 14000];
  List<double> _equalizerBands = List.filled(5, 0.0);
  bool _equalizerEnabled = false;
  String? _activePreset;

  double _bassBoost = 0.0;
  double _trebleBoost = 0.0;
  double _tempoControl = 1.0;
  double _masterVolume = 1.0;

  bool _isRemotePath(String path) =>
      path.startsWith('http://') || path.startsWith('https://');

  bool _isHlsStream(String path) =>
      path.contains('.m3u8') || path.contains('playlist.m3u8');

  String? _extractVideoId(String url) {
    if (url.contains('googlevideo')) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final v = uri.queryParameters['v'];
    if (v != null) return v;
    if (uri.host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
      return uri.pathSegments.first;
    }
    return null;
  }

  Track? get currentTrack => _pendingTrack ?? _currentTrack;
  List<Track> get queue => _queue;
  int get currentIndex => _currentIndex;
  bool get isPlaying => CastService.instance.isCasting
      ? CastService.instance.isCastPlaying
      : _isPlaying;
  Duration get position => CastService.instance.isCasting
      ? CastService.instance.castPosition
      : _position;
  Duration get smoothPosition =>
      CastService.instance.isCasting ? position : audioPlayer.position;
  Duration get bufferedPosition => _bufferedPosition;
  Duration get duration => _duration;
  bool get isLoadingTrack => _isLoadingTrack;
  RepeatMode get repeatMode => _repeatMode;
  ShuffleMode get shuffleMode => _shuffleMode;
  List<double> get equalizerBands => _equalizerBands;
  List<int> get bandFreqs => _bandFreqs;
  bool get equalizerSupported => Platform.isAndroid;
  bool get equalizerEnabled => _equalizerEnabled;
  String? get activePreset => _activePreset;

  int addTracksToQueue(List<Track> tracks) {
    final fresh = [
      for (final t in tracks)
        if (!_queue.any((q) => q.id == t.id)) t
    ];
    if (fresh.isEmpty) return 0;
    _queue.addAll(fresh);
    _unshuffled?.addAll(fresh);

    debugPrint(
        '[Audio] Added ${tracks.length} tracks to queue. Queue size: ${_queue.length}');
    notifyListeners();
    _queueEdited();
    return fresh.length;
  }

  void playTrackNext(Track track) {
    final existingIndex = _queue.indexWhere((t) => t.id == track.id);
    if (existingIndex != -1) {
      if (existingIndex == _currentIndex) return;
      _queue.removeAt(existingIndex);
      if (existingIndex < _currentIndex) {
        _currentIndex--;
      }
    }
    final targetIndex = (_queue.isEmpty || _currentIndex < 0)
        ? 0
        : (_currentIndex + 1).clamp(0, _queue.length);
    _queue.insert(targetIndex, track);
    debugPrint(
        '[Audio] Inserted track next at $targetIndex. Queue size: ${_queue.length}');
    notifyListeners();
    _queueEdited();
    _prefetchNext();
  }

  void clearQueueAfterCurrent() {
    if (_queue.isEmpty || _currentIndex < 0) return;

    final current = _queue[_currentIndex];
    _queue = [current];
    _currentIndex = 0;
    _unshuffled = null;
    debugPrint('[Audio] Cleared queue after current track');
    notifyListeners();
    _queueEdited();
  }

  void removeQueueItem(int index) {
    if (index < 0 || index >= _queue.length || index == _currentIndex) return;
    final removed = _queue.removeAt(index);
    _unshuffled?.removeWhere((t) => t.id == removed.id);
    if (index < _currentIndex) _currentIndex--;
    notifyListeners();
    _queueEdited();
  }

  double get bassBoost => _bassBoost;
  double get trebleBoost => _trebleBoost;
  double get tempoControl => _tempoControl;
  double get masterVolume => _masterVolume;
  List<Map<String, dynamic>> get streamHistory =>
      List.unmodifiable(_streamHistory);
  List<StreamHistoryEntry>? _historyEntries;
  List<StreamHistoryEntry> get streamHistoryEntries =>
      _historyEntries ??= _streamHistory
          .map(StreamHistoryEntry.fromPersistedMap)
          .toList(growable: false);
  List<StreamHistoryEntry> get youtubeStreamHistoryEntries =>
      streamHistoryEntries
          .where((entry) => entry.isYouTube)
          .toList(growable: false);

  AudioProvider(
      {SettingsProvider? settingsProvider,
      AudioPlayer? player,
      bool? lineUpStreams})
      : _lineUpStreams = lineUpStreams ?? Platform.isAndroid {
    _settingsProvider = settingsProvider;
    if (player != null) {
      _audioPlayer = player;
      _initializePlayer();
    } else {
      _initializeAudioService();
    }
    _loadRecentTracks();
    _loadStreamHistory();
    _eqLoaded = _loadEqSettings();
  }

  static const _eqKey = 'eq_settings_v1';
  late final Future<void> _eqLoaded;

  Future<void> _loadEqSettings() async {
    final raw = (await SharedPreferences.getInstance()).getString(_eqKey);
    if (raw == null) return;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      _equalizerEnabled = m['on'] as bool? ?? false;
      _equalizerBands = [
        for (final v in m['bands'] as List? ?? []) (v as num).toDouble()
      ];
      _bandFreqs = [
        for (final f in m['freqs'] as List? ?? _bandFreqs) f as int
      ];
      if (_equalizerBands.length != _bandFreqs.length) {
        _equalizerBands = List.filled(_bandFreqs.length, 0.0);
      }
      _activePreset = m['preset'] as String?;
      _bassBoost = (m['bass'] as num?)?.toDouble() ?? 0.0;
      _trebleBoost = (m['surround'] as num?)?.toDouble() ?? 0.0;
      notifyListeners();
    } catch (_) {}
  }

  Timer? _eqSaveDebounce;

  void _saveEqSettings() {
    _eqSaveDebounce?.cancel();
    _eqSaveDebounce = Timer(const Duration(milliseconds: 500), () async {
      (await SharedPreferences.getInstance()).setString(
          _eqKey,
          jsonEncode({
            'on': _equalizerEnabled,
            'bands': _equalizerBands,
            'freqs': _bandFreqs,
            'preset': _activePreset,
            'bass': _bassBoost,
            'surround': _trebleBoost,
          }));
    });
  }

  Future<void> _syncDeviceBands() async {
    try {
      final freqs = [
        for (final f in await CustomEqualizer.getCenterBandFreqs()) f ~/ 1000
      ];
      if (freqs.isEmpty) return;
      if (freqs.length != _equalizerBands.length) {
        _equalizerBands = List.filled(freqs.length, 0.0);
      }
      _bandFreqs = freqs;
      notifyListeners();
    } catch (_) {}
  }

  void updateRecommendationProvider(RecommendationProvider rec) {
    _recProvider = rec;
  }

  void updateSettings(SettingsProvider settings) {
    _settingsProvider = settings;
    _applySkipSilence();
    if (_currentTrack != null) _lineUpNext();
  }

  void _applySkipSilence() {
    if (!Platform.isAndroid) return;
    _audioPlayer
        ?.setSkipSilenceEnabled(_settingsProvider?.skipSilence ?? false)
        .ignore();
  }

  static const _sessionKey = 'last_session';
  static const _sessionAtKey = 'last_session_at';
  Timer? _sessionDebounce;
  Duration? _restoredAt;

  void _queueEdited() {
    _saveSession();
    _mirrorQueue().whenComplete(() {
      _lineUpNext();
      _prefetchNext();
    });
  }

  void _saveSession() {
    _sessionDebounce?.cancel();
    _sessionDebounce = Timer(const Duration(seconds: 1), () async {
      final prefs = await SharedPreferences.getInstance();
      if (_queue.isEmpty) {
        await prefs.remove(_sessionKey);
        return;
      }
      await prefs.setString(
          _sessionKey,
          jsonEncode({
            'index': _currentIndex,
            'queue': [for (final t in _queue) t.toMap()..remove('albumArt')],
          }));
      await _saveSessionPosition();
    });
  }

  Future<void> _saveSessionPosition() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_sessionAtKey, position.inSeconds);
  }

  Future<void> restoreSession(List<Track> library) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null || currentTrack != null) return;
    try {
      final saved = jsonDecode(raw) as Map<String, dynamic>;
      final byId = {for (final t in library) t.id: t};
      final all = [
        for (final m in saved['queue'] as List)
          Track.fromMap(Map<String, dynamic>.from(m as Map))
      ];
      final playing = all[saved['index'] as int].id;
      _queue = [
        for (final t in all)
          if (_isRemotePath(t.path) || File(t.path).existsSync())
            byId[t.id] ?? t
      ];
      _currentIndex = _queue.indexWhere((t) => t.id == playing);
      if (_currentIndex == -1) {
        _queue = [];
        _currentIndex = 0;
        return;
      }
      _currentTrack = _queue[_currentIndex];
      _lastCommittedTrack = _currentTrack;
      _duration = _currentTrack!.duration;
      _position = Duration(seconds: prefs.getInt(_sessionAtKey) ?? 0);
      _restoredAt = _position;
      positionTick.value = _position;
      notifyListeners();
      _hydrateArt(_currentTrack!);
    } catch (e) {
      debugPrint('[Audio] session restore failed: $e');
    }
  }

  Timer? _sleepTimer;
  DateTime? _sleepAt;
  bool _sleepAfterTrack = false;
  bool _slept = false;

  DateTime? get sleepAt => _sleepAt;
  bool get sleepAfterTrack => _sleepAfterTrack;

  void sleepIn(Duration wait) {
    cancelSleep();
    _sleepAt = DateTime.now().add(wait);
    _sleepTimer = Timer(wait, _fallAsleep);
    notifyListeners();
  }

  void sleepWhenTrackEnds() {
    cancelSleep();
    _sleepAfterTrack = true;
    _applyLoopMode();
    _lineUpNext();
    notifyListeners();
  }

  void cancelSleep() {
    _sleepTimer?.cancel();
    _sleepAt = null;
    if (_sleepAfterTrack) {
      _sleepAfterTrack = false;
      _applyLoopMode();
      _lineUpNext();
    }
    notifyListeners();
  }

  Future<void> _fallAsleep() async {
    cancelSleep();
    if (CastService.instance.isCasting) return CastService.instance.pause();
    final volume = audioPlayer.volume;
    for (var i = 9; i > 0 && audioPlayer.playing; i--) {
      await audioPlayer.setVolume(volume * i / 10);
      await Future.delayed(const Duration(milliseconds: 400));
    }
    await audioPlayer.pause();
    await audioPlayer.setVolume(volume);
  }

  void _storePendingSnapshot() {
    _queueBeforePending = List<Track>.from(_queue);
    _indexBeforePending = _queue.isNotEmpty ? _currentIndex : null;
    _lastCommittedTrack ??= _currentTrack;
  }

  void _clearPendingSnapshot() {
    _queueBeforePending = null;
    _indexBeforePending = null;
    _pendingShouldUseExistingSource = false;
  }

  void _restorePendingSnapshot() {
    if (_queueBeforePending != null && _queueBeforePending!.isNotEmpty) {
      _queue = List<Track>.from(_queueBeforePending!);
      final restoredIndex =
          (_indexBeforePending ?? 0).clamp(0, _queue.length - 1);
      _currentIndex = restoredIndex;
      _currentTrack = _queue[_currentIndex];
    }
    _clearPendingSnapshot();
  }

  void cancelPendingTrack([String? forTrackId]) {
    if (_pendingTrack == null) return;
    if (forTrackId != null && _pendingTrack!.id != forTrackId) return;
    _isLoadingTrack = false;
    _restorePendingSnapshot();
    _pendingTrack = null;
    _pendingShouldUseExistingSource = false;
    _currentTrack ??= _lastCommittedTrack;
    notifyListeners();
  }

  Future<void> prepareTrackLoad(Track track, {List<Track>? playlist}) async {
    final wasPlaying = preparePendingTrack(track, playlist: playlist);

    if (_pendingShouldUseExistingSource) {
      return;
    }

    if (wasPlaying || audioPlayer.playing) {
      try {
        await audioPlayer.pause();
      } catch (_) {}
    }

    try {
      await audioPlayer.stop();
    } catch (_) {}

    _position = Duration.zero;
    _bufferedPosition = Duration.zero;
    _duration = Duration.zero;
    _isPlaying = false;
    _isLoadingTrack = true;
    notifyListeners();
  }

  void updateTrackMetadata(Track track) {
    bool updated = false;
    if (_currentTrack != null && _currentTrack!.id == track.id) {
      _currentTrack = track;
      updated = true;
    }
    if (_pendingTrack != null && _pendingTrack!.id == track.id) {
      _pendingTrack = track;
      updated = true;
    }
    final queueIndex = _queue.indexWhere((t) => t.id == track.id);
    if (queueIndex != -1) {
      _queue[queueIndex] = track;
      updated = true;
    }
    if (updated) {
      _lastCommittedTrack = track;
      if (_currentTrack?.id == track.id) {
        _audioHandler?.setTrackMediaItem(track);
      }
      notifyListeners();
    }
  }

  Future<void> _loadRecentTracks() async {
    final prefs = await SharedPreferences.getInstance();
    final storedRecent = prefs.getStringList('recent_tracks') ?? [];
    _recentTrackIds = storedRecent;
    notifyListeners();
  }

  Future<void> _loadStreamHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_streamHistoryKey);
    if (stored != null) {
      final data = jsonDecode(stored) as List<dynamic>;
      _streamHistory =
          data.map((item) => Map<String, dynamic>.from(item as Map)).toList();
      _historyEntries = null;
      notifyListeners();
    }
  }

  Future<void> _saveRecentTracks() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('recent_tracks', _recentTrackIds);
  }

  Future<void> _saveStreamHistory() async {
    _historyEntries = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_streamHistoryKey, jsonEncode(_streamHistory));
  }

  Future<void> clearStreamHistory() async {
    _streamHistory.clear();
    await _saveStreamHistory();
    notifyListeners();
  }

  Future<void> removeFromStreamHistory(String sourceUrl) async {
    _streamHistory.removeWhere((item) => item['sourceUrl'] == sourceUrl);
    await _saveStreamHistory();
    notifyListeners();
  }

  void _addToRecentTracks(String trackId) {
    _recentTrackIds.remove(trackId);
    _recentTrackIds.insert(0, trackId);
    if (_recentTrackIds.length > _maxRecentTracks) {
      _recentTrackIds = _recentTrackIds.sublist(0, _maxRecentTracks);
    }
    _saveRecentTracks();
    notifyListeners();
  }

  void _addToStreamHistory(Track track) {
    final sourceUrl = track.sourceUrl ?? track.path;
    if (sourceUrl.isEmpty || !_isRemotePath(sourceUrl)) return;

    final entry = StreamHistoryEntry(
      track: track,
      timestamp: DateTime.now(),
      isYouTube: sourceUrl.contains('youtu'),
    );

    _streamHistory.removeWhere((item) => item['sourceUrl'] == sourceUrl);
    _streamHistory.insert(0, entry.toPersistedMap());
    if (_streamHistory.length > _maxStreamHistory) {
      _streamHistory = _streamHistory.sublist(0, _maxStreamHistory);
    }
    _saveStreamHistory();
    notifyListeners();
  }

  List<Track> getRecentlyPlayedTracks(LibraryProvider library) {
    final byId = {for (final t in library.allTracks) t.id: t};
    return [
      for (final id in _recentTrackIds)
        if (byId[id] case final t?) t
    ];
  }

  Future<void> _initializeAudioService() async {
    if (_audioPlayer != null) return;

    await audio_svc.AudioPlayerService.initialize();

    final handler = audio_svc.AudioPlayerService.audioHandler;
    if (handler is audio_svc.AudioPlayerHandler) {
      _audioHandler = handler;
      _audioPlayer = handler.player;

      handler.onSkipNext = skipNext;
      handler.onSkipPrevious = skipPrevious;
      handler.onResume = togglePlayPause;

      _initializePlayer();
    } else {
      _audioPlayer = AudioPlayer();
      _initializePlayer();
    }
  }

  void _initializePlayer() {
    _configureAudioSession();
    _applySkipSilence();

    CastService.instance.removeListener(_onCastServiceUpdate);
    CastService.instance.addListener(_onCastServiceUpdate);
    CastService.instance.onTrackEnded = _handleTrackComplete;

    _playerSubs.add(audioPlayer.positionStream.listen((position) {
      if (_restoredAt != null) return;
      _position = position;
      _skipNonMusic(position);
      if (_isLoadingTrack &&
          _pendingTrack != null &&
          position > Duration.zero) {
        _isLoadingTrack = false;
        _pendingTrack = null;
        notifyListeners();
        return;
      }
      // some streams never send completed
      if (_duration > Duration.zero &&
          position >= _duration &&
          _linedUp == null &&
          !_isLoadingTrack &&
          !_isAutoAdvancing) {
        _handleTrackComplete();
        return;
      }
      // ui only shows whole seconds
      if (!CastService.instance.isCasting) {
        final second = Duration(seconds: position.inSeconds);
        if (positionTick.value != second && second.inSeconds % 10 == 0) {
          _saveSessionPosition();
        }
        positionTick.value = second;
      }
    }));

    _playerSubs.add(audioPlayer.playbackEventStream.listen((_) {},
        onError: (Object e, StackTrace _) {
      debugPrint('[Audio] playback error: $e');
      if (!_isRemotePath(_currentTrack?.path ?? '')) return;
      if (audioPlayer.playing) {
        _reloadStream();
      } else {
        _streamDied = true;
      }
    }));

    _playerSubs.add(audioPlayer.currentIndexStream.listen(_onLinedUpIndex));

    _playerSubs.add(audioPlayer.bufferedPositionStream.listen((buffered) {
      _bufferedPosition = buffered;
    }));

    _playerSubs.add(audioPlayer.durationStream.listen((reported) {
      if (reported == null || reported <= Duration.zero) return;
      final isApple = Platform.isIOS || Platform.isMacOS;
      final isRemote = _isRemotePath(_currentTrack?.path ?? '') ||
          _isRemotePath(_lastCommittedTrack?.path ?? '') ||
          _isRemotePath(_pendingTrack?.path ?? '');
      // avfoundation reports googlevideo fragments at twice the length
      final saneReported = (isApple && isRemote)
          ? Duration(milliseconds: reported.inMilliseconds ~/ 2)
          : reported;
      final known = _currentTrack?.duration ?? Duration.zero;
      final effective = known > Duration.zero ? known : saneReported;
      _duration = effective;
      _audioHandler?.updateDuration(effective);
      if (known <= Duration.zero && _currentTrack != null) {
        final updated = _currentTrack!.copyWith(duration: effective);
        _currentTrack = updated;
        _lastCommittedTrack = updated;
        final qi = _queue.indexWhere((t) => t.id == updated.id);
        if (qi != -1) _queue[qi] = updated;
      }
      notifyListeners();
    }));

    _playerSubs.add(audioPlayer.playerStateStream.listen((state) {
      if (_isPlaying && !state.playing && !_isLoadingTrack) {
        _saveSessionPosition();
      }
      _isPlaying = state.playing;

      if (state.playing && _isLoadingTrack) {
        _isLoadingTrack = false;
      }

      if (state.processingState == ProcessingState.completed) {
        _handleTrackComplete();
      }

      notifyListeners();
    }));

    // android session id drives the equalizer, desktop has neither
    if (Platform.isAndroid) {
      _playerSubs
          .add(audioPlayer.androidAudioSessionIdStream.listen((sessionId) {
        if (sessionId != null) {
          () async {
            await _eqLoaded;
            await CustomEqualizer.init(sessionId);
            await _syncDeviceBands();
            await CustomEqualizer.enableEffects(_equalizerEnabled);
            await _loadEqualizerBands();
            await CustomEqualizer.setBassBoost((_bassBoost * 1000).toInt());
            await CustomEqualizer.setVirtualizer((_trebleBoost * 1000).toInt());
          }()
              .catchError((e) => debugPrint('[Audio] eq init failed: $e'));
        }
      }));
    }
  }

  bool _wasCasting = false;
  bool _castPlaying = false;

  void _onCastServiceUpdate() {
    final cast = CastService.instance;
    if (cast.isCasting) {
      positionTick.value = Duration(seconds: cast.castPosition.inSeconds);
    }
    if (cast.isCasting != _wasCasting) {
      _wasCasting = cast.isCasting;
      final track = _currentTrack;
      if (cast.isCasting) {
        final at = _position;
        audioPlayer.pause();
        audioPlayer.setVolume(0.0);
        if (track != null) _castCurrent(track, at);
      } else {
        final at = cast.castPosition;
        final resume = _castPlaying;
        if (track == null) {
          audioPlayer.setVolume(_masterVolume);
        } else {
          _applyLoudness(track, _settingsProvider?.enableReplayGain ?? false);
          if (at > Duration.zero && _restoredAt != null) {
            _restoredAt = _position = at;
            if (resume) togglePlayPause();
          } else if (at > Duration.zero) {
            audioPlayer.seek(at).then((_) {
              if (resume) audioPlayer.play();
            });
          }
        }
      }
    } else if (cast.isCastPlaying == _castPlaying) {
      return;
    }
    _castPlaying = cast.isCastPlaying;
    _audioHandler?.refresh();
    notifyListeners();
  }

  Future<void> _castCurrent(Track track, Duration at) async {
    if (_isWatchUrl(track.path) || _isStaleStreamUrl(track.path)) {
      final resolved = await _resolveWatchTrack(track);
      if (resolved == null) return showToast('Couldnt cast ${track.title}');
      if (_currentTrack?.id != track.id) return;
      track = resolved;
    }
    await CastService.instance.loadTrack(track, startPosition: at);
  }

  Future<void> _configureAudioSession() async {
    // audio_session is mobile-only, desktop playback needs no focus juggling
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.playback,
        // mixable sessions get no lock screen player on ios
        avAudioSessionCategoryOptions:
            AVAudioSessionCategoryOptions.allowBluetoothA2dp |
                AVAudioSessionCategoryOptions.allowAirPlay,
        avAudioSessionMode: AVAudioSessionMode.defaultMode,
        avAudioSessionRouteSharingPolicy:
            AVAudioSessionRouteSharingPolicy.defaultPolicy,
        avAudioSessionSetActiveOptions: AVAudioSessionSetActiveOptions.none,
        androidAudioAttributes: const AndroidAudioAttributes(
          contentType: AndroidAudioContentType.music,
          flags: AndroidAudioFlags.none,
          usage: AndroidAudioUsage.media,
        ),
        androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
        androidWillPauseWhenDucked: true,
      ));

      // Listen for interruptions (calls, other apps, Android Auto disconnect, etc.)
      session.interruptionEventStream.listen((event) {
        debugPrint(
            '[AudioSession] Interruption event: ${event.type}, begin=${event.begin}');
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              break;
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              // only resume what the interruption paused, not a user pause
              _pausedByInterruption = audioPlayer.playing;
              audioPlayer.pause();
              break;
          }
        } else {
          if (event.type != AudioInterruptionType.duck &&
              _pausedByInterruption &&
              !_isLoadingTrack &&
              !audioPlayer.playing) {
            audioPlayer.play();
          }
          _pausedByInterruption = false;
        }
      });

      // Listen for "becoming noisy" events (headphones unplugged, BT disconnect)
      session.becomingNoisyEventStream.listen((_) {
        debugPrint(
            '[AudioSession] Becoming noisy - pausing (headphones/BT disconnected)');
        audioPlayer.pause();
      });

      debugPrint('[AudioProvider] Audio session configured successfully');
    } catch (e) {
      debugPrint('[AudioProvider] Failed to configure audio session: $e');
    }
  }

  bool preparePendingTrack(Track track, {List<Track>? playlist}) {
    final isNewPending = _pendingTrack == null || _pendingTrack!.id != track.id;
    if (isNewPending) {
      _storePendingSnapshot();
    }

    if (playlist != null) {
      final fresh = !identical(playlist, _queue);
      _queue = {for (final t in playlist) t.id: t}.values.toList();
      _currentIndex = _queue.indexWhere((t) => t.id == track.id);
      if (_currentIndex == -1) {
        _queue.insert(0, track);
        _currentIndex = 0;
      }
      if (fresh) {
        _unshuffled = null;
        if (_shuffleMode != ShuffleMode.off) _reorderQueue();
      }
    } else if (_queue.isEmpty) {
      _queue = [track];
      _currentIndex = 0;
    } else {
      final index = _queue.indexWhere((t) => t.id == track.id);
      if (index != -1) {
        _queue[index] = track;
        _currentIndex = index;
      } else {
        _queue.insert(_currentIndex + 1, track);
        _currentIndex++;
      }
    }

    final wasPlaying = _isPlaying;
    final shouldUseExisting = _shouldUseExistingSource(track, wasPlaying);
    _pendingShouldUseExistingSource = shouldUseExisting;

    _pendingTrack = track;
    _currentTrack = track;
    _isLoadingTrack = !shouldUseExisting;
    notifyListeners();

    if (shouldUseExisting) {
      _pendingTrack = null;
      _clearPendingSnapshot();
    }

    return wasPlaying;
  }

  bool _isWatchUrl(String path) =>
      path.contains('youtube.com/watch') || path.contains('youtu.be/');

  // saved stream urls go stale after a few hours, liked songs hit this
  bool _isStaleStreamUrl(String path) {
    if (!path.contains('googlevideo')) return false;
    final expire = Uri.tryParse(path)?.queryParameters['expire'];
    final seconds = int.tryParse(expire ?? '');
    if (seconds == null) return true;
    return DateTime.now().millisecondsSinceEpoch ~/ 1000 > seconds - 60;
  }

  // radio queue entries only carry a watch url
  Future<Track?> _resolveWatchTrack(Track track) async {
    final watchUrl = _isWatchUrl(track.path) ? track.path : track.sourceUrl;
    if (watchUrl == null || !_isWatchUrl(watchUrl)) return null;
    try {
      final stream = await YtdlWrapperService.resolveAudioStream(watchUrl,
          lowData: await _wantsLowData());
      if (stream == null) {
        debugPrint('[Audio] resolve failed, no streams: ${track.title}');
        return null;
      }
      debugPrint('[Audio] resolved stream: ${track.title}');

      var resolved = track.copyWith(
        path: stream.url,
        title: track.title.isEmpty ? (stream.title ?? '') : track.title,
      );
      if (stream.duration != null && stream.duration! > Duration.zero) {
        resolved = resolved.copyWith(duration: stream.duration);
      }
      // copyWith treats null as "keep", so only overwrite when we have one
      if (stream.loudnessDb != null) {
        resolved = resolved.copyWith(loudnessDb: stream.loudnessDb);
      }
      return resolved;
    } catch (e) {
      debugPrint('[Audio] watch url resolve failed: $e');
      return null;
    }
  }

  Future<bool> _wantsLowData() async {
    final quality = _settingsProvider?.streamQuality ?? 'high';
    if (quality != 'auto') return quality == 'low';
    final links = await Connectivity().checkConnectivity();
    return links.contains(ConnectivityResult.mobile);
  }

  Track _withLiveMeta(Track track) {
    final live = currentTrack;
    if (live == null || live.id != track.id) return track;
    return track.copyWith(
      title: live.title.isEmpty ? track.title : live.title,
      artist: live.artist.isEmpty ? track.artist : live.artist,
      albumArt: live.albumArt,
    );
  }

  static final Map<String, Uint8List> _artCache = {};

  Future<void> _hydrateArt(Track track) async {
    if (track.albumArt != null) return;
    final id = _extractVideoId(track.sourceUrl ?? track.path);
    if (id == null) return;
    final cached = _artCache[id];
    Uint8List bytes;
    if (cached != null) {
      bytes = cached;
    } else {
      try {
        final urls = [
          'https://i.ytimg.com/vi/$id/maxresdefault.jpg',
          'https://i.ytimg.com/vi/$id/sddefault.jpg',
          'https://i.ytimg.com/vi/$id/hqdefault.jpg',
          'https://i.ytimg.com/vi/$id/mqdefault.jpg',
        ];
        Uint8List? fetched;
        for (final u in urls) {
          final res = await http.get(Uri.parse(u));
          if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
            fetched = res.bodyBytes;
            break;
          }
        }
        if (fetched == null) return;
        bytes = fetched;
        if (_artCache.length >= 30) _artCache.remove(_artCache.keys.first);
        _artCache[id] = bytes;
      } catch (_) {
        return;
      }
    }
    final withArt = track.copyWith(albumArt: bytes);
    final qi = _queue.indexWhere((t) => t.id == track.id);
    if (qi != -1) _queue[qi] = withArt;
    if (_currentTrack?.id == track.id) _currentTrack = withArt;
    if (_pendingTrack?.id == track.id) _pendingTrack = withArt;
    if (_lastCommittedTrack?.id == track.id) _lastCommittedTrack = withArt;
    notifyListeners();
    if (currentTrack?.id == track.id) {
      await _audioHandler?.setTrackMediaItem(withArt);
    }
  }

  Future<bool> playTrack(Track track, {List<Track>? playlist}) async {
    // two plays can overlap on the resolve await, the newer one wins
    final seq = ++_playSeq;
    final startRadio = playlist == null;
    _streamDied = false;
    _restoredAt = null;
    _slept = false;
    final local = DownloadManager.instance.localPathFor(track);
    if (local != null) track = track.copyWith(path: local);
    _audioHandler?.setTrackMediaItem(track);
    if (_isRemotePath(track.path) &&
        (_isWatchUrl(track.path) || _isStaleStreamUrl(track.path))) {
      final pendingAlready =
          _pendingTrack != null && _pendingTrack!.id == track.id;
      if (!pendingAlready || playlist != null) {
        preparePendingTrack(track, playlist: playlist);
        playlist = null;
      }
      final resumeOld = audioPlayer.playing &&
          audioPlayer.processingState != ProcessingState.completed;
      try {
        await audioPlayer.pause();
      } catch (_) {}
      _isLoadingTrack = true;
      notifyListeners();

      final resolved = await _resolveWatchTrack(track);
      if (seq != _playSeq) return true;
      if (resolved == null) {
        cancelPendingTrack(track.id);
        if (resumeOld) audioPlayer.play();
        showToast('Couldnt play ${track.title}');
        return false;
      }
      track = _withLiveMeta(resolved);
      final qi = _queue.indexWhere((t) => t.id == track.id);
      if (qi != -1) _queue[qi] = track;
      _audioHandler?.setTrackMediaItem(track);
    }

    final bool alreadyPending = playlist == null &&
        _pendingTrack != null &&
        _pendingTrack!.id == track.id;
    final bool wasPlaying = alreadyPending
        ? _isPlaying
        : preparePendingTrack(track, playlist: playlist);
    final bool shouldReuse = _pendingShouldUseExistingSource;

    if (!shouldReuse) {
      // stop() here kills the media notification
      _position = Duration.zero;
      _bufferedPosition = Duration.zero;
      _duration =
          track.duration > Duration.zero ? track.duration : Duration.zero;
      _isPlaying = false;
      _isLoadingTrack = true;
      notifyListeners();
    }

    if (alreadyPending) {
      if (_queue.isEmpty) {
        _queue = [track];
        _currentIndex = 0;
      } else {
        final index = _queue.indexWhere((t) => t.id == track.id);
        if (index != -1) {
          _queue[index] = track;
          _currentIndex = index;
        }
      }

      _pendingTrack = track;
      _currentTrack = track;
      notifyListeners();
    }

    if (seq != _playSeq) return true;
    try {
      _hydrateArt(track);

      final enableGapless = _settingsProvider?.enableGapless ?? false;
      final enableCrossfade = _settingsProvider?.enableCrossfade ?? false;
      final crossfadeDuration = _settingsProvider?.crossfadeDuration ?? 3.0;
      final enableReplayGain = _settingsProvider?.enableReplayGain ?? false;

      if (!CastService.instance.isCasting &&
          enableGapless &&
          !enableCrossfade &&
          _queue.length > 1 &&
          !_queue.any((t) => _isRemotePath(t.path))) {
        await _applyLoudness(track, enableReplayGain);
        await _setupGaplessPlayback();
      } else {
        _gaplessIndexSub?.cancel();
        _gaplessIndexSub = null;
        _playlistSources = null;
        _gaplessIds = [];
        _applyLoopMode();
        await _applyLoudness(track, enableReplayGain);

        if (enableCrossfade && wasPlaying && !_isRemotePath(track.path)) {
          await _crossfadeToTrack(track, crossfadeDuration, seq);
        } else {
          await _loadTrackIntoPlayer(track);
          if (seq != _playSeq) return true;
          if (CastService.instance.isCasting) {
            await audioPlayer.pause();
            await audioPlayer.setVolume(0.0);
            await CastService.instance.loadTrack(track);
          } else {
            _startPlayback();
          }
        }
      }

      if (startRadio && _isRemotePath(track.path)) {
        _recProvider?.queueRadioFor(track, this);
      }

      if (seq != _playSeq) return true;
      _isPlaying = audioPlayer.playing;
      track = _withLiveMeta(track);
      _currentTrack = track;
      _pendingTrack = null;
      _isLoadingTrack = false;
      _lastCommittedTrack = track;
      _clearPendingSnapshot();
      _pendingShouldUseExistingSource = false;
      final queueIndex = _queue.indexWhere((t) => t.id == track.id);
      if (queueIndex != -1) {
        _queue[queueIndex] = track;
        _currentIndex = queueIndex;
      }
      notifyListeners();
      _saveSession();
      _prefetchNext();
      _loadSkips(track);
      // history writes cant be allowed to trip the rollback
      try {
        _addToRecentTracks(track.id);
        _addToStreamHistory(track);
      } catch (e) {
        debugPrint('[Audio] history bookkeeping failed: $e');
      }
      return true;
    } catch (e) {
      debugPrint('Error playing track: $e');
      // a resolved googlevideo url can still 403 at playback time (token-less
      // desktop clients, stale potoken): re-resolve once via youtube_explode
      if (await _retryViaFallback(track, seq)) return true;
      if (seq != _playSeq) return true;
      _isLoadingTrack = false;
      _pendingTrack = null;
      _pendingShouldUseExistingSource = false;
      if (audioPlayer.playing) {
        // the new audio made it out, rolling back would show the wrong song
        _currentTrack = track;
        _lastCommittedTrack = track;
      } else if (_lastCommittedTrack != null) {
        _currentTrack = _lastCommittedTrack;
        _restorePendingSnapshot();
      }
      notifyListeners();
      showToast('Couldnt play ${track.title}');
      return false;
    }
  }

  // Last-resort retry when a remote track fails to load/play: re-resolve the
  // watch url through youtube_explode (token-less, no InnerTube) and try once
  // more. Returns true when the retry succeeded or the play was superseded.
  Future<bool> _retryViaFallback(Track track, int seq) async {
    if (seq != _playSeq) return true;
    if (!_isRemotePath(track.path)) return false;
    final watchUrl = track.sourceUrl;
    if (watchUrl == null || !_isWatchUrl(watchUrl)) return false;
    try {
      final fallbackUrl = await YtdlWrapperService.fetchFallbackAudioUrl(
          watchUrl,
          forceRefresh: true);
      if (fallbackUrl == null) return false;
      if (seq != _playSeq) return true;
      debugPrint('[Audio] retrying via fallback: ${track.title}');
      track = track.copyWith(path: fallbackUrl);
      await _loadTrackIntoPlayer(track);
      if (seq != _playSeq) return true;
      if (CastService.instance.isCasting) {
        await audioPlayer.pause();
        await audioPlayer.setVolume(0.0);
        await CastService.instance.loadTrack(track);
      } else {
        _startPlayback();
      }
      _isPlaying = audioPlayer.playing;
      track = _withLiveMeta(track);
      _currentTrack = track;
      _pendingTrack = null;
      _isLoadingTrack = false;
      _lastCommittedTrack = track;
      _clearPendingSnapshot();
      _pendingShouldUseExistingSource = false;
      final queueIndex = _queue.indexWhere((t) => t.id == track.id);
      if (queueIndex != -1) {
        _queue[queueIndex] = track;
        _currentIndex = queueIndex;
      }
      notifyListeners();
      _saveSession();
      _prefetchNext();
      _loadSkips(track);
      try {
        _addToRecentTracks(track.id);
        _addToStreamHistory(track);
      } catch (e) {
        debugPrint('[Audio] history bookkeeping failed: $e');
      }
      return true;
    } catch (e) {
      debugPrint('[Audio] fallback retry failed: $e');
      return false;
    }
  }

  // mirror the loudness correction yt applies on its own apps
  Future<void> _applyLoudness(Track track, bool enabled) async {
    var volume = _masterVolume;
    var boost = 0.0;
    final db = enabled ? track.loudnessDb : null;
    if (db != null && db > 0) volume *= pow(10, -db / 20).toDouble();
    if (db != null && db < 0) boost = min(-db, 10.0);
    debugPrint('[Audio] loudness db=$db boost=$boost volume=$volume');
    _audioHandler?.loudness
        .setTargetGain(boost)
        .catchError((e) => debugPrint('[Audio] loudness gain failed: $e'));
    await audioPlayer.setVolume(volume.clamp(0.0, 1.0));
  }

  Timer? _prefetchTimer;

  void _prefetchNext() {
    _prefetchTimer?.cancel();
    final next = _currentIndex + 1;
    if (next >= _queue.length) return;
    final track = _queue[next];
    final watchUrl = _isWatchUrl(track.path) ? track.path : track.sourceUrl;
    if (!_isRemotePath(track.path) ||
        watchUrl == null ||
        !_isWatchUrl(watchUrl)) {
      _lineUpNext();
      return;
    }
    _prefetchTimer = Timer(const Duration(seconds: 2), () async {
      final resolved = await _resolveWatchTrack(track);
      if (resolved == null) return;
      final index = _queue.indexWhere((t) => t.id == track.id);
      if (index == -1 || index == _currentIndex) return;
      final current = _queue[index];
      _queue[index] = current.copyWith(
        path: resolved.path,
        duration: resolved.duration,
        loudnessDb: resolved.loudnessDb,
        title: current.title.isEmpty ? resolved.title : current.title,
      );
      notifyListeners();
      _lineUpNext();
    });
  }

  final bool _lineUpStreams;
  Track? _linedUp;
  Future<void> _lineUpQueue = Future.value();

  Future<void> _lineUpNext() => _lineUpQueue = _lineUpQueue.then((_) async {
        if (!_lineUpStreams ||
            _playlistSources != null ||
            _isLoadingTrack ||
            _pendingTrack != null ||
            _restoredAt != null) {
          return;
        }
        final wanted = _nextToLineUp();
        if (wanted?.path == _linedUp?.path) return;
        final seq = _playSeq;
        bool replaced() => seq != _playSeq || _playlistSources != null;
        _linedUp = null;
        final at = audioPlayer.currentIndex ?? 0;
        final end = audioPlayer.sequence.length;
        if (end > at + 1) await audioPlayer.removeAudioSourceRange(at + 1, end);
        if (at > 0 && !replaced()) {
          await audioPlayer.removeAudioSourceRange(0, at);
        }
        if (wanted == null || replaced()) return;
        _linedUp = wanted;
        await audioPlayer.insertAudioSource(1, _createAudioSource(wanted));
      }).catchError((Object e) {
        _linedUp = null;
        debugPrint('[Audio] lining up the next song failed: $e');
      });

  Track? _nextToLineUp() {
    final next = _currentIndex + 1;
    if (next >= _queue.length ||
        _repeatMode == RepeatMode.one ||
        _sleepAfterTrack ||
        CastService.instance.isCasting ||
        !(_settingsProvider?.enableGapless ?? false) ||
        (_settingsProvider?.enableCrossfade ?? false)) {
      return null;
    }
    final track = _queue[next];
    return _isWatchUrl(track.path) || _isStaleStreamUrl(track.path)
        ? null
        : track;
  }

  void _onLinedUpIndex(int? index) {
    final next = _linedUp;
    if (next == null || index != 1) return;
    _linedUp = null;
    final qi = _queue.indexWhere((t) => t.id == next.id);
    if (qi == -1) return;
    final track = _queue[qi];
    _currentIndex = qi;
    _currentTrack = track;
    _lastCommittedTrack = track;
    _position = Duration.zero;
    _duration = track.duration > Duration.zero
        ? track.duration
        : audioPlayer.duration ?? Duration.zero;
    _applyLoudness(track, _settingsProvider?.enableReplayGain ?? false);
    _audioHandler?.setTrackMediaItem(track);
    _hydrateArt(track);
    notifyListeners();
    _saveSession();
    _addToRecentTracks(track.id);
    _addToStreamHistory(track);
    _loadSkips(track);
    _prefetchNext();
  }

  List<SkipSegment> _skips = [];

  Future<void> _loadSkips(Track track) async {
    _skips = [];
    final id = _extractVideoId(track.sourceUrl ?? track.path);
    if (id == null || !(_settingsProvider?.skipNonMusic ?? false)) return;
    try {
      final found = await fetchSkipSegments(id);
      if (_currentTrack?.id == track.id) _skips = List.of(found);
    } catch (e) {
      debugPrint('[Audio] skip segments failed: $e');
    }
  }

  void _skipNonMusic(Duration position) {
    final hit =
        _skips.where((s) => position >= s.from && position < s.to).firstOrNull;
    if (hit == null || CastService.instance.isCasting) return;
    _skips.remove(hit);
    final past = _duration > Duration.zero && hit.to > _duration;
    audioPlayer.seek(past ? _duration : hit.to);
  }

  void _startPlayback() => audioPlayer.play().ignore();

  Future<void> _setupGaplessPlayback() async {
    _linedUp = null;
    _playlistSources = _queue.map(_createAudioSource).toList();
    _gaplessIds = [for (final t in _queue) t.id];

    await audioPlayer.setAudioSources(_playlistSources!,
        initialIndex: _currentIndex);
    _applyLoopMode();
    _startPlayback();

    _gaplessIndexSub?.cancel();
    _gaplessIndexSub = audioPlayer.currentIndexStream.listen(_onGaplessIndex);
  }

  void _onGaplessIndex(int? index) {
    // stale gapless events fire mid handoff
    if (_playlistSources == null || _pendingTrack != null || _mirroring) return;
    if (index == null || index >= _gaplessIds.length) return;
    final qi = _queue.indexWhere((t) => t.id == _gaplessIds[index]);
    if (qi == -1) return;
    final changed = qi != _currentIndex || _currentTrack?.id != _queue[qi].id;
    _currentIndex = qi;
    _currentTrack = _queue[qi];
    _lastCommittedTrack = _currentTrack;
    _pendingTrack = null;
    _isLoadingTrack = false;
    _clearPendingSnapshot();
    if (!changed) return notifyListeners();
    if (_sleepAfterTrack) {
      cancelSleep();
      audioPlayer.pause();
    }
    _saveSession();
    _audioHandler?.setTrackMediaItem(_queue[qi]);
    _hydrateArt(_queue[qi]);
    notifyListeners();
  }

  Future<void> _mirrorQueue() async {
    if (_playlistSources == null) return;
    if (_mirroring) {
      _mirrorAgain = true;
      return;
    }
    if (_queue.any((t) => _isRemotePath(t.path))) return _leaveGapless();
    _mirroring = true;
    final target = List.of(_queue);
    final ids = _gaplessIds;
    final sources = _playlistSources!;
    bool replaced() => !identical(ids, _gaplessIds);
    try {
      for (var i = 0; i < target.length; i++) {
        if (replaced()) break;
        final id = target[i].id;
        if (i < ids.length && ids[i] == id) continue;
        final j = i < ids.length ? ids.indexOf(id, i) : -1;
        if (j == -1) {
          final source = _createAudioSource(target[i]);
          await audioPlayer.insertAudioSource(i, source);
          sources.insert(i, source);
          ids.insert(i, id);
        } else {
          await audioPlayer.moveAudioSource(j, i);
          sources.insert(i, sources.removeAt(j));
          ids.insert(i, ids.removeAt(j));
        }
      }
      if (!replaced() && ids.length > target.length) {
        await audioPlayer.removeAudioSourceRange(target.length, ids.length);
        sources.removeRange(target.length, sources.length);
        ids.removeRange(target.length, ids.length);
      }
    } catch (e) {
      debugPrint('[Audio] gapless queue sync failed: $e');
    } finally {
      _mirroring = false;
    }
    if (_mirrorAgain) {
      _mirrorAgain = false;
      return _mirrorQueue();
    }
    _onGaplessIndex(audioPlayer.currentIndex);
  }

  Future<void> _leaveGapless() async {
    _gaplessIndexSub?.cancel();
    _gaplessIndexSub = null;
    _playlistSources = null;
    _gaplessIds = [];
    _applyLoopMode();
    final at = audioPlayer.currentIndex ?? 0;
    await audioPlayer
        .removeAudioSourceRange(at + 1, audioPlayer.sequence.length)
        .catchError((_) {});
  }

  void _applyLoopMode() {
    final mode = switch (_repeatMode) {
      _ when _sleepAfterTrack => LoopMode.off,
      RepeatMode.one => LoopMode.one,
      RepeatMode.all when _playlistSources != null => LoopMode.all,
      _ => LoopMode.off,
    };
    audioPlayer.setLoopMode(mode).catchError((_) {});
  }

  Future<void> _crossfadeToTrack(Track track, double duration, int seq) async {
    // fade out then in on the one player, real overlap needs two players
    final currentVolume = audioPlayer.volume;
    final step = Duration(milliseconds: (duration * 50).toInt());
    final ended = audioPlayer.processingState == ProcessingState.completed;

    for (int i = 10; i >= 0 && !ended; i--) {
      await audioPlayer.setVolume(currentVolume * (i / 10));
      await Future.delayed(step);
      if (seq != _playSeq) return;
    }

    await _loadTrackIntoPlayer(track);
    if (seq != _playSeq) return;
    _startPlayback();

    for (int i = 0; i <= 10; i++) {
      if (seq != _playSeq) return;
      await audioPlayer.setVolume(currentVolume * (i / 10));
      await Future.delayed(step);
    }
  }

  bool _playlistIsMatchingQueue() {
    final children = _playlistSources;
    if (children == null) return false;
    if (children.length != _queue.length) return false;
    for (int i = 0; i < children.length; i++) {
      final child = children[i];
      final source = child is ClippingAudioSource ? child.child : child;
      final track = _queue[i];
      if (source is UriAudioSource) {
        if (source.uri.toString() != track.path) {
          return false;
        }
      } else if (_isRemotePath(track.path)) {
        return false;
      }
    }
    return true;
  }

  bool _shouldUseExistingSource(Track track, bool wasPlaying) {
    if (!_isRemotePath(track.path)) {
      return wasPlaying && _playlistIsMatchingQueue();
    }

    if (!wasPlaying) return false;

    if (_playlistSources != null && _playlistIsMatchingQueue()) {
      final current = _playlistSources![_currentIndex];
      final currentSource =
          current is ClippingAudioSource ? current.child : current;
      if (currentSource is UriAudioSource) {
        return currentSource.uri.toString() == track.path;
      }
    }

    return false;
  }

  AudioSource _createAudioSource(Track track) {
    final path = track.path;
    debugPrint('[Audio] Creating audio source for: ${track.title}');
    debugPrint('[Audio] Path: $path');
    if (_isRemotePath(path)) {
      final uri = Uri.parse(path);
      if (_isHlsStream(path)) {
        debugPrint('[Audio] Using HLS audio source');
        return HlsAudioSource(uri);
      }
      debugPrint('[Audio] Using URI audio source');
      // No headers. The User-Agent is irrelevant to googlevideo (a live url
      // serves 206 to libmpv, curl, the Quest 3 UA and no UA alike, and a dead
      // one 403s them all), and any header at all forces playback through
      // just_audio's loopback proxy for no gain. mpv range-negotiates itself.
      final known = track.duration > Duration.zero ? track.duration : null;
      final source = ProgressiveAudioSource(
        uri,
        duration: known,
        options: const ProgressiveAudioSourceOptions(
          darwinAssetOptions: DarwinAssetOptions(
            preferPreciseDurationAndTiming: true,
          ),
        ),
      );
      final isApple = Platform.isIOS || Platform.isMacOS;
      return isApple && known != null
          ? ClippingAudioSource(child: source, end: known)
          : source;
    }
    debugPrint('[Audio] Using file audio source');
    return AudioSource.file(path);
  }

  bool _isLoadingSource = false;
  bool _streamDied = false;

  Future<void> _loadTrackIntoPlayer(Track track) async {
    if (_isLoadingSource) {
      await audioPlayer.stop();
      await Future.delayed(const Duration(milliseconds: 100));
    }
    _isLoadingSource = true;
    _linedUp = null;
    final source = _createAudioSource(track);
    // A rejected googlevideo url never surfaces as an error: the header proxy
    // just hands mpv the 403, mpv fails to open, and the load hangs until
    // this timeout. Fail fast instead so _retryViaFallback can re-resolve,
    // rather than sitting on a dead socket for the full 30s. Local files load
    // off disk, keep the generous bound.
    final timeout = _isRemotePath(track.path)
        ? const Duration(seconds: 20)
        : const Duration(seconds: 30);
    try {
      await audioPlayer.setAudioSource(source).timeout(timeout);
    } finally {
      _isLoadingSource = false;
    }
  }

  Future<void> togglePlayPause() async {
    if (CastService.instance.isCasting) {
      await CastService.instance.togglePlayPause();
      notifyListeners();
      return;
    }
    if (_restoredAt case final at?) {
      await restoreQueue(_queue, _currentIndex, at);
      if (!audioPlayer.playing) _restoredAt = at;
      return;
    }
    _slept = false;
    if (audioPlayer.playing) {
      await audioPlayer.pause();
    } else if (_streamDied || _isStaleStreamUrl(_currentTrack?.path ?? '')) {
      return _reloadStream();
    } else {
      final completed = _position >= _duration && _duration > Duration.zero;
      if (completed) {
        await audioPlayer.seek(Duration.zero);
      }
      await audioPlayer.play();
    }
    _isPlaying = audioPlayer.playing;
    notifyListeners();
  }

  Future<void> _reloadStream() async {
    final track = _currentTrack;
    final watch = track?.sourceUrl;
    if (track == null || _isLoadingTrack) return;
    if (watch == null || !_isWatchUrl(watch)) return;
    final at = _position;
    final ok = await playTrack(track.copyWith(path: watch), playlist: _queue);
    if (ok && at > Duration.zero) await audioPlayer.seek(at);
  }

  Future<void> stop() async {
    // stopping the player alone leaves the media session alive
    await _audioHandler?.stop();
    await audioPlayer.stop();
    _isPlaying = false;
    _currentTrack = null;
    _pendingTrack = null;
    _lastCommittedTrack = null;
    _queue = [];
    _currentIndex = 0;
    _unshuffled = null;
    _restoredAt = null;
    cancelSleep();
    _saveSession();
    _linedUp = null;
    _skips = [];
    _prefetchTimer?.cancel();
    _playlistSources = null;
    _gaplessIds = [];
    _gaplessIndexSub?.cancel();
    _gaplessIndexSub = null;
    _clearPendingSnapshot();
    _position = Duration.zero;
    _duration = Duration.zero;
    notifyListeners();
  }

  Future<void> restoreQueue(List<Track> queue, int index, Duration at) async {
    if (index < 0 || index >= queue.length) return;
    _queue = List.of(queue);
    final ok = await playTrack(_queue[index], playlist: _queue);
    if (ok && at > Duration.zero) await seek(at);
  }

  Future<void> playAt(int index) async {
    if (index < 0 || index >= _queue.length) return;
    await playTrack(_queue[index], playlist: _queue);
  }

  /// Moves a queue item to [newIndex]. Matches ReorderableListView's
  /// [onReorderItem], which already accounts for the removed old index, so no
  /// downward adjustment is needed here.
  void moveQueueItem(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    final track = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, track);
    // keep the pointer on whatever is playing
    if (_currentIndex == oldIndex) {
      _currentIndex = newIndex;
    } else if (oldIndex < _currentIndex && newIndex >= _currentIndex) {
      _currentIndex -= 1;
    } else if (oldIndex > _currentIndex && newIndex <= _currentIndex) {
      _currentIndex += 1;
    }
    notifyListeners();
    _queueEdited();
  }

  Future<void> skipNext() async {
    if (_queue.isEmpty) return;

    int nextIndex = _currentIndex + 1;

    if (nextIndex >= _queue.length) {
      if (_repeatMode == RepeatMode.all) {
        nextIndex = 0;
      } else {
        final current = _currentTrack;
        if (current != null &&
            _isRemotePath(current.path) &&
            _recProvider != null) {
          await _recProvider!.queueRadioFor(current, this);
        }
        if (_currentIndex + 1 < _queue.length) {
          nextIndex = _currentIndex + 1;
        } else {
          await CastService.instance.stop();
          await audioPlayer.stop();
          _isPlaying = false;
          notifyListeners();
          return;
        }
      }
    }

    for (var tries = 0; tries < 3 && nextIndex < _queue.length; tries++) {
      if (await playTrack(_queue[nextIndex++], playlist: _queue)) return;
    }
  }

  Future<void> skipPrevious() async {
    if (_queue.isEmpty) return;

    if (position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }

    int prevIndex = _currentIndex - 1;

    if (prevIndex < 0) {
      if (_repeatMode == RepeatMode.all) {
        prevIndex = _queue.length - 1;
      } else {
        await seek(Duration.zero);
        return;
      }
    }

    await playTrack(_queue[prevIndex], playlist: _queue);
  }

  Future<void> seek(Duration position) async {
    if (CastService.instance.isCasting) {
      await CastService.instance.seek(position);
      _audioHandler?.refresh();
      notifyListeners();
      return;
    }
    if (_restoredAt != null) {
      _restoredAt = _position = position;
      positionTick.value = Duration(seconds: position.inSeconds);
      return;
    }
    await audioPlayer.seek(position);
  }

  void setRepeatMode(RepeatMode mode) {
    _repeatMode = mode;
    _applyLoopMode();
    _lineUpNext();
    notifyListeners();
  }

  void setShuffleMode(ShuffleMode mode) {
    _shuffleMode = mode;
    _reorderQueue();
    notifyListeners();
    _queueEdited();
  }

  void _reorderQueue() {
    if (_queue.isNotEmpty) {
      final current = _queue[_currentIndex];
      if (_shuffleMode == ShuffleMode.off) {
        final original = _unshuffled ?? _queue;
        _queue = [
          ...original.where((t) => _queue.any((q) => q.id == t.id)),
          ..._queue.where((q) => !original.any((t) => t.id == q.id)),
        ];
        _unshuffled = null;
      } else {
        _unshuffled ??= List.of(_queue);
        final rest = List.of(_queue)..removeAt(_currentIndex);
        _queue = [current, ...rest..shuffle()];
      }
      _currentIndex = _queue.indexWhere((t) => t.id == current.id);
    }
  }

  void _handleTrackComplete() {
    if (_isAutoAdvancing || _slept) return;
    if (_sleepAfterTrack) {
      _slept = true;
      cancelSleep();
      audioPlayer.pause();
      return;
    }
    _isAutoAdvancing = true;

    if (_repeatMode == RepeatMode.one) {
      if (CastService.instance.isCasting) {
        CastService.instance
            .seek(Duration.zero)
            .then((_) => CastService.instance.play());
      } else {
        audioPlayer.seek(Duration.zero);
        audioPlayer.play();
      }
      _isAutoAdvancing = false;
    } else {
      skipNext().whenComplete(() {
        _isAutoAdvancing = false;
      });
    }
  }

  // fresh native eq every track
  Future<void> _loadEqualizerBands() async {
    if (!_equalizerEnabled) return;
    for (var i = 0; i < _equalizerBands.length; i++) {
      await CustomEqualizer.setBandLevel(i, (_equalizerBands[i] * 125).toInt())
          .catchError((_) {});
    }
  }

  Timer? _eqNotifyDebounce;

  void setEqualizerBand(int index, double value) {
    if (index < 0 || index >= _equalizerBands.length) return;
    _activePreset = null;
    _equalizerBands[index] = value;
    if (_equalizerEnabled && Platform.isAndroid) {
      final millibels = (value * 125).toInt();
      CustomEqualizer.setBandLevel(index, millibels).catchError((e) {
        debugPrint('Error setting equalizer band $index: $e');
      });
    }
    _saveEqSettings();
    // dont notify per tick
    _eqNotifyDebounce?.cancel();
    _eqNotifyDebounce =
        Timer(const Duration(milliseconds: 150), notifyListeners);
  }

  Future<void> setEqualizerEnabled(bool enabled) async {
    _equalizerEnabled = enabled;
    _saveEqSettings();
    try {
      await CustomEqualizer.enableEffects(enabled);
      await _loadEqualizerBands();
    } catch (e) {
      // desktop has no equalizer session, the platform call is a no-op there
      debugPrint('Equalizer enable failed: $e');
    }
    notifyListeners();
  }

  void resetEqualizer() async {
    _activePreset = null;
    _equalizerBands = List.filled(_equalizerBands.length, 0.0);
    if (_equalizerEnabled) {
      for (int i = 0; i < _equalizerBands.length; i++) {
        try {
          await CustomEqualizer.setBandLevel(i, 0);
        } catch (e) {
          debugPrint('Error resetting equalizer band $i: $e');
        }
      }
    }
    _saveEqSettings();
    notifyListeners();
  }

  static const equalizerPresetCurves = {
    'normal': [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    'flat': [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    'classical': [4.5, 3.5, 3.0, 2.0, -1.5, -1.5, 0.0, 2.0, 3.5, 4.0],
    'dance': [3.5, 6.0, 5.0, 2.0, 0.0, 0.0, -2.0, -2.0, 3.5, 4.5],
    'folk': [2.5, 1.5, 0.0, 1.5, 2.5, 1.5, 0.0, -1.0, 1.5, 0.0],
    'heavy metal': [4.0, 3.0, 0.0, 3.0, 4.0, 3.0, 0.0, -2.0, 3.0, 4.0],
    'hip hop': [5.0, 4.0, 1.5, 2.5, -1.0, -1.0, 1.5, -1.0, 2.0, 3.0],
    'jazz': [3.5, 2.5, 1.0, 2.0, -1.5, -1.5, 0.0, 1.5, 2.5, 3.5],
    'pop': [-1.5, 1.5, 3.5, 4.0, 3.0, 0.0, -1.5, -1.5, -1.0, -1.0],
    'rock': [4.5, 3.0, -2.0, -3.5, -1.0, 2.5, 4.0, 5.0, 5.0, 5.0],
  };

  Future<void> applyEqualizerPreset(String presetName) async {
    if (!_equalizerEnabled) await setEqualizerEnabled(true);
    _activePreset = presetName;
    _saveEqSettings();

    try {
      await CustomEqualizer.setPreset(presetName);
      final presetValues = await CustomEqualizer.getPresetBandLevels();
      if (presetValues.isNotEmpty) {
        _equalizerBands = presetValues.map((millibelValue) {
          return (millibelValue / 125.0).clamp(-12.0, 12.0);
        }).toList();
        _saveEqSettings();
        notifyListeners();
        return;
      }
    } catch (_) {}

    final curve = equalizerPresetCurves[presetName.toLowerCase().trim()];
    if (curve != null) {
      final n = _equalizerBands.length;
      _equalizerBands = [
        for (var i = 0; i < n; i++)
          curve[n == 1 ? 0 : (i * (curve.length - 1) / (n - 1)).round()]
      ];
      _saveEqSettings();
      if (Platform.isAndroid) {
        for (int i = 0; i < _equalizerBands.length; i++) {
          final millibels = (_equalizerBands[i] * 125).toInt();
          CustomEqualizer.setBandLevel(i, millibels).catchError((_) {});
        }
      }
      notifyListeners();
    }
  }

  void setBassBoost(double value) async {
    _bassBoost = value;
    _saveEqSettings();
    try {
      await CustomEqualizer.setBassBoost((value * 1000).toInt());
    } catch (e) {
      debugPrint('Bass boost failed: $e');
    }
    notifyListeners();
  }

  void setTrebleBoost(double value) async {
    // no dedicated treble effect on android, virtualizer is the closest
    _trebleBoost = value;
    _saveEqSettings();
    try {
      await CustomEqualizer.setVirtualizer((value * 1000).toInt());
    } catch (e) {
      debugPrint('Treble boost failed: $e');
    }
    notifyListeners();
  }

  void setTempoControl(double value) {
    _tempoControl = value;
    audioPlayer.setSpeed(value);
    notifyListeners();
  }

  Future<void> setMasterVolume(double value) async {
    _masterVolume = value.clamp(0.0, 1.0);
    final track = _currentTrack;
    if (track != null) {
      await _applyLoudness(track, _settingsProvider?.enableReplayGain ?? false);
    } else {
      await audioPlayer.setVolume(_masterVolume);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    for (final sub in _playerSubs) {
      sub.cancel();
    }
    _playerSubs.clear();
    _eqNotifyDebounce?.cancel();
    _eqSaveDebounce?.cancel();
    _sessionDebounce?.cancel();
    _sleepTimer?.cancel();
    _prefetchTimer?.cancel();
    _gaplessIndexSub?.cancel();
    positionTick.dispose();
    if (_audioHandler == null && _audioPlayer != null) {
      _audioPlayer!.dispose();
    }
    super.dispose();
  }
}
