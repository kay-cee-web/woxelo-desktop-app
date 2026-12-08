import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/home/builder/builder_modes.dart';
import 'package:woxelo_desktop/features/home/builder/builder_presets.dart';
import 'package:woxelo_desktop/features/home/hero/builder_hero_intro.dart';
import 'package:woxelo_desktop/features/home/hero/builder_type_chips.dart';
import 'package:woxelo_desktop/features/home/hero/hero_backdrop.dart';
import 'package:woxelo_desktop/features/home/hero/hero_palette.dart';

Widget _hero({required bool dark, required String? selected, required ValueChanged<String> onSelect, Widget? backdrop}) {
  return MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    home: Scaffold(
      body: DecoratedBox(
        decoration: heroBandStyle(dark),
        child: Stack(
          children: [
            Positioned.fill(child: backdrop ?? RotatingHeroBackdrop(dark: dark)),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 896),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BuilderHeroIntro(mode: modeFor('react'), hero: heroText(dark)),
                      BuilderTypeChips(types: websiteTypes, selected: selected, onSelect: onSelect),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  Future<void> setSize(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final dark in [false, true]) {
    testWidgets('hero renders and chips expand (${dark ? 'dark' : 'light'})', (tester) async {
      await setSize(tester);
      String? picked;
      await tester.pumpWidget(_hero(dark: dark, selected: 'Business', onSelect: (id) => picked = id));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('WEBSITE BUILDER'), findsOneWidget);
      expect(find.text('Where ideas become reality'), findsOneWidget);
      expect(find.text('E-commerce'), findsOneWidget);
      expect(find.text('Health & Wellness'), findsNothing);
      expect(find.text('Show All (12)'), findsOneWidget);

      await tester.tap(find.text('Education'));
      expect(picked, 'Education');

      await tester.tap(find.text('Show All (12)'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Portfolio & Creative'), findsOneWidget);
      expect(find.text('Show Less'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('every backdrop paints in both themes', (tester) async {
    await setSize(tester);
    for (final dark in [false, true]) {
      for (final b in heroBackdrops) {
        await tester.pumpWidget(_hero(dark: dark, selected: null, onSelect: (_) {}, backdrop: HeroBackdrop(backdrop: b, dark: dark)));
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull, reason: b.id);
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  test('presets', () {
    expect(heroBackdrops.length, 18);
    expect(websiteShortPrompt('Business'), startsWith('Create a professional'));
    expect(mobileShortPrompt('Business & Services'), contains('invoicing'));
    expect(funnelShortPrompt('webinar'), contains('webinar'));
    expect(websiteShortPrompt('nope'), '');
    expect(heroWindowIndex(18, const Duration(hours: 5), DateTime.fromMillisecondsSinceEpoch(5 * 3600 * 1000 * 19)), 1);
  });
}
