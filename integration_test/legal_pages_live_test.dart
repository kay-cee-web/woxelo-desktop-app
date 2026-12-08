import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/app.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/router/app_router.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_pages_screen.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_preview.dart';
import 'package:woxelo_desktop/features/shell/create_workspace_dialog.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/main.dart' as app;

/// The Create workspace dialog and the New legal page screen on the real
/// account, read-only: every request that isn't a GET is refused and listed.
///
///   flutter test integration_test/legal_pages_live_test.dart -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('look at both without creating anything', (tester) async {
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

    Future<void> shot(String name) async {
      final dir = Platform.environment['SHOT_DIR'];
      final script = Platform.environment['SHOT_SCRIPT'];
      if (dir == null || script == null) return;
      await Process.run('powershell', [
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, //
        '-Action', 'shot', '-Out', '$dir/l-$name.png',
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
        if (options.method == 'GET') return handler.next(options);
        blocked.add('${options.method} ${options.path}');
        handler.reject(DioException(requestOptions: options, message: 'Blocked by the read-only check'));
      }),
    );

    // Create workspace: opened from the header's menu, and cancelled.
    final active = container.read(workspacesProvider).value!.active!.name;
    expect(find.byType(CreateWorkspaceDialog), findsNothing, reason: 'this account has workspaces');
    await tester.tap(find.text(active).first);
    await settle(1);
    await tester.tap(find.byTooltip('Create workspace'));
    await settle(4);
    log('WORKSPACE DIALOG ${find.byType(CreateWorkspaceDialog).evaluate().isNotEmpty ? 'open' : 'NOT OPEN'}');
    await shot('workspace');
    await tester.tap(find.text('Cancel'));
    await settle(1);
    expect(find.byType(CreateWorkspaceDialog), findsNothing);

    router.push('/legal-pages-interface');
    await settle(6);
    log('LEGAL PAGES ${find.byType(LegalPagesScreen).evaluate().isNotEmpty ? 'open' : 'NOT OPEN'}, '
        'templates: ${find.text('Preview').evaluate().length}');
    await shot('new_legal_page');
    if (find.text('Preview').evaluate().isNotEmpty) {
      await tester.ensureVisible(find.text('Preview').first);
      await settle(1);
      await shot('templates');
      await tester.tap(find.text('Preview').first);
      await settle(8);
      log('TEMPLATE PREVIEW drawn: ${find.byType(LegalWebPreview).evaluate().isNotEmpty}');
      await shot('template_preview');
      await tester.tap(find.byTooltip('Close preview'));
      await settle(1);
    }
    await tester.ensureVisible(find.text('History'));
    await tester.tap(find.text('History'));
    await settle(5);
    final refresh = find.text('Refresh');
    log('HISTORY ${refresh.evaluate().isNotEmpty ? 'open' : 'NOT OPEN'}');
    await tester.ensureVisible(refresh);
    await settle(1);
    await shot('history');
    router.pop();
    await settle(1);

    log('BLOCKED WRITES (${blocked.length}): ${blocked.toSet().join(' | ')}');
    log('ERRORS (${errors.length}): ${errors.toSet().join(' | ')}');
    expect(blocked, isEmpty);
  });
}
