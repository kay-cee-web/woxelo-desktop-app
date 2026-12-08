import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/app.dart';
import 'package:woxelo_desktop/core/i18n/i18n.dart';
import 'package:woxelo_desktop/core/router/app_router.dart';
import 'package:woxelo_desktop/main.dart' as app;

/// Launches the real app (saved session, live API), switches the language in
/// Settings → Appearance and walks a few screens in French and Arabic,
/// read-only. Restores the language it found at the end.
///
///   flutter test integration_test/language_test.dart -d windows
///
/// SHOT_DIR + SHOT_SCRIPT=tool/window_shot.ps1 save a PNG per step.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('switch language and walk screens', (tester) async {
    final errors = <String>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details.exceptionAsString().split('\n').first);
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

    Future<void> settle([int seconds = 3]) async {
      for (var i = 0; i < seconds * 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        await tester.pump();
      }
    }

    final shotDir = Platform.environment['SHOT_DIR'];
    var step = 0;
    Future<void> shot(String name) async {
      step++;
      final script = Platform.environment['SHOT_SCRIPT'];
      if (shotDir == null || script == null) return;
      await Process.run('powershell', [
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, //
        '-Action', 'shot', '-Out', '$shotDir/${step.toString().padLeft(2, '0')}-$name.png',
      ]);
    }

    await app.main();
    await settle(6);
    final container = ProviderScope.containerOf(tester.element(find.byType(WoxeloApp)));
    final router = container.read(routerProvider);
    // Restored at the end of the walk (the container is gone by tear-down).
    final original = container.read(languageProvider);

    // The picker itself: Settings → Appearance, click Français.
    router.go('/settings?tab=appearance');
    await settle(4);
    expect(find.text('Français'), findsOneWidget);
    // The grid sits below the Theme card: scroll to it as a person would.
    await tester.ensureVisible(find.text('Français'));
    await settle(1);
    await tester.tap(find.text('Français'));
    await settle(3);
    // ignore: avoid_print
    print('FR picked → ${Translations.code}; "Langue" shown: ${find.text('Langue').evaluate().isNotEmpty}');
    await shot('fr_appearance');

    const screens = ['/', '/all-projects', '/auto-pilot', '/templates', '/settings?tab=plans-billing', '/livechat'];
    Future<void> walk(String code) async {
      for (final path in screens) {
        final before = errors.length;
        router.go(path);
        await settle(5);
        // ignore: avoid_print
        print('$code $path${errors.length > before ? ' errors: ${errors.sublist(before)}' : ' ok'}');
        await shot('${code}_${path.replaceAll(RegExp(r'[^a-z0-9]+'), '_')}');
      }
      router.push('/documentation');
      await settle(5);
      await shot('${code}_documentation');
      router.pop();
      await settle(2);
    }

    await walk('fr');

    await container.read(languageProvider.notifier).set(languageFor('ar'));
    await settle(2);
    final dir = Directionality.of(tester.element(find.byType(Scaffold).first));
    // ignore: avoid_print
    print('AR → ${Translations.code}, direction $dir');
    await walk('ar');
    router.go('/settings?tab=appearance');
    await settle(4);
    await shot('ar_appearance');

    // ignore: avoid_print
    print('ERRORS (${errors.length}): ${errors.toSet().join(' | ')}');
    await container.read(languageProvider.notifier).set(original);
    await settle(2);
  });
}
