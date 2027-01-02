import 'dart:async';
import 'package:flutter/material.dart';
import '../widgets/app_scaffold.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/audio_provider.dart';
import '../providers/library_provider.dart';
import '../services/permission_service.dart';
import '../services/audio_service.dart';
import '../theme/shapes.dart';
import '../utils/platform.dart';
import '../widgets/loading_indicator.dart';
import '../widgets/app_icon.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _badgePop;
  late Animation<double> _badgeSpin;
  late Animation<double> _kaUntwist;
  late Animation<double> _wordFade;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(milliseconds: 1600),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.35)));
    _badgePop = Tween<double>(begin: 0.6, end: 1.0).animate(CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.72, curve: Curves.elasticOut)));
    _badgeSpin = Tween<double>(begin: -0.14, end: 0.0).animate(CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.7, curve: Curves.easeOutCubic)));
    _kaUntwist = Tween<double>(begin: 0.09, end: 0.0).animate(CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.28, 1.0, curve: Curves.easeOutBack)));
    _wordFade = Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _controller, curve: const Interval(0.55, 0.9)));

    _controller.forward();
    _initialize();
  }

  Future<void> _initialize() async {
    // grab the navigator + library provider before the first await so no
    // BuildContext is used across an async gap
    final navigator = Navigator.of(context);
    final libraryProvider = Provider.of<LibraryProvider>(
      context,
      listen: false,
    );
    final audio = Provider.of<AudioProvider>(context, listen: false);
    void route(String name) => navigator.pushReplacementNamed(name);

    try {
      await Future.delayed(const Duration(milliseconds: 1600));

      if (!mounted) return;

      final prefs = await SharedPreferences.getInstance();
      final hasSeenWelcome = prefs.getBool('has_seen_welcome') ?? false;

      // welcome asks for permissions itself on first run
      if (!hasSeenWelcome) {
        if (!mounted) return;
        route('/welcome');
        return;
      }

      await PermissionService.checkStoragePermission();
      await _initializeAudioService();
      await audio.restoreSession(libraryProvider.allTracks);
      // Start library scan
      unawaited(libraryProvider.scanLibrary(force: true, quick: true));
      if (mounted) route('/home');
    } catch (e) {
      debugPrint('Error during initialization: $e');
      if (mounted) {
        route('/home');
      }
    }
  }

  Future<void> _initializeAudioService() async {
    try {
      await AudioPlayerService.initialize();
    } catch (e) {
      debugPrint('Error initializing audio service: $e');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    // scale the brand mark up a touch on roomy desktop windows
    final badgeSize = isDesktop ? 200.0 : 168.0;
    final badgePadding = isDesktop ? 45.0 : 38.0;

    return AppScaffold(
      backgroundColor: scheme.surface,
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ScaleTransition(
                scale: _badgePop,
                child: SizedBox(
                  width: badgeSize,
                  height: badgeSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      RotationTransition(
                        turns: _badgeSpin,
                        child: Material(
                          color: scheme.primaryContainer,
                          shape: const WavyCircleBorder(),
                          child: const SizedBox.expand(),
                        ),
                      ),
                      // ka untwists from a tilt to upright, a beat after the badge
                      RotationTransition(
                        turns: _kaUntwist,
                        child: Padding(
                          padding: EdgeInsets.all(badgePadding),
                          child: Image.asset(
                            dark
                                ? 'assets/images/ka_mark_light_ink.png'
                                : 'assets/images/ka_mark_dark_ink.png',
                            errorBuilder: (context, error, stackTrace) =>
                                AppIcon(
                              Icons.music_note_rounded,
                              size: 64,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              FadeTransition(
                opacity: _wordFade,
                child: Text(
                  'kashou',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                        color: scheme.onSurface,
                      ),
                ),
              ),
              // desktop first-run scans can take a moment; show a subtle
              // busy hint since there is no touch affordance to wait on
              if (isDesktop) ...[
                const SizedBox(height: 32),
                FadeTransition(
                  opacity: _wordFade,
                  child: KashouLoader(
                    size: 28,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
