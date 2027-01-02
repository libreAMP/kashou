import 'package:flutter/material.dart';

import 'package:flutter_displaymode/flutter_displaymode.dart';

import 'utils/app_messenger.dart';
import 'utils/now_playing_modal.dart';
import 'utils/platform.dart';
import 'utils/sheet_scope.dart';
import 'utils/smooth_scroll.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' show VideoId;
import 'utils/toast.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_chrome_cast/flutter_chrome_cast.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'dart:convert';
import 'services/equalizer.dart';
import 'services/play_log.dart';
import 'services/player_widget.dart';
import 'services/usb_audio.dart';
import 'services/scrobbler.dart';
import 'services/subsonic.dart';
import 'services/desktop_audio_platform.dart';
import 'services/media_controls.dart';
import 'services/media_library.dart';
import 'services/tray_service.dart';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;

import 'models/track.dart';
import 'providers/audio_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/library_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/recommendation_provider.dart';
import 'services/ytmusic_service.dart';
import 'services/cast_service.dart';
import 'screens/splash_screen.dart';
import 'screens/home_screen.dart';
import 'screens/about_screen.dart';
import 'screens/library_screen.dart';
import 'screens/now_playing_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/stream_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/app_menu.dart';
import 'widgets/queue_sheet.dart';
import 'widgets/window_drag.dart';
import 'widgets/app_scaffold.dart';
import 'widgets/app_search_field.dart';
import 'widgets/tv_spot.dart';
import 'widgets/player_nav_bar.dart';
import 'widgets/transport_shortcuts.dart';
import 'widgets/tv_focus_ring.dart';

// nudge the wallpaper seed a bit each launch so it doesnt sit on one shade
final double _launchHue = Random().nextDouble() * 40 - 20;

Color _launchShift(Color c) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withHue((hsl.hue + _launchHue) % 360).toColor();
}

