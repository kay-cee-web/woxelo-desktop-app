import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/settings/settings_screen.dart';
import 'package:woxelo_desktop/features/settings/settings_shared.dart';
import 'package:woxelo_desktop/features/shell/nav_registry.dart';

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<ProviderContainer> _pump(WidgetTester tester, {required bool dark}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'theme_mode': dark ? 'dark' : 'light'});
  final prefs = await SharedPreferences.getInstance();
  // Only Appearance renders for real here; the other tabs have their own tests.
  final router = GoRouter(initialLocation: '/settings?tab=appearance', routes: [
    GoRoute(
      path: '/settings',
      builder: (_, s) {
        final tab = s.uri.queryParameters['tab'];
        return Scaffold(body: tab == 'appearance' ? SettingsScreen(tab: tab) : Text('TAB:$tab'));
      },
    ),
  ]);
  addTearDown(router.dispose);
  final container = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: Consumer(
      builder: (context, ref, _) => MaterialApp.router(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ref.watch(themeModeProvider),
        routerConfig: router,
      ),
    ),
  ));
  await _wait(tester);
  return container;
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('tabs, password strength, initials', () {
    expect(settingsTabs.map((t) => t.slug), [
      'user-details',
      'change-password',
      'appearance',
      'notifications',
      'resell',
      'plans-billing',
      'danger-zone',
      'delete-account',
    ]);
    expect(resolveSettingsTab('nope').slug, 'user-details');
    expect(resolveSettingsTab(null).slug, 'user-details');
    expect(resolveSettingsTab('plans-billing').label, 'Plans and Billing');
    expect(passwordStrength(''), isNull);
    expect(passwordStrength('abc')!.level, 'weak');
    expect(passwordStrength('abcdefgh1')!.level, 'fair');
    expect(passwordStrength('Abcdefgh1')!.level, 'good');
    expect(passwordStrength('Abcdefgh1!xyz')!.level, 'strong');
    expect(profileInitials('ada byron lovelace'), 'AB');
    expect(profileInitials(''), '?');
    expect(SettingsStatusBadge.isActive('active'), isTrue);
    expect(SettingsStatusBadge.isInactive(0), isTrue);
    expect(pendingScreens.containsKey('/settings/plans-billing'), isFalse);
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('tab bar and appearance ($mode)', (tester) async {
      final container = await _pump(tester, dark: dark);
      expect(find.text('Settings & Profile'), findsOneWidget);
      for (final t in settingsTabs) {
        expect(find.text(t.label), findsOneWidget);
      }
      expect(find.text('Theme'), findsOneWidget);
      expect(find.text('Follow your device setting'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('System'));
      await _wait(tester);
      expect(container.read(themeModeProvider), ThemeMode.system);
      await tester.tap(find.text(dark ? 'Light' : 'Dark'));
      await _wait(tester);
      expect(container.read(themeModeProvider), dark ? ThemeMode.light : ThemeMode.dark);
      expect(tester.takeException(), isNull);

      // A tab writes its slug to the URL.
      await tester.tap(find.text('Plans and Billing'));
      await _wait(tester);
      expect(find.text('TAB:plans-billing'), findsOneWidget);
    });
  }
}
