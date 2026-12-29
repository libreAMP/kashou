import 'dart:io';

import 'package:flutter/material.dart';
import '../widgets/adaptive_controls.dart';
import '../widgets/app_scaffold.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/settings_provider.dart';
import '../screens/about_screen.dart';
import '../screens/downloads_screen.dart';
import '../screens/personalization_screen.dart';
import '../screens/youtube_history_screen.dart';
import '../theme/app_theme.dart';
import '../utils/platform.dart';
import '../widgets/back_chip.dart';
import '../widgets/m3e_list.dart';
import '../widgets/m3e_select.dart';
import '../widgets/settings_tiles.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_icon.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const double _maxContentWidth = kPageMaxWidth;
  static const EdgeInsets _tvPanePadding = EdgeInsets.fromLTRB(20, 12, 20, 32);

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

    if (isTv) return _buildTvBody(context, sections);

    final scrollView = CustomScrollView(
      slivers: [
        SliverAppBar.large(
          title: const Text('Settings'),
          backgroundColor: usesLiquidGlass(context)
              ? Colors.transparent
              : Theme.of(context).colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: const BackChip(),
        ),
        if (isDesktop)
          SliverToBoxAdapter(child: _buildDesktopBody(sections))
        else
          SliverList(
            delegate: SliverChildListDelegate([
              ...sections,
              SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom),
            ]),
          ),
      ],
    );

    if (!isDesktop) return AppScaffold(body: scrollView);

    return AppScaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxContentWidth),
          child: scrollView,
        ),
      ),
    );
  }

  Widget _buildTvBody(BuildContext context, List<Widget> sections) {
    final theme = Theme.of(context);
    return AppScaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 20, 4),
              child: Row(
                children: [
                  const BackChip(),
                  const SizedBox(width: 12),
                  Text(
                    'Settings',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 300,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      children: [
                        for (var i = 0; i < _categories.length; i++) ...[
                          if (i > 0) const SizedBox(height: 2),
                          _buildCategoryTile(i),
                        ],
                      ],
                    ),
                  ),
                  const VerticalDivider(width: 1, thickness: 1),
                  Expanded(child: _buildTvPane(sections)),
                ],
              ),
            ),
          ],
        ),
      ),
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

  Widget _buildTvPane(List<Widget> sections) {
    // personalization gets its own pane while the rest map to a section
    if (_category == 0) {
      return const Padding(
        padding: _tvPanePadding,
        child: PersonalizationContent(),
      );
    }
    if (_category == 4) {
      return const Padding(
        padding: _tvPanePadding,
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
      padding: _tvPanePadding,
      child: section,
    );
  }

  Widget _buildDesktopBody(List<Widget> sections) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 840;
        return Padding(
          padding: const EdgeInsets.only(bottom: 32),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(children: sections.sublist(0, 3)),
                    ),
                    Expanded(
                      child: Column(children: sections.sublist(3)),
                    ),
                  ],
                )
              : Column(children: sections),
        );
      },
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
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Rescanning library...')),
              );
            },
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
