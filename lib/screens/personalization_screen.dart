import 'package:flutter/material.dart';
import '../widgets/app_scaffold.dart';
import 'package:provider/provider.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../providers/theme_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../utils/platform.dart';
import '../widgets/back_chip.dart';
import '../widgets/dpad_focus.dart';
import '../widgets/m3e_select.dart';
import '../widgets/settings_tiles.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_icon.dart';

// the screen content without its own app bar so a tv pane can host it
class PersonalizationContent extends StatelessWidget {
  const PersonalizationContent({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [const PersonalizationScreen()._contentSliver(context)],
    );
  }
}

class PersonalizationScreen extends StatelessWidget {
  const PersonalizationScreen({super.key});

  // desktop windows get a centered column instead of the phone-width list
  static const double _desktopMaxContentWidth = kPageMaxWidth;
  static const _themeModes = [
    ThemeMode.light,
    ThemeMode.dark,
    ThemeMode.system,
  ];

  @override
  Widget build(BuildContext context) {
    final scrollView = CustomScrollView(
      slivers: [
        SliverAppBar.large(
          title: const Text('Personalization'),
          backgroundColor: usesLiquidGlass(context)
              ? Colors.transparent
              : Theme.of(context).colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: const BackChip(),
        ),
        _contentSliver(context),
      ],
    );

    if (!isDesktop) return AppScaffold(body: scrollView);

    return AppScaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _desktopMaxContentWidth),
          child: scrollView,
        ),
      ),
    );
  }

  Widget _contentSliver(BuildContext context) {
    return SliverList(
      delegate: SliverChildListDelegate([
        Consumer<ThemeProvider>(
          builder: (context, theme, child) => SettingsSection(
            title: 'Theme',
            children: [
              ListTile(
                leading: const AppIcon(Icons.phone_iphone_rounded),
                title: const Text('Appearance'),
                subtitle: const Text('Material Design or Apple Liquid Glass'),
                trailing: M3ESelect<AppAppearance>(
                  value: theme.appearance,
                  labelOf: (value) => switch (value) {
                    AppAppearance.material => 'Material',
                    AppAppearance.liquidGlass => 'Liquid Glass',
                  },
                  items: AppAppearance.values,
                  onChanged: theme.setAppearance,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: usesLiquidGlass(context)
                      ? GlassSegmentedControl(
                          segments: const [
                            GlassSegment(label: 'Light'),
                            GlassSegment(label: 'Dark'),
                            GlassSegment(label: 'Auto'),
                          ],
                          height: 36,
                          selectedIndex: _themeModes.indexOf(theme.themeMode),
                          onSegmentSelected: (index) =>
                              theme.setThemeMode(_themeModes[index]),
                        )
                      : SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text('Light'),
                              icon: AppIcon(Icons.light_mode),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text('Dark'),
                              icon: AppIcon(Icons.dark_mode),
                            ),
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text('Auto'),
                              icon: AppIcon(Icons.brightness_auto),
                            ),
                          ],
                          selected: {theme.themeMode},
                          onSelectionChanged: (Set<ThemeMode> selection) {
                            theme.setThemeMode(selection.first);
                          },
                        ),
                ),
              ),
              if (theme.themeMode != ThemeMode.light)
                SettingsSwitchTile(
                  icon: Icons.contrast_rounded,
                  title: 'Pure black',
                  subtitle: 'Black background in dark theme',
                  value: theme.pureBlack,
                  onChanged: theme.setPureBlack,
                ),
            ],
          ),
        ),
        Consumer<ThemeProvider>(
          builder: (context, theme, child) => RadioGroup<String>(
            groupValue: theme.themeSource,
            onChanged: (v) {
              if (v != null) theme.setThemeSource(v);
            },
            child: DpadFocus(
              child: SettingsSection(
                title: 'Colors',
                children: [
                  for (final m in const [
                    ['system', 'System', 'Colors from your system theme'],
                    ['accent', 'Accent', 'Pick your own seed color'],
                    ['art', 'Now playing', 'Dominant color of the album art'],
                  ])
                    RadioListTile<String>(
                      secondary: AppIcon(m[0] == 'system'
                          ? Icons.brightness_auto
                          : m[0] == 'accent'
                              ? Icons.palette_outlined
                              : Icons.disc_full_rounded),
                      title: Text(m[1]),
                      subtitle: Text(m[2]),
                      value: m[0],
                    ),
                  if (theme.themeSource == 'accent')
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: SizedBox(
                        width: double.infinity,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Accent Color',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: _accentSwatches.map((swatch) {
                                final (name, color) = swatch;
                                final dot = InkWell(
                                  onTap: () => theme.setAccentColor(color),
                                  borderRadius: BorderRadius.circular(24),
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: color,
                                      shape: BoxShape.circle,
                                      border: theme.accentColor == color
                                          ? Border.all(
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.outline,
                                              width: 3,
                                            )
                                          : null,
                                    ),
                                    child: theme.accentColor == color
                                        ? const AppIcon(
                                            Icons.check,
                                            color: Colors.white,
                                          )
                                        : null,
                                  ),
                                );
                                return isDesktop
                                    ? Tooltip(message: name, child: dot)
                                    : dot;
                              }).toList(),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () => _showColorPicker(context, theme),
                              icon: const AppIcon(Icons.colorize),
                              label: const Text('Custom Color'),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        SettingsSection(
          title: 'Font',
          children: [
            Consumer<SettingsProvider>(
              builder: (context, settings, child) => ListTile(
                leading: const AppIcon(Icons.font_download_outlined),
                title: const Text('Font Family'),
                trailing: M3ESelect<String>(
                  value: settings.fontFamily,
                  labelOf: (value) => value,
                  items: _popularFonts,
                  onChanged: settings.setFontFamily,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Consumer<SettingsProvider>(
                builder: (context, settings, child) => Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(rXl),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Preview',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'The quick brown fox jumps over the lazy dog',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '0123456789',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        SettingsSection(
          title: 'Layout',
          children: [
            Consumer<SettingsProvider>(
              builder: (context, settings, child) => ListTile(
                leading: const AppIcon(Icons.tv_outlined),
                title: const Text('Screen Layout'),
                trailing: M3ESelect<String>(
                  value: settings.layoutMode,
                  labelOf: (value) => value,
                  items: _layoutModes,
                  onChanged: settings.setLayoutMode,
                ),
              ),
            ),
          ],
        ),
        Consumer<ThemeProvider>(
          builder: (context, theme, child) => SettingsSection(
            title: 'Motion',
            children: [
              SettingsSwitchTile(
                icon: Icons.motion_photos_off_rounded,
                title: 'Reduce animations',
                subtitle: 'Turns off bouncy, spinning and wavy effects',
                value: theme.reduceAnimations,
                onChanged: theme.setReduceAnimations,
              ),
            ],
          ),
        ),
        SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom),
      ]),
    );
  }

  static const _accentSwatches = [
    ('Red', Colors.red),
    ('Pink', Colors.pink),
    ('Purple', Colors.purple),
    ('Deep Purple', Colors.deepPurple),
    ('Indigo', Colors.indigo),
    ('Blue', Colors.blue),
    ('Cyan', Colors.cyan),
    ('Teal', Colors.teal),
    ('Green', Colors.green),
    ('Orange', Colors.orange),
  ];

  static const _layoutModes = ['Auto', 'Mobile', 'TV'];

  static const _popularFonts = [
    'System',
    'Google Sans Flex',
    'DM Sans',
    'Manrope',
    'Inter',
    'Work Sans',
    'Roboto',
    'Poppins',
    'Montserrat',
    'Lato',
    'Nunito',
    'Open Sans',
    'Raleway',
    'Quicksand',
    'Ubuntu',
    'Source Sans Pro',
    'Playfair Display',
    'Merriweather',
    'Oswald',
    'Bebas Neue',
    'Pacifico',
    'Lobster',
  ];

  void _showColorPicker(BuildContext context, ThemeProvider theme) {
    Color pickerColor = theme.accentColor;

    showAppDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            'Pick a color',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
          ),
          content: SingleChildScrollView(
            child: ColorPicker(
              pickerColor: pickerColor,
              onColorChanged: (color) {
                pickerColor = color;
              },
              pickerAreaHeightPercent: 0.8,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                theme.setAccentColor(pickerColor);
                Navigator.pop(context);
              },
              child: const Text('Select'),
            ),
          ],
        );
      },
    );
  }
}
