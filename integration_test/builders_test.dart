import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/app.dart';
import 'package:woxelo_desktop/core/router/app_router.dart';
import 'package:woxelo_desktop/features/react_builder/builder_chrome.dart';
import 'package:woxelo_desktop/features/react_builder/publish/publish_dialog.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_api.dart';
import 'package:woxelo_desktop/main.dart' as app;

/// Opens the newest website, app and funnel in their native builders on the
/// real account, read-only: it looks at the preview, the size menu, Code and
/// every Quick Actions section, and never sends, saves, publishes or deletes.
///
///   flutter test integration_test/builders_test.dart -d windows
///
/// SHOT_DIR + SHOT_SCRIPT=tool/window_shot.ps1 save a PNG per step.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('open each React builder read-only', (tester) async {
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
        '-Action', 'shot', '-Out', '$shotDir/b${step.toString().padLeft(2, '0')}-$name.png',
      ]);
    }

    // ignore: avoid_print
    void log(String line) => print(line);

    await app.main();
    await settle(6);
    expect(find.text('Sign in'), findsNothing, reason: 'expected a saved session');
    final container = ProviderScope.containerOf(tester.element(find.byType(WoxeloApp)));
    final router = container.read(routerProvider);

    for (final product in ReactProduct.values) {
      final projects = await container.read(reactBuilderApiProvider(product)).list();
      final built = projects.where((p) => p.previewUrl.isNotEmpty).firstOrNull ?? projects.firstOrNull;
      if (built == null) {
        log('BUILDER ${product.name}: no projects');
        continue;
      }
      final before = errors.length;
      router.push('${product.builderPath}/${built.slug}');
      await settle(8);
      final opened = find.byTooltip('Quick Actions').evaluate().isNotEmpty;
      log('BUILDER ${product.name} ${built.slug} (${built.status}, preview: ${built.previewUrl.isNotEmpty}) → '
          '${opened ? 'ok' : 'NOT OPEN'}');
      await shot('${product.name}_open');
      if (!opened) {
        router.pop();
        await settle(2);
        continue;
      }

      // The size menu (opened and closed), then Code and back.
      final sizeMenu = find.byWidgetPredicate((w) => w is Tooltip && (w.message ?? '').startsWith('Preview size'));
      if (sizeMenu.evaluate().isNotEmpty) {
        await tester.tap(sizeMenu.first);
        await settle(1);
        await shot('${product.name}_sizes');
        await tester.tap(sizeMenu.first);
        await settle(1);
      }
      await tester.tap(find.byTooltip('Code').first);
      await settle(5);
      await shot('${product.name}_code');
      await tester.tap(find.byTooltip('Preview').first);
      await settle(2);

      // The Publish dialog, opened and closed: nothing inside it is pressed.
      final atPublish = errors.length;
      await tester.tap(find.byType(HeaderPublishButton));
      await settle(4);
      log('  PUBLISH DIALOG ${find.byType(BuilderPublishDialog).evaluate().isNotEmpty ? 'open' : 'NOT OPEN'}'
          '${errors.length > atPublish ? ' errors: ${errors.sublist(atPublish)}' : ''}');
      await shot('${product.name}_publish');
      await tester.tap(find.descendant(of: find.byType(BuilderPublishDialog), matching: find.byTooltip('Close')));
      await settle(1);

      // Every Quick Actions section, read-only.
      await tester.tap(find.byTooltip('Quick Actions').first);
      await settle(2);
      final drawer = tester.widget<QuickActionsDrawer>(find.byType(QuickActionsDrawer));
      for (final section in drawer.sections) {
        final at = errors.length;
        final row = find.descendant(of: find.byType(QuickActionsDrawer), matching: find.text(section.label));
        await tester.tap(row.first);
        await settle(3);
        log('  SECTION ${section.label}${errors.length > at ? ' errors: ${errors.sublist(at)}' : ''}');
        await shot('${product.name}_${section.key}');
      }
      await tester.tap(find.byTooltip('Close').first);
      await settle(1);
      log('BUILDER ${product.name} errors: ${errors.length > before ? errors.sublist(before) : 'none'}');
      router.pop();
      await settle(2);
    }

    log('ERRORS (${errors.length}): ${errors.toSet().join(' | ')}');
  });
}
