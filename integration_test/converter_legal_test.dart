import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/app.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/router/app_router.dart';
import 'package:woxelo_desktop/features/app_converter/app_converter_screen.dart';
import 'package:woxelo_desktop/features/app_converter/converter_phone_preview.dart';
import 'package:woxelo_desktop/features/app_converter/converter_settings_panel.dart';
import 'package:woxelo_desktop/features/editors/hosted_editor_screen.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_builder_api.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_page_builder_screen.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_preview.dart';
import 'package:woxelo_desktop/features/projects/all_projects_screen.dart';
import 'package:woxelo_desktop/main.dart' as app;

/// The App Converter, the legal page builder and the hosted editors on the
/// real account, read-only: every request the app makes that isn't a GET is
/// refused here before it leaves, and listed.
///
///   flutter test integration_test/converter_legal_test.dart -d windows
///
/// SHOT_DIR + SHOT_SCRIPT=tool/window_shot.ps1 save a PNG per step.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('open the converter, legal builder and editors', (tester) async {
    final errors = <String>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details.exceptionAsString().split('\n').first);
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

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
        '-Action', 'shot', '-Out', '$dir/c${step.toString().padLeft(2, '0')}-$name.png',
      ]);
    }

    await app.main();
    await settle(6);
    expect(find.text('Sign in'), findsNothing, reason: 'expected a saved session');
    final container = ProviderScope.containerOf(tester.element(find.byType(WoxeloApp)));
    final router = container.read(routerProvider);
    final api = container.read(apiClientProvider);

    final blocked = <String>[];
    api.dio.interceptors.insert(
      0,
      InterceptorsWrapper(onRequest: (options, handler) {
        if (options.method == 'GET') return handler.next(options);
        blocked.add('${options.method} ${options.path}');
        handler.reject(DioException(requestOptions: options, message: 'Blocked by the read-only check'));
      }),
    );

    // The App Converter: the newest app, then each settings section.
    final data = await api.get('/app-converters');
    final body = data is Map && data['data'] is Map ? data['data'] as Map : data as Map;
    final apps = body['apps'] is List ? body['apps'] as List : const [];
    if (apps.isEmpty) {
      log('CONVERTER: no apps on this account');
    } else {
      router.push('/react-app-converter/${(apps.first as Map)['slug']}');
      await settle(12);
      log('CONVERTER ${find.byType(AppConverterScreen).evaluate().isNotEmpty ? 'open' : 'NOT OPEN'}');
      await shot('converter');
      // The shell answers only if the page found its host: without this the
      // phone shows the bare website, with no tab bar and no live settings.
      expect(tester.state<ConverterPhonePreviewState>(find.byType(ConverterPhonePreview)).shellReady, isTrue,
          reason: 'wx-ready from the preview');
      for (final section in converterSections.values) {
        final before = errors.length;
        final row = find.descendant(of: find.byType(ConverterSettingsPanel), matching: find.text(section.title));
        if (row.evaluate().isEmpty) {
          log('  SECTION ${section.title}: NOT FOUND');
          continue;
        }
        await tester.ensureVisible(row.first);
        await tester.pump();
        await tester.tap(row.first);
        await settle(2);
        final opened = find.byTooltip('Back to settings').evaluate().isNotEmpty;
        log('  SECTION ${section.title}: ${opened ? 'ok' : 'NOT OPEN'}'
            '${errors.length > before ? ' errors: ${errors.sublist(before)}' : ''}');
        await shot('converter_${section.title.toLowerCase().replaceAll(RegExp('[^a-z]+'), '_')}');
        if (opened) await tester.tap(find.byTooltip('Back to settings'));
        await settle(1);
      }
      router.pop();
      await settle(2);
    }

    // The legal page builder: the document and Edit Mode (nothing is edited).
    final projects = await container.read(allProjectsApiProvider).fetch();
    final byType = <String, int>{};
    for (final p in projects) {
      byType.update(p.type, (n) => n + 1, ifAbsent: () => 1);
    }
    log('PROJECT TYPES: $byType');
    final legalPages = projects.where((p) => p.type == 'legal_page' && (p.slug ?? '').isNotEmpty).toList();
    // One with a document in it: an unfinished page shows "No content yet".
    String? legal;
    for (final p in legalPages.take(15)) {
      final record = await container.read(legalBuilderApiProvider).fetchProject(p.slug!);
      if ((record?.htmlContent ?? '').isNotEmpty) {
        legal = p.slug;
        break;
      }
    }
    log('LEGAL pages: ${legalPages.length}, with a document: ${legal != null}');
    if (legal == null) {
      log('LEGAL: none to open');
    } else {
      router.push('/legal-page-builder/$legal?type=legal_page');
      await settle(8);
      log('LEGAL ${find.byType(LegalPageBuilderScreen).evaluate().isNotEmpty ? 'open' : 'NOT OPEN'}, '
          'WebView2: ${find.byType(LegalWebPreview).evaluate().isNotEmpty}');
      await shot('legal');
      final edit = find.bySemanticsLabel('Edit Mode');
      if (edit.evaluate().isNotEmpty) {
        await tester.tap(edit.last);
        await settle(3);
        await shot('legal_edit');
      }
      router.pop();
      await settle(2);
    }

    // The hosted editors, on a slug that is not a project: the website editor
    // autosaves every 15 s, and a page's own requests can't be blocked here.
    for (final (path, name) in [
      ('/website-editor/desktop-check-no-such-project?type=website', 'website'),
      ('/mobile-editor/desktop-check-no-such-project?type=mobile_app', 'mobile'),
    ]) {
      router.push(path);
      await settle(1);
      final clock = Stopwatch()..start();
      while (clock.elapsed.inSeconds < 60 && find.byType(EditorLoader).evaluate().isNotEmpty) {
        await settle(1);
      }
      log('EDITOR $name: ${find.byType(EditorLoader).evaluate().isEmpty ? 'loaded' : 'NOT LOADED'} '
          'after ${clock.elapsed.inSeconds}s');
      await settle(2);
      await shot('editor_$name');
      if (router.canPop()) router.pop();
      await settle(2);
    }

    log('BLOCKED WRITES (${blocked.length}): ${blocked.toSet().join(' | ')}');
    log('ERRORS (${errors.length}): ${errors.toSet().join(' | ')}');
  });
}
