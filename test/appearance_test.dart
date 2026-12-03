import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kashou/providers/settings_provider.dart';
import 'package:kashou/providers/theme_provider.dart';
import 'package:kashou/screens/personalization_screen.dart';
import 'package:kashou/theme/app_theme.dart';
import 'package:kashou/widgets/app_scaffold.dart';
import 'package:kashou/widgets/m3e_select.dart';
import 'package:kashou/widgets/page_mini_player.dart';

Future<void> _waitForTheme(ThemeProvider provider) async {
  for (var i = 0; i < 10 && !provider.isLoaded; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('appearance defaults to material and persists liquid glass', () async {
    final provider = ThemeProvider();
    await _waitForTheme(provider);
    expect(provider.appearance, AppAppearance.material);

    await provider.setAppearance(AppAppearance.liquidGlass);

    final restored = ThemeProvider();
    await _waitForTheme(restored);
    expect(restored.appearance, AppAppearance.liquidGlass);
  });

  testWidgets('personalization changes appearance', (tester) async {
    final theme = ThemeProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ],
        child: const MaterialApp(home: PersonalizationScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(M3ESelect<AppAppearance>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liquid Glass').last);
    await tester.pumpAndSettle();

    expect(theme.appearance, AppAppearance.liquidGlass);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('appearance'), 'liquidGlass');
  });

  test('page mini player only reserves height when visible', () {
    expect(const PageMiniPlayer(hasPlayer: false).preferredSize.height, 0);
    expect(const PageMiniPlayer(hasPlayer: true).preferredSize.height, 76);
  });

  testWidgets('app scaffold switches between Material and Glass',
      (tester) async {
    const scheme = ColorScheme.light();
    const text = TextTheme();
    final home = AppScaffold(
      appBar: AppBar(title: const Text('Title')),
      body: const Text('Body'),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKashouTheme(scheme, text),
        home: home,
      ),
    );
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(GlassScaffold), findsNothing);

    await tester.pumpWidget(
      LiquidGlassWidgets.wrap(
        brightnessResolver: Theme.maybeBrightnessOf,
        theme: const GlassThemeData(
          light: GlassThemeVariant.minimal,
          dark: GlassThemeVariant.minimal,
        ),
        child: MaterialApp(
          theme: buildKashouTheme(
            scheme,
            text,
            appearance: AppAppearance.liquidGlass,
          ),
          home: home,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(GlassScaffold), findsOneWidget);
    expect(find.byType(GlassAppBar), findsOneWidget);
    expect(find.text('Body'), findsOneWidget);
  });
}
