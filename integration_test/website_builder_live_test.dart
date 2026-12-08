import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/app.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/router/app_router.dart';
import 'package:woxelo_desktop/features/projects/all_projects_screen.dart';
import 'package:woxelo_desktop/features/website_builder/settings/website_settings_drawer.dart';
import 'package:woxelo_desktop/features/website_builder/website_builder_screen.dart';
import 'package:woxelo_desktop/features/website_builder/website_builder_session.dart';
import 'package:woxelo_desktop/main.dart' as app;

/// The HTML website builder on real sites of the signed-in account, read-only:
/// every request that isn't a GET is refused before it leaves and listed. The
/// exceptions are lookups that happen to be POSTs: the settings read (only when
/// its body is just the slug) and the two analytics reads.
///
///   flutter test integration_test/website_builder_live_test.dart -d windows
///
/// SHOT_DIR + SHOT_SCRIPT=tool/window_shot.ps1 save a PNG per step.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('open real sites without writing to them', (tester) async {
    final errors = <String>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details.exceptionAsString().split('\n').first);
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    // Off so the drawn page sends nothing of the builder's own.
    WebsiteBuilderSession.identifySite = false;
    addTearDown(() => WebsiteBuilderSession.identifySite = true);

    // ignore: avoid_print
    void log(String line) => print(line);

    Future<void> settle([int seconds = 3]) async {
      for (var i = 0; i < seconds * 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        await tester.pump();
      }
    }

    var step = 0;
    Future<void> shot(String name) async {
      step++;
      final dir = Platform.environment['SHOT_DIR'];
      final script = Platform.environment['SHOT_SCRIPT'];
      if (dir == null || script == null) return;
      await Process.run('powershell', [
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, //
        '-Action', 'shot', '-Out', '$dir/w${step.toString().padLeft(2, '0')}-$name.png',
      ]);
    }

    await app.main();
    await settle(6);
    expect(find.text('Sign in'), findsNothing, reason: 'expected a saved session');
    final container = ProviderScope.containerOf(tester.element(find.byType(WoxeloApp)));
    final router = container.read(routerProvider);

    final blocked = <String>[];
    container.read(apiClientProvider).dio.interceptors.insert(
      0,
      InterceptorsWrapper(onRequest: (options, handler) {
        final body = options.data;
        final settingsRead = options.method == 'POST' &&
            options.path == '/websites/builder-settings' &&
            body is Map &&
            body.keys.every((k) => k == 'slug');
        // Analytics looks its numbers up with POSTs, as Website Statistics does.
        final statsRead = options.method == 'POST' &&
            const {'/platforms/project-statistics', '/platforms/platform-data'}.contains(options.path);
        if (options.method == 'GET' || settingsRead || statsRead) return handler.next(options);
        blocked.add('${options.method} ${options.path}');
        handler.reject(DioException(requestOptions: options, message: 'Blocked by the read-only check'));
      }),
    );

    final sites = (await container.read(allProjectsApiProvider).fetch())
        .where((p) => p.type == 'website' && (p.slug ?? '').isNotEmpty)
        .toList();
    log('SITES: ${sites.length}');
    var i = 0; // Sites opened that have pages.
    var empty = 0;
    for (final site in sites) {
      if (i == 3 || empty == 15) break;
      final before = errors.length;
      router.push('/website-builder-mode?type=website&slug=${Uri.encodeComponent(site.slug!)}');
      final edit = find.bySemanticsLabel('Edit Mode switch');
      for (var t = 0; t < 15 && edit.evaluate().isEmpty; t++) {
        await settle(1);
      }
      if (edit.evaluate().isEmpty) {
        empty++;
        router.pop();
        await settle(1);
        continue;
      }
      await settle(8);
      final open = find.byType(WebsiteBuilderScreen).evaluate().isNotEmpty && find.text('Site Settings').evaluate().isNotEmpty;
      log('SITE $i ${open ? 'open' : 'NOT OPEN'}${errors.length > before ? ' errors: ${errors.sublist(before)}' : ''}');
      await shot('site${i}_open');

      if (i == 0 && open) {
        // Edit Mode on, past an autosave tick, nothing touched, and off.
        if (edit.evaluate().isNotEmpty) {
          await tester.tap(edit.last);
          await settle(20);
          log('  EDIT MODE for 20 s, blocked writes: $blocked');
          await shot('edit_mode');
          await tester.tap(edit.last);
          await settle(2);
        }
        await tester.tap(find.byTooltip('Quick Actions'));
        await settle(1);
        await shot('quick_actions');
        await tester.tapAt(const Offset(700, 500));
        await settle(1);

        await tester.tap(find.text('Site Settings').first);
        await settle(5);
        for (final label in ['General', 'SEO', 'Theme', 'Integrations', 'Version History', 'Activity Logs', 'Analytics']) {
          final at = errors.length;
          final row = find.descendant(of: find.byType(WebsiteSettingsDrawer), matching: find.text(label));
          if (row.evaluate().isEmpty) {
            log('  SECTION $label: NOT FOUND');
            continue;
          }
          await tester.tap(row.first);
          await settle(5);
          log('  SECTION $label${errors.length > at ? ' errors: ${errors.sublist(at)}' : ': ok'}');
          await shot('settings_${label.toLowerCase().replaceAll(' ', '_')}');
        }
        await tester.tap(find.descendant(of: find.byType(WebsiteSettingsDrawer), matching: find.byTooltip('Close settings')).first);
        await settle(1);
      }
      router.pop();
      await settle(2);
      i++;
    }
    log('SITES with pages: $i, skipped without: $empty');

    log('BLOCKED WRITES (${blocked.length}): ${blocked.toSet().join(' | ')}');
    log('ERRORS (${errors.length}): ${errors.toSet().join(' | ')}');
    expect(blocked, isEmpty, reason: 'looking at a site must not write to it');
  });
}