void _integrateLinuxDesktop() {
  if (!Platform.isLinux) return;
  try {
    final home = Platform.environment['HOME'];
    if (home == null) return;
    const id = 'com.libreamp.kashou';
    final exe = Platform.environment['APPIMAGE'] ?? Platform.resolvedExecutable;
    final exeDir = File(Platform.resolvedExecutable).parent.path;

    final appDir = Directory('$home/.local/share/applications');
    if (!appDir.existsSync()) appDir.createSync(recursive: true);

    for (final size in ['256x256', '512x512']) {
      final iconDir = Directory('$home/.local/share/icons/hicolor/$size/apps');
      if (!iconDir.existsSync()) iconDir.createSync(recursive: true);
      final iconDest = File('${iconDir.path}/$id.png');
      if (!iconDest.existsSync()) {
        var iconSrc = File('$exeDir/com.libreamp.kashou.png');
        if (!iconSrc.existsSync()) {
          iconSrc = File('$exeDir/data/flutter_assets/assets/icons/icon.png');
        }
        if (iconSrc.existsSync()) iconSrc.copySync(iconDest.path);
      }
    }

    final desktopFile = File('${appDir.path}/$id.desktop');
    if (!desktopFile.existsSync() || Platform.environment['APPIMAGE'] != null) {
      desktopFile.writeAsStringSync('''[Desktop Entry]
Type=Application
Name=Kashou
Comment=Music player with local library playback and YouTube streaming
Exec="$exe" %U
Icon=$id
Categories=Audio;Music;Player;AudioVideo;
Terminal=false
StartupWMClass=$id
''');
    }
  } catch (_) {}
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (lowMemory) {
    PaintingBinding.instance.imageCache.maximumSizeBytes = 40 << 20;
  }

  // just_audio has no desktop backend of its own, mpv fills in
  if (Platform.isLinux || Platform.isWindows) {
    DesktopAudioPlatform.ensureInitialized();
    await TrayService.instance.initialize();
  }
  if (Platform.isLinux) {
    _integrateLinuxDesktop();
  }
  Equalizer.instance.load().ignore();
  Subsonic.instance.load().ignore();
  Scrobbler.instance.load().ignore();

  if (Platform.isAndroid) {
    try {
      const channel = MethodChannel('com.libreamp.kashou/intent');
      tvDetected = await channel.invokeMethod<bool>('isTv') ?? false;
    } catch (_) {}
    if (!tvDetected) {
      FlutterDisplayMode.setHighRefreshRate().ignore();
    }
  }

  // chromecast only exists on mobile
  if (Platform.isIOS || Platform.isAndroid) {
    const appId = GoogleCastDiscoveryCriteria.kDefaultApplicationId;
    final GoogleCastOptions options;

    if (Platform.isIOS) {
      options = IOSGoogleCastOptions(
        GoogleCastDiscoveryCriteriaInitialize.initWithApplicationID(appId),
      );
    } else {
      options = GoogleCastOptionsAndroid(
        appId: appId,
      );
    }

    GoogleCastContext.instance.setSharedInstanceWithOptions(options);
    CastService.instance.initialize();
  }

  // no status/nav bars to tint on desktop
  if (!isDesktop) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
    );
  }

  LiquidGlassWidgets.initialize().ignore();
  runApp(
    LiquidGlassWidgets.wrap(
      adaptiveQuality: false,
      brightnessResolver: Theme.maybeBrightnessOf,
      // premium bleeds hidden tabs into the shared layer
      // near opaque like apple bars so bright edges dont leak a ring
      theme: GlassThemeData(
        light: GlassThemeVariant(
          settings: GlassThemeSettings.ios27Light.copyWith(
              rimLight: 0,
              rimShade: 0,
              glassColor: const Color(0xEBFDFDFE),
              thickness: 12,
              refractiveIndex: 1.1,
              lightAngle: 1.5708,
              lightIntensity: 0.75,
              ambientStrength: 0,
              blur: 8),
          quality: GlassQuality.standard,
        ),
        dark: GlassThemeVariant(
          settings: GlassThemeSettings.ios27Dark.copyWith(
              rimLight: 0,
              rimShade: 0,
              glassColor: const Color(0xEB262628),
              thickness: 12,
              refractiveIndex: 1.1,
              lightAngle: 1.5708,
              lightIntensity: 0.3,
              ambientStrength: 0,
              saturation: 1.2,
              blur: 8),
          quality: GlassQuality.standard,
        ),
      ),
      child: const KashouApp(),
    ),
  );
}

