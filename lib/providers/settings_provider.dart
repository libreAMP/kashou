import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/song_cache.dart';

class SettingsProvider extends ChangeNotifier {
  String _fontFamily = 'Google Sans Flex';
  String _layoutMode = 'Auto';
  bool _enableGapless = true;
  bool _enableCrossfade = false;
  double _crossfadeDuration = 3.0;
  bool _enableReplayGain = true;
  bool _enableCasting = true;
  bool _autoplay = true;
  bool _latinLyrics = true;
  String _streamQuality = 'high';
  bool _skipNonMusic = false;
  bool _skipSilence = false;
  int _bufferSize = 2048;
  int _songCacheMb = 1024;
  String _ytdlBaseUrl = 'https://ytdl-wrapper.onrender.com';
  bool _minimalBottomBar = false;
  bool _waveSeekBar = false;
  bool _usbBitPerfect = false;
  bool _enableSearchHistory = true;
  List<String> _searchHistory = [];
  bool _isLoaded = false;

  // Getters
  String get fontFamily => _fontFamily;
  String get layoutMode => _layoutMode;
  bool get enableGapless => _enableGapless;
  bool get enableCrossfade => _enableCrossfade;
  double get crossfadeDuration => _crossfadeDuration;
  bool get enableReplayGain => _enableReplayGain;
  bool get enableCasting => _enableCasting;
  bool get autoplay => _autoplay;
  bool get latinLyrics => _latinLyrics;
  String get streamQuality => _streamQuality;
  bool get skipNonMusic => _skipNonMusic;
  bool get skipSilence => _skipSilence;
  int get bufferSize => _bufferSize;
  int get songCacheMb => _songCacheMb;
  String get ytdlBaseUrl => _ytdlBaseUrl;
  bool get minimalBottomBar => _minimalBottomBar;
  bool get waveSeekBar => _waveSeekBar;
  bool get usbBitPerfect => _usbBitPerfect;
  bool get enableSearchHistory => _enableSearchHistory;
  List<String> get searchHistory => List.unmodifiable(_searchHistory);
  bool get isLoaded => _isLoaded;

  SettingsProvider() {
    load();
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _fontFamily = prefs.getString('font_family') ?? 'Google Sans Flex';
      _layoutMode = prefs.getString('layout_mode') ?? 'Auto';
      _enableGapless = prefs.getBool('enable_gapless') ?? true;
      _enableCrossfade = prefs.getBool('enable_crossfade') ?? false;
      _crossfadeDuration = prefs.getDouble('crossfade_duration') ?? 3.0;
      _enableReplayGain = prefs.getBool('enable_replay_gain') ?? true;
      _enableCasting = prefs.getBool('enable_casting') ?? true;
      _autoplay = prefs.getBool('autoplay') ?? true;
      _latinLyrics = prefs.getBool('latin_lyrics') ?? true;
      _streamQuality = prefs.getString('stream_quality') ?? 'high';
      _skipNonMusic = prefs.getBool('skip_non_music') ?? false;
      _skipSilence = prefs.getBool('skip_silence') ?? false;
      _bufferSize = prefs.getInt('buffer_size') ?? 2048;
      _songCacheMb = prefs.getInt('song_cache_mb') ?? 1024;
      SongCache.instance.load(_songCacheMb);
      _ytdlBaseUrl = prefs.getString('ytdl_base_url') ??
          'https://ytdl-wrapper.onrender.com';
      _minimalBottomBar = prefs.getBool('minimal_bottom_bar') ?? false;
      _waveSeekBar = prefs.getBool('wave_seek_bar') ?? false;
      _usbBitPerfect = prefs.getBool('usb_bit_perfect') ?? false;
      _enableSearchHistory = prefs.getBool('enable_search_history') ?? true;
      _searchHistory = prefs.getStringList('search_history') ?? [];
      _isLoaded = true;
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading settings: $e');
      _isLoaded = true;
      notifyListeners();
    }
  }

  Future<void> setFontFamily(String font) async {
    _fontFamily = font;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('font_family', font);
    notifyListeners();
  }

  Future<void> setLayoutMode(String value) async {
    _layoutMode = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('layout_mode', value);
    notifyListeners();
  }

  Future<void> setEnableGapless(bool value) async {
    _enableGapless = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('enable_gapless', value);
    notifyListeners();
  }

  Future<void> setEnableCrossfade(bool value) async {
    _enableCrossfade = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('enable_crossfade', value);
    notifyListeners();
  }

  Future<void> setCrossfadeDuration(double value) async {
    _crossfadeDuration = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('crossfade_duration', value);
    notifyListeners();
  }

  Future<void> setEnableReplayGain(bool value) async {
    _enableReplayGain = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('enable_replay_gain', value);
    notifyListeners();
  }

  Future<void> setEnableCasting(bool value) async {
    _enableCasting = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('enable_casting', value);
    notifyListeners();
  }

  Future<void> setAutoplay(bool value) async {
    _autoplay = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('autoplay', value);
    notifyListeners();
  }

  Future<void> setLatinLyrics(bool value) async {
    _latinLyrics = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('latin_lyrics', value);
    notifyListeners();
  }

  Future<void> setStreamQuality(String value) async {
    _streamQuality = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('stream_quality', value);
    notifyListeners();
  }

  Future<void> setSkipNonMusic(bool value) async {
    _skipNonMusic = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('skip_non_music', value);
    notifyListeners();
  }

  Future<void> setSkipSilence(bool value) async {
    _skipSilence = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('skip_silence', value);
    notifyListeners();
  }

  Future<void> setSongCacheMb(int value) async {
    _songCacheMb = value;
    SongCache.instance.setLimit(value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('song_cache_mb', value);
    notifyListeners();
  }

  Future<void> setBufferSize(int value) async {
    _bufferSize = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('buffer_size', value);
    notifyListeners();
  }

  Future<void> setYtdlBaseUrl(String url) async {
    _ytdlBaseUrl = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ytdl_base_url', url);
    notifyListeners();
  }

  Future<void> setWaveSeekBar(bool value) async {
    _waveSeekBar = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('wave_seek_bar', value);
    notifyListeners();
  }

  Future<void> setUsbBitPerfect(bool value) async {
    _usbBitPerfect = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('usb_bit_perfect', value);
    notifyListeners();
  }

  Future<void> setMinimalBottomBar(bool value) async {
    _minimalBottomBar = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('minimal_bottom_bar', value);
    notifyListeners();
  }

  // turning it off also forgets everything, thats what the toggle promises
  Future<void> setEnableSearchHistory(bool value) async {
    _enableSearchHistory = value;
    if (!value) _searchHistory = [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('enable_search_history', value);
    if (!value) await prefs.remove('search_history');
    notifyListeners();
  }

  Future<void> addSearchTerm(String query) async {
    if (!_enableSearchHistory) return;
    final q = query.trim();
    if (q.isEmpty) return;
    _searchHistory.removeWhere((e) => e.toLowerCase() == q.toLowerCase());
    _searchHistory.insert(0, q);
    if (_searchHistory.length > 15) {
      _searchHistory = _searchHistory.sublist(0, 15);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('search_history', _searchHistory);
    notifyListeners();
  }

  Future<void> removeSearchTerm(String query) async {
    _searchHistory.remove(query);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('search_history', _searchHistory);
    notifyListeners();
  }
}
