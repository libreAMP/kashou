import 'dart:io';

import 'package:flutter/material.dart';
import '../widgets/adaptive_controls.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/library_provider.dart';
import '../providers/settings_provider.dart';
import '../screens/about_screen.dart';
import '../screens/downloads_screen.dart';
import '../screens/personalization_screen.dart';
import '../screens/recap_screen.dart';
import '../screens/scrobble_screen.dart';
import '../screens/server_screen.dart';
import '../screens/youtube_history_screen.dart';
import '../theme/app_theme.dart';
import '../utils/platform.dart';
import '../widgets/m3e_list.dart';
import '../widgets/m3e_select.dart';
import '../widgets/page_frame.dart';
import '../widgets/settings_tiles.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_icon.dart';
import '../providers/audio_provider.dart';
import '../providers/theme_provider.dart';
import '../services/backup.dart';
import '../services/equalizer.dart';
import '../services/song_cache.dart';
import '../services/usb_audio.dart';
import '../utils/toast.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const EdgeInsets _panePadding = EdgeInsets.fromLTRB(4, 0, 4, 32);

  int _category = 0;

  static const List<(String, IconData)> _categories = [
    ('Personalization', Icons.brush_outlined),
    ('Library', Icons.folder_outlined),
    ('Audio', Icons.music_note),
    ('Online', Icons.cloud_outlined),
    ('About', Icons.info_outline),
  ];

  @override
  Widget build(BuildContext context) {
    final sections = _buildSections(context);

    if (isTv || isDesktop && MediaQuery.sizeOf(context).width >= 720) {
      return BarPage(
        title: 'Settings',
        maxWidth: 960,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: isTv ? 300 : 230,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                children: [
                  for (var i = 0; i < _categories.length; i++) ...[
                    if (i > 0) const SizedBox(height: 2),
                    _buildCategoryTile(i),
                  ],
                ],
              ),
            ),
            Expanded(
              key: ValueKey(_category),
              child: _buildPane(sections),
            ),
          ],
        ),
      );
    }

    return PageFrame(
      title: 'Settings',
      slivers: [
        SliverList(
          delegate: SliverChildListDelegate([
            ...sections,
            SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom),
          ]),
        ),
      ],
    );
  }

  Widget _buildCategoryTile(int index) {
    final (label, icon) = _categories[index];
    final selected = _category == index;
    final scheme = Theme.of(context).colorScheme;
    return M3EListRow(
      label: label,
      leading: AppIcon(
        icon,
        color: selected ? scheme.onSecondaryContainer : scheme.onSurface,
      ),
      selected: selected,
      slot: index,
      count: _categories.length,
      onTap: () => setState(() => _category = index),
    );
  }

  Widget _buildPane(List<Widget> sections) {
    // personalization gets its own pane while the rest map to a section
    if (_category == 0) {
      return const Padding(
        padding: _panePadding,
        child: PersonalizationContent(),
      );
    }
    if (_category == 4) {
      return const Padding(
        padding: _panePadding,
        child: SingleChildScrollView(child: AboutContent()),
      );
    }

    final section = switch (_category) {
      1 => sections[1],
      2 => sections[2],
      3 => sections[3],
      _ => sections[4],
    };

    return SingleChildScrollView(
      padding: _panePadding,
      child: section,
    );
  }

  List<Widget> _buildSections(BuildContext context) {
    return [
      SettingsSection(
        title: 'Appearance',
        children: [
          ListTile(
            leading: const AppIcon(Icons.palette_outlined),
            title: const Text('Personalization'),
            subtitle: const Text('Theme, colors, and fonts'),
            trailing: const AppIcon(Icons.chevron_right),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const PersonalizationScreen(),
                ),
              );
            },
          ),
        ],
      ),
      SettingsSection(
        title: 'Library',
        children: [
          ListTile(
            leading: const AppIcon(Icons.folder_outlined),
            title: const Text('Music Folders'),
            subtitle: const Text('Manage custom music locations'),
            trailing: const AppIcon(Icons.chevron_right),
            onTap: () {
              _showMusicFoldersDialog(context);
            },
          ),
          ListTile(
            leading: const AppIcon(Icons.refresh),
            title: const Text('Rescan Library'),
            subtitle: const Text('Scan for new music files'),
            onTap: () {
              context.read<LibraryProvider>().scanLibrary(force: true);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Rescanning library...')),
              );
            },
          ),
          ListTile(
            leading: const AppIcon(Icons.save_alt_rounded),
            title: const Text('Back up'),
            subtitle: const Text('Playlists, likes, equalizer and settings'),
            onTap: _backUp,
          ),
          ListTile(
            leading: const AppIcon(Icons.settings_backup_restore_rounded),
            title: const Text('Restore'),
            subtitle: const Text('Bring back a Kashou backup'),
            onTap: _restore,
          ),
        ],
      ),
      Consumer<SettingsProvider>(
        builder: (context, settings, child) => SettingsSection(
          title: 'Audio',
          children: [
            SettingsSwitchTile(
              icon: Icons.music_note,
              title: 'Gapless Playback',
              subtitle: 'No gaps between tracks',
              value: settings.enableGapless,
              onChanged: settings.setEnableGapless,
            ),
            SettingsSwitchTile(
              icon: Icons.animation,
              title: 'Crossfade',
              subtitle: 'Fade between tracks',
              value: settings.enableCrossfade,
              onChanged: settings.setEnableCrossfade,
            ),
            if (settings.enableCrossfade)
              ListTile(
                leading: const SizedBox(width: 40),
                title: const Text('Crossfade Duration'),
                subtitle: SliderTheme(
                  data: m3eSliderTheme(context),
                  child: AppSlider(
                    value: settings.crossfadeDuration,
                    min: 1,
                    max: 10,
                    label: '${settings.crossfadeDuration.toInt()}s',
                    onChanged: settings.setCrossfadeDuration,
                  ),
                ),
              ),
            SettingsSwitchTile(
              icon: Icons.volume_up,
              title: 'Replay Gain',
              subtitle: 'Normalize volume across tracks',
              value: settings.enableReplayGain,
              onChanged: settings.setEnableReplayGain,
            ),
            if (Platform.isAndroid)
              SettingsSwitchTile(
                icon: Icons.fast_forward_rounded,
                title: 'Skip silence',
                subtitle: 'Jump over quiet parts in songs',
                value: settings.skipSilence,
                onChanged: settings.setSkipSilence,
              ),
            ListenableBuilder(
              listenable: UsbAudio.instance,
              builder: (_, __) => !UsbAudio.instance.supported
                  ? const SizedBox.shrink()
                  : SettingsSwitchTile(
                      icon: Icons.usb_rounded,
                      title:
                          Platform.isIOS ? 'Hi-res USB DAC' : 'Bit-perfect USB',
                      subtitle: UsbAudio.instance.status,
                      value: settings.usbBitPerfect,
                      onChanged: _setBitPerfect,
                    ),
            ),
            SettingsSwitchTile(
              icon: Icons.content_cut_rounded,
              title: 'Skip non-music parts',
              subtitle: 'Uses SponsorBlock on YouTube songs',
              value: settings.skipNonMusic,
              onChanged: settings.setSkipNonMusic,
            ),
            ListTile(
              leading: const AppIcon(Icons.data_saver_on_rounded),
              title: const Text('Streaming quality'),
              subtitle: const Text('Auto goes low on mobile data'),
              trailing: M3ESelect<String>(
                value: settings.streamQuality,
                labelOf: (value) => switch (value) {
                  'auto' => 'Auto',
                  'low' => 'Low',
                  _ => 'High',
                },
                items: const ['auto', 'high', 'low'],
                onChanged: settings.setStreamQuality,
              ),
            ),
            ListTile(
              leading: const AppIcon(Icons.offline_bolt_rounded),
              title: const Text('Song cache'),
              subtitle: ListenableBuilder(
                listenable: SongCache.instance,
                builder: (_, __) => Text(switch (SongCache.instance.count) {
                  0 => 'Replays use no data',
                  1 => '1 song ready to replay without data',
                  final n => '$n songs ready to replay without data',
                }),
              ),
              trailing: M3ESelect<int>(
                value: settings.songCacheMb,
                labelOf: (value) => value == 0 ? 'Off' : '${value ~/ 1024} GB',
                items: const [0, 1024, 2048, 5120],
                onChanged: settings.setSongCacheMb,
              ),
            ),
            ListTile(
              leading: const AppIcon(Icons.tune),
              title: const Text('Audio Buffer'),
              subtitle:
                  const Text('Stream cache duration, applies on next launch'),
              trailing: M3ESelect<int>(
                value: settings.bufferSize,
                labelOf: (value) => switch (value) {
                  1024 => '20s (Fast)',
                  4096 => '120s (High cache)',
                  _ => '50s (Standard)',
                },
                items: const [1024, 2048, 4096],
                onChanged: settings.setBufferSize,
              ),
            ),
          ],
        ),
      ),
      Consumer<SettingsProvider>(
        builder: (context, settings, child) => SettingsSection(
          title: 'Online Features',
          children: [
            SettingsSwitchTile(
              icon: Icons.history_rounded,
              title: 'Search history',
              subtitle: 'Remember what you search on Stream',
              value: settings.enableSearchHistory,
              onChanged: settings.setEnableSearchHistory,
            ),
            if (!isDesktop) ...[
              SettingsSwitchTile(
                icon: Icons.cast,
                title: 'Casting',
                subtitle: 'Chromecast support',
                value: settings.enableCasting,
                onChanged: settings.setEnableCasting,
              ),
            ],
            SettingsSwitchTile(
              icon: Icons.all_inclusive_rounded,
              title: 'Autoplay',
              subtitle: 'Keep going with similar songs when the queue ends',
              value: settings.autoplay,
              onChanged: settings.setAutoplay,
            ),
            SettingsSwitchTile(
              icon: Icons.translate_rounded,
              title: 'Lyrics in English letters',
              subtitle: 'Shown under Hindi, Punjabi, Japanese and Korean lines',
              value: settings.latinLyrics,
              onChanged: settings.setLatinLyrics,
            ),
            ListTile(
              leading: const AppIcon(Icons.dns_rounded),
              title: const Text('Music server'),
              subtitle: const Text('Navidrome and other Subsonic servers'),
              trailing: const AppIcon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ServerScreen()),
              ),
            ),
            ListTile(
              leading: const AppIcon(Icons.bar_chart_rounded),
              title: const Text('Recap'),
              subtitle: const Text('Your top songs and artists each month'),
              trailing: const AppIcon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RecapScreen()),
              ),
            ),
            ListTile(
              leading: const AppIcon(Icons.sync_rounded),
              title: const Text('Scrobbling'),
              subtitle: const Text('Last.fm and ListenBrainz'),
              trailing: const AppIcon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ScrobbleScreen()),
              ),
            ),
            ListTile(
              leading: const AppIcon(Icons.history_rounded),
              title: const Text('Stream History'),
              subtitle: const Text('Recently played online tracks'),
              trailing: const AppIcon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const YoutubeHistoryScreen()),
              ),
            ),
            ListTile(
              leading: const AppIcon(Icons.download_rounded),
              title: const Text('Downloads'),
              subtitle: const Text('Downloaded tracks and cache'),
              trailing: const AppIcon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DownloadsScreen()),
              ),
            ),
          ],
        ),
      ),
      SettingsSection(
        title: 'About',
        children: [
          ListTile(
            leading: const AppIcon(Icons.info_outline),
            title: const Text('About Kashou'),
            subtitle: const Text('Contributors, source code and licenses'),
            trailing: const AppIcon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AboutScreen()),
            ),
          ),
        ],
      ),
    ];
  }

  Future<void> _backUp() async {
    try {
      final day = DateTime.now().toIso8601String().substring(0, 10);
      final saved = await FilePicker.saveFile(
        fileName: 'kashou-$day.kashou',
        bytes: await createBackup(),
      );
      if (saved != null) showToast('Backup saved');
    } catch (e) {
      debugPrint('Backup failed: $e');
      showToast('Couldnt save the backup');
    }
  }

  Future<void> _setBitPerfect(bool on) async {
    final settings = context.read<SettingsProvider>();
    final ok = !on ||
        Platform.isIOS ||
        await showAppDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Turn your DAC down first'),
                content: const Text('Songs go to the DAC at full level and '
                    'the volume keys may stop working. The equalizer and '
                    'Replay Gain are skipped while it plays this way.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Turn on'),
                  ),
                ],
              ),
            ) ==
            true;
    if (ok) await settings.setUsbBitPerfect(on);
  }

  Future<void> _restore() async {
    final Backup backup;
    try {
      final picked = await FilePicker.pickFiles();
      final path = picked.isEmpty ? null : picked.single.path;
      if (path == null) return;
      backup = await readBackup(await File(path).readAsBytes());
    } catch (_) {
      return showToast('Thats not a Kashou backup');
    }
    if (!mounted) return;
    final info = describeBackup(backup);
    final day = MaterialLocalizations.of(context).formatMediumDate(info.at);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore this backup?'),
        content: Text('From $day with ${info.playlists} playlists, '
            '${info.liked} liked songs and ${info.plays} plays. '
            'It replaces what is in Kashou now. Logins are not included.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final reload = [
      context.read<LibraryProvider>().reload,
      context.read<AudioProvider>().reloadHistory,
      context.read<SettingsProvider>().load,
      context.read<ThemeProvider>().load,
      Equalizer.instance.reload,
    ];
    try {
      await restoreBackup(backup);
      showToast('Backup restored');
    } catch (e) {
      debugPrint('Restore failed: $e');
      showToast('Couldnt restore everything');
    }
    for (final load in reload) {
      await load();
    }
  }

  void _showMusicFoldersDialog(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final customPaths = prefs.getStringList('custom_music_paths') ?? [];

    if (!context.mounted) return;

    showAppDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Music Folders',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
        ),
        content: SizedBox(
          width: isDesktop ? 480 : double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (customPaths.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text('No custom folders added'),
                )
              else
                ...customPaths.map((path) => ListTile(
                      leading: const AppIcon(Icons.folder),
                      title: Text(path),
                      trailing: IconButton(
                        icon: const AppIcon(Icons.delete),
                        tooltip: 'Remove folder',
                        onPressed: () async {
                          final navigator = Navigator.of(context);
                          customPaths.remove(path);
                          await prefs.setStringList(
                              'custom_music_paths', customPaths);
                          navigator.pop();
                          // the builder's context is unmounted after pop, so
                          // reopen from the screen's own context instead
                          if (context.mounted) {
                            _showMusicFoldersDialog(context);
                          }
                        },
                      ),
                    )),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () async {
              String? selectedDirectory = await FilePicker.getDirectoryPath();

              if (selectedDirectory != null) {
                customPaths.add(selectedDirectory);
                await prefs.setStringList('custom_music_paths', customPaths);
                if (context.mounted) {
                  Navigator.pop(context);
                  _showMusicFoldersDialog(context);
                }
              }
            },
            icon: const AppIcon(Icons.add),
            label: const Text('Add Folder'),
          ),
        ],
      ),
    );
  }
}