class KashouApp extends StatelessWidget {
  const KashouApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProxyProvider<SettingsProvider, AudioProvider>(
          create: (context) {
            final audio = AudioProvider(
              settingsProvider:
                  Provider.of<SettingsProvider>(context, listen: false),
            );
            MediaControls.instance.attach(audio);
            PlayLog.instance.attach(audio);
            PlayerWidget.instance.attach(audio);
            UsbAudio.instance.attach();
            return audio;
          },
          update: (context, settings, audio) {
            audio?.updateSettings(settings);
            return audio ?? AudioProvider(settingsProvider: settings);
          },
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) {
            final library = LibraryProvider();
            MediaLibrary.instance
                .attach(context.read<AudioProvider>(), library);
            return library;
          },
        ),
        ChangeNotifierProvider(
          create: (context) {
            final rec = RecommendationProvider(context.read<SettingsProvider>(),
                context.read<LibraryProvider>());
            context.read<AudioProvider>().updateRecommendationProvider(rec);
            return rec;
          },
        ),
      ],
      child: _ArtSeedWatcher(
        child: Consumer<ThemeProvider>(
          builder: (context, themeProvider, child) {
            applyLayout(
                context.select<SettingsProvider, String>((s) => s.layoutMode));
            final fontFamily =
                context.select<SettingsProvider, String>((s) => s.fontFamily);
            return DynamicColorBuilder(
              builder: (dynamic lightDynamic, dynamic darkDynamic) {
                final lightPrimary = lightDynamic?.primary as Color?;
                final darkPrimary = darkDynamic?.primary as Color?;

                ColorScheme lightColorScheme;
                ColorScheme darkColorScheme;

                final artSeed = themeProvider.artSeed;
                final seed =
                    themeProvider.themeSource == 'art' && artSeed != null
                        ? artSeed
                        : themeProvider.accentColor;
                if (themeProvider.themeSource == 'system' &&
                    lightPrimary != null &&
                    darkPrimary != null) {
                  lightColorScheme = ColorScheme.fromSeed(
                    seedColor: _launchShift(lightPrimary),
                    brightness: Brightness.light,
                  );
                  darkColorScheme = ColorScheme.fromSeed(
                    seedColor: _launchShift(darkPrimary),
                    brightness: Brightness.dark,
                  );
                } else {
                  lightColorScheme = ColorScheme.fromSeed(
                    seedColor: seed,
                    brightness: Brightness.light,
                  );
                  darkColorScheme = ColorScheme.fromSeed(
                    seedColor: seed,
                    brightness: Brightness.dark,
                  );
                }

                if (themeProvider.appearance == AppAppearance.liquidGlass) {
                  lightColorScheme = lightColorScheme.copyWith(
                    surface: const Color(0xFFF2F2F7),
                    surfaceContainerLowest: Colors.white,
                    surfaceContainerLow: Colors.white,
                    surfaceContainer: Colors.white,
                    surfaceContainerHigh: const Color(0xFFE9E9EE),
                    surfaceContainerHighest: const Color(0xFFE3E3E8),
                    onSurface: const Color(0xFF1C1C1E),
                    onSurfaceVariant: const Color(0xFF636368),
                    outlineVariant: const Color(0xFFD1D1D6),
                  );
                }

                if (themeProvider.appearance == AppAppearance.liquidGlass &&
                    isDesktop) {
                  darkColorScheme = darkColorScheme.copyWith(
                    surface: const Color(0xFF161618),
                    surfaceContainerLow: const Color(0xFF1C1C1E),
                    surfaceContainer: const Color(0xFF222224),
                    surfaceContainerHigh: const Color(0xFF2A2A2C),
                    surfaceContainerHighest: const Color(0xFF363638),
                  );
                }

                if (themeProvider.pureBlack) {
                  darkColorScheme = darkColorScheme.copyWith(
                    surface: Colors.black,
                    surfaceDim: Colors.black,
                    surfaceContainerLowest: Colors.black,
                    surfaceContainerLow: const Color(0xFF0C0C0C),
                  );
                }

                TextTheme getTextTheme(ColorScheme colorScheme) {
                  try {
                    final baseTheme = Typography.englishLike2021.apply(
                      displayColor: colorScheme.onSurface,
                      bodyColor: colorScheme.onSurface,
                      decorationColor: colorScheme.onSurface,
                    );

                    switch (fontFamily) {
                      case 'System':
                        return baseTheme;
                      case 'Google Sans Flex':
                        return GoogleFonts.googleSansFlexTextTheme(baseTheme);
                      case 'DM Sans':
                        return GoogleFonts.dmSansTextTheme(baseTheme);
                      case 'Manrope':
                        return GoogleFonts.manropeTextTheme(baseTheme);
                      case 'Inter':
                        return GoogleFonts.interTextTheme(baseTheme);
                      case 'Work Sans':
                        return GoogleFonts.workSansTextTheme(baseTheme);
                      case 'Roboto':
                        return GoogleFonts.robotoTextTheme(baseTheme);
                      case 'Poppins':
                        return GoogleFonts.poppinsTextTheme(baseTheme);
                      case 'Montserrat':
                        return GoogleFonts.montserratTextTheme(baseTheme);
                      case 'Lato':
                        return GoogleFonts.latoTextTheme(baseTheme);
                      case 'Nunito':
                        return GoogleFonts.nunitoTextTheme(baseTheme);
                      case 'Open Sans':
                        return GoogleFonts.openSansTextTheme(baseTheme);
                      case 'Raleway':
                        return GoogleFonts.ralewayTextTheme(baseTheme);
                      case 'Quicksand':
                        return GoogleFonts.quicksandTextTheme(baseTheme);
                      case 'Ubuntu':
                        return GoogleFonts.ubuntuTextTheme(baseTheme);
                      case 'Source Sans Pro':
                        return GoogleFonts.sourceSans3TextTheme(baseTheme);
                      case 'Playfair Display':
                        return GoogleFonts.playfairDisplayTextTheme(baseTheme);
                      case 'Merriweather':
                        return GoogleFonts.merriweatherTextTheme(baseTheme);
                      case 'Oswald':
                        return GoogleFonts.oswaldTextTheme(baseTheme);
                      case 'Bebas Neue':
                        return GoogleFonts.bebasNeueTextTheme(baseTheme);
                      case 'Pacifico':
                        return GoogleFonts.pacificoTextTheme(baseTheme);
                      case 'Lobster':
                        return GoogleFonts.lobsterTextTheme(baseTheme);
                      default:
                        return baseTheme;
                    }
                  } catch (e) {
                    return Typography.englishLike2021.apply(
                      displayColor: colorScheme.onSurface,
                      bodyColor: colorScheme.onSurface,
                      decorationColor: colorScheme.onSurface,
                    );
                  }
                }

                return MaterialApp(
                  title: 'Kashou',
                  scrollBehavior: const KashouScrollBehavior(),
                  navigatorKey: toastNavigatorKey,
                  scaffoldMessengerKey: appMessenger,
                  debugShowCheckedModeBanner: false,
                  themeMode: themeProvider.themeMode,
                  builder: (context, child) {
                    isTablet = isMobile &&
                        MediaQuery.sizeOf(context).shortestSide >= 600;
                    return MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        padding: isTv
                            ? const EdgeInsets.symmetric(
                                horizontal: 28, vertical: 27)
                            : isDesktop
                                ? EdgeInsets.only(top: titleStrip)
                                : null,
                        disableAnimations: themeProvider.reduceAnimations ||
                            MediaQuery.disableAnimationsOf(context),
                        navigationMode: isTv
                            ? NavigationMode.directional
                            : NavigationMode.traditional,
                        textScaler: isDesktop && usesLiquidGlass(context)
                            ? TextScaler.linear(
                                MediaQuery.textScalerOf(context).scale(1) *
                                    0.92)
                            : MediaQuery.textScalerOf(context),
                      ),
                      child: TvFocusRing(child: WindowDrag(child: child!)),
                    );
                  },
                  themeAnimationDuration:
                      Duration(milliseconds: isMobile ? 300 : 900),
                  themeAnimationCurve: Curves.easeInOutCubic,
                  theme: buildKashouTheme(
                    lightColorScheme,
                    getTextTheme(lightColorScheme),
                    appearance: themeProvider.appearance,
                  ),
                  darkTheme: buildKashouTheme(
                    darkColorScheme,
                    getTextTheme(darkColorScheme),
                    appearance: themeProvider.appearance,
                  ),
                  home: const SplashScreen(),
                  routes: {
                    '/welcome': (context) => const WelcomeScreen(),
                    '/home': (context) => const MainNavigationScreen(),
                    '/now-playing': (context) => const NowPlayingScreen(),
                    '/settings': (context) => const SettingsScreen(),
                    '/about': (context) => const AboutScreen(),
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _ArtSeedWatcher extends StatefulWidget {
  const _ArtSeedWatcher({required this.child});

  final Widget child;

  @override
  State<_ArtSeedWatcher> createState() => _ArtSeedWatcherState();
}

class _ArtSeedWatcherState extends State<_ArtSeedWatcher> {
  Uint8List? _last;

  @override
  Widget build(BuildContext context) {
    final art = context
        .select<AudioProvider, Uint8List?>((p) => p.currentTrack?.albumArt);
    final source = context.select<ThemeProvider, String>((p) => p.themeSource);
    if ((source == 'art' || isDesktop) &&
        art != null &&
        !identical(art, _last)) {
      _last = art;
      _compute(art);
    }
    return widget.child;
  }

  Future<void> _compute(Uint8List bytes) async {
    final color = await dominantColor(bytes);
    if (color != null && mounted) {
      context.read<ThemeProvider>().setArtSeed(color);
    }
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with SingleTickerProviderStateMixin {
  int _selectedIndex = 0;
  bool _showMiniPlayer = true;
  late final AnimationController _sheetController;
  bool _sheetOpen = false;
  bool _covered = false;
  final _visited = <int>{};
  bool get _isSheetOpen => _sheetOpen;
  final _rail = FocusNode();

  static const List<Widget> _screens = [
    StreamScreen(),
    HomeScreen(),
    LibraryScreen()
  ];

  @override
  void initState() {
    super.initState();
    _sheetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    // root PopScope reads this field
    _sheetController.addListener(() {
      final open = _sheetController.value > 0.05;
      final covered = _sheetController.value == 1;
      if (open == _sheetOpen && covered == _covered) return;
      setState(() {
        _sheetOpen = open;
        _covered = covered;
      });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final audioProvider = Provider.of<AudioProvider>(context, listen: false);
      audioProvider.addListener(_onAudioProviderChange);
    });
    if (isMobile) {
      const channel = MethodChannel('com.libreamp.kashou/intent');
      channel.setMethodCallHandler((call) async {
        if (call.method == 'link' && call.arguments is String) {
          _handleLink(call.arguments as String);
        }
        return null;
      });
      channel.invokeMethod<String>('consumeLink').then((link) {
        if (link != null && mounted) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _handleLink(link));
        }
      });
    }
  }

  void _handleLink(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (uri.scheme == 'kashou') {
      final query = uri.queryParameters['q'] ?? '';
      MediaLibrary.instance.playSearch(query).then((ok) {
        if (!ok) showToast('Couldnt find $query');
      });
      return;
    }
    final id = VideoId.parseVideoId(url);
    final list = uri.queryParameters['list'];
    if (id != null && id.isNotEmpty) {
      setState(() => _selectedIndex = 0);
      final watch = 'https://www.youtube.com/watch?v=$id';
      Provider.of<AudioProvider>(context, listen: false).playTrack(Track(
        id: id,
        title: 'YouTube link',
        artist: '',
        album: '',
        path: watch,
        sourceUrl: watch,
        duration: Duration.zero,
      ));
      _fillLinkMeta(id, watch);
    } else if (list != null && list.isNotEmpty) {
      _importPlaylistLink(list);
    }
  }

  Future<void> _fillLinkMeta(String id, String watch) async {
    try {
      final resp = await http.get(Uri.parse(
          'https://www.youtube.com/oembed?url=${Uri.encodeComponent(watch)}&format=json'));
      if (resp.statusCode != 200 || !mounted) return;
      final j = jsonDecode(resp.body) as Map<String, dynamic>;
      final author = j['author_name'] as String? ?? '';
      final title = j['title'] as String? ?? '';
      if (author.isEmpty && title.isEmpty) return;
      final audio = Provider.of<AudioProvider>(context, listen: false);
      final current = audio.currentTrack;
      if (current == null || current.id != id) return;
      audio.updateTrackMetadata(current.copyWith(
        artist: author.isEmpty ? current.artist : author,
        title: title.isEmpty ? current.title : title,
      ));
    } catch (_) {}
  }

  Future<void> _importPlaylistLink(String list) async {
    // resolve both before the first await so neither crosses an async gap
    final library = Provider.of<LibraryProvider>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);

    const ytm = YtMusicService();
    showToast('Importing playlist');
    final songs = await ytm.getPlaylistSongs(list);
    if (!mounted) return;
    if (songs.isEmpty) return showToast('Couldnt import that playlist');
    final name = await ytm.getPlaylistTitle(list) ?? 'YouTube import';
    final cover = await ytm.getPlaylistThumb(list);
    if (!mounted) return;
    await library.importPlaylist(
      name,
      [
        for (final s in songs) Track.fromVideo(s),
      ],
      coverImage: cover,
    );
    messenger.showSnackBar(
      SnackBar(content: Text('Imported $name')),
    );
  }

  @override
  void dispose() {
    _sheetController.dispose();
    _rail.dispose();
    final audioProvider = Provider.of<AudioProvider>(context, listen: false);
    audioProvider.removeListener(_onAudioProviderChange);
    super.dispose();
  }

  void _onAudioProviderChange() {
    final audioProvider = Provider.of<AudioProvider>(context, listen: false);
    if (audioProvider.currentTrack != null && !_showMiniPlayer) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      setState(() {
        _showMiniPlayer = true;
      });
    }
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  Future<void> _dismissMiniPlayer() async {
    final audio = Provider.of<AudioProvider>(context, listen: false);
    final queue = List.of(audio.queue);
    final index = audio.currentIndex;
    final at = audio.position;
    setState(() => _showMiniPlayer = false);
    await audio.stop();
    if (!mounted) return;
    setState(() => _showMiniPlayer = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Text('Player closed'),
      persist: false,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () {
          audio.restoreQueue(queue, index, at);
          if (mounted) setState(() => _showMiniPlayer = true);
        },
      ),
    ));
  }

  void _openNowPlaying({bool lyrics = false}) {
    if (isWideLayout) {
      setState(() {
        _showMiniPlayer = false;
      });
      openNowPlaying(context, lyrics: lyrics).whenComplete(() {
        if (!mounted) return;
        setState(() {
          _showMiniPlayer = true;
        });
      });
      return;
    }
    _settlePlayer(1);
  }

  void _collapseNowPlaying() => _settlePlayer(0);

  void _settlePlayer(double target, [double velocity = 0]) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _sheetController.value = target;
      return;
    }
    _sheetController.animateWith(SpringSimulation(
      SpringDescription.withDampingRatio(mass: 1, stiffness: 380),
      _sheetController.value,
      target,
      -velocity / MediaQuery.sizeOf(context).height,
      snapToEnd: true,
    ));
  }

  void _dragPlayer(double dy) {
    final screenH = MediaQuery.of(context).size.height;
    if (screenH <= 0) return;
    _sheetController.value =
        (_sheetController.value - dy / screenH).clamp(0.0, 1.0);
  }

  void _onPlayerExpandDragEnd(double velocity) => _settlePlayer(
      velocity < -300 || _sheetController.value > 0.35 ? 1 : 0, velocity);

  void _onNowPlayingCollapseDragEnd(double velocity) => _settlePlayer(
      velocity > 300 || _sheetController.value < 0.65 ? 0 : 1, velocity);

  void _openSearch() {
    streamSearching.value = true;
    _onItemTapped(0);
    WidgetsBinding.instance.addPostFrameCallback((_) => searchAsked.value++);
  }

  void _nudgeVolume(double by) {
    final audio = context.read<AudioProvider>();
    audio.setMasterVolume(audio.masterVolume + by);
  }

  VoidCallback _fromPage(VoidCallback run) => () {
        Navigator.of(context).popUntil((r) => r is PageRoute);
        run();
      };

  VoidCallback _fromHome(VoidCallback run) => () {
        Navigator.of(context).popUntil((r) => r.isFirst);
        run();
      };

  Widget _buildTv(Widget body, Widget rail, Widget dock, bool hasTrack) {
    return ListenableBuilder(
      listenable: Listenable.merge([_rail, streamSearching]),
      builder: (context, child) {
        final searching = _selectedIndex == 0 && streamSearching.value;
        return PopScope(
          canPop: _rail.hasFocus && !searching,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop || searching) return;
            _rail.traversalDescendants.first.requestFocus();
          },
          child: child!,
        );
      },
      child: MediaQuery.removePadding(
        context: context,
        removeLeft: true,
        removeTop: true,
        removeRight: true,
        removeBottom: true,
        child: AppScaffold(
          resizeToAvoidBottomInset: false,
          toastGap: hasTrack ? 116 : 27,
          body: Stack(
            children: [
              const Positioned.fill(child: SpotBackdrop()),
              Positioned.fill(
                left: 92,
                top: 27,
                right: 28,
                bottom: hasTrack ? 104 : 0,
                child: body,
              ),
              Positioned(left: 112, right: 48, bottom: 20, child: dock),
              Positioned(left: 0, top: 0, bottom: 0, child: rail),
            ],
          ),
        ),
      ),
    );
  }

  static const List<NavItem> _navItems = [
    NavItem(
      Icons.music_note_outlined,
      Icons.music_note,
      'Stream',
    ),
    NavItem(Icons.folder_outlined, Icons.folder, 'Local'),
    NavItem(
      Icons.library_music_outlined,
      Icons.library_music,
      'Library',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final hasTrack =
        context.select<AudioProvider, bool>((a) => a.currentTrack != null);
    _visited.add(_selectedIndex);
    final body = IndexedStack(
      index: _selectedIndex,
      children: [
        for (var i = 0; i < _screens.length; i++)
          AnimatedOpacity(
            opacity: i == _selectedIndex ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            child: TickerMode(
              enabled: i == _selectedIndex,
              child:
                  _visited.contains(i) ? _screens[i] : const SizedBox.expand(),
            ),
          ),
      ],
    );

    if (isWideLayout) {
      final rail = PlayerNavRail(
        items: _navItems,
        selectedIndex: _selectedIndex,
        onDestinationSelected: _onItemTapped,
        onSearch: _openSearch,
        focusNode: _rail,
      );
      final page = MediaQuery.removePadding(
        context: context,
        removeTop: isDesktop,
        child: body,
      );
      final dock = Consumer<AudioProvider>(
        builder: (context, audioProvider, child) {
          final route = ModalRoute.of(context);
          final isModalOpen = route != null && !route.isFirst;
          final hasPlayer = audioProvider.currentTrack != null &&
              _showMiniPlayer &&
              !isModalOpen;
          return PlayerDockBar(
            hasPlayer: hasPlayer,
            onPlayerTap: _openNowPlaying,
            onPlayerDismiss: _dismissMiniPlayer,
          );
        },
      );
      if (isTv) return _buildTv(body, rail, dock, hasTrack);
      final scaffold = AppScaffold(
        resizeToAvoidBottomInset: false,
        toastGap: hasTrack ? 92 : 10,
        body: usesLiquidGlass(context)
            ? Row(
                textDirection: TextDirection.rtl,
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(child: page),
                        Positioned(left: 0, right: 0, bottom: 0, child: dock),
                      ],
                    ),
                  ),
                  rail,
                ],
              )
            : Column(
                children: [
                  Expanded(
                    child: Row(
                      textDirection: TextDirection.rtl,
                      children: [
                        Expanded(child: ArtWash(child: page)),
                        rail,
                      ],
                    ),
                  ),
                  dock,
                ],
              ),
      );
      if (!isDesktop) return scaffold;
      final audio = context.read<AudioProvider>();
      void toggle() {
        if (audio.currentTrack != null) audio.togglePlayPause();
      }

      return AppMenu(
        menus: {
          'Playback': [
            ('Play or pause', null, toggle),
            ('Next', null, audio.skipNext),
            ('Previous', null, audio.skipPrevious),
            ('Volume up', null, () => _nudgeVolume(0.1)),
            ('Volume down', null, () => _nudgeVolume(-0.1)),
            (
              'Queue',
              commandKey(LogicalKeyboardKey.keyU, alt: true),
              _fromPage(() => showQueue(context))
            ),
            (
              'Full player',
              commandKey(LogicalKeyboardKey.keyF, shift: true),
              _fromPage(() {
                if (audio.currentTrack != null) _openNowPlaying();
              })
            ),
          ],
          'Go': [
            (
              'Search',
              commandKey(LogicalKeyboardKey.keyF),
              _fromHome(_openSearch)
            ),
            for (final (i, key) in const [
              LogicalKeyboardKey.digit1,
              LogicalKeyboardKey.digit2,
              LogicalKeyboardKey.digit3,
            ].indexed)
              (
                _navItems[i].label,
                commandKey(key),
                _fromHome(() => _onItemTapped(i))
              ),
            (
              'Settings',
              commandKey(LogicalKeyboardKey.comma),
              _fromHome(() => Navigator.of(context).pushNamed('/settings'))
            ),
          ],
        },
        child: TransportShortcuts(
          onToggle: toggle,
          onNext: audio.skipNext,
          onPrevious: audio.skipPrevious,
          onVolume: _nudgeVolume,
          child: scaffold,
        ),
      );
    }

    final screenHeight = MediaQuery.of(context).size.height;

    return PopScope(
      canPop: !_isSheetOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _collapseNowPlaying();
      },
      child: SheetScope(
        open: _isSheetOpen,
        child: AppScaffold(
          resizeToAvoidBottomInset: false,
          extendBody: true,
          toastGap: hasTrack ? 156 : 82,
          body: Stack(
            children: [
              Offstage(
                offstage: _covered,
                child: TickerMode(enabled: !_covered, child: body),
              ),
              AnimatedBuilder(
                animation: _sheetController,
                child: NowPlayingScreen(
                  onCollapse: _collapseNowPlaying,
                  onCollapseDragUpdate: _dragPlayer,
                  onCollapseDragEnd: _onNowPlayingCollapseDragEnd,
                ),
                builder: (context, player) {
                  final t = _sheetController.value;
                  if (t == 0) return const SizedBox.shrink();
                  final mq = MediaQuery.of(context);
                  return Transform.translate(
                    offset: Offset(0, (1.0 - t) * screenHeight),
                    child: RepaintBoundary(
                      child: MediaQuery(
                        data: mq.copyWith(padding: mq.viewPadding),
                        child: SizedBox(
                          height: screenHeight,
                          width: mq.size.width,
                          child: player,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          bottomNavigationBar: AnimatedBuilder(
            animation: _sheetController,
            builder: (context, child) {
              final t = _sheetController.value;
              if (t >= 1.0) return const SizedBox.shrink();
              return Transform.translate(
                offset: Offset(0, t * 140),
                child: Opacity(
                  opacity: (1.0 - t * 2.5).clamp(0.0, 1.0),
                  child: IgnorePointer(
                    ignoring: t > 0.1,
                    child: child,
                  ),
                ),
              );
            },
            child: Selector<AudioProvider, bool>(
              selector: (_, audio) => audio.currentTrack != null,
              builder: (context, hasTrack, child) {
                final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
                if (keyboardHeight > 0) return const SizedBox.shrink();
                final route = ModalRoute.of(context);
                final isModalOpen = route != null && !route.isFirst;
                final hasPlayer = hasTrack && _showMiniPlayer && !isModalOpen;
                return PlayerNavBar(
                  items: _navItems,
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _onItemTapped,
                  hasPlayer: hasPlayer,
                  onPlayerTap: _openNowPlaying,
                  onPlayerDismiss: _dismissMiniPlayer,
                  onPlayerExpandDragUpdate: _dragPlayer,
                  onPlayerExpandDragEnd: _onPlayerExpandDragEnd,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
