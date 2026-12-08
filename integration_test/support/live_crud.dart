import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/app.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/main.dart' as app;

/// Everything a write test makes carries this, so it can be told apart from
/// the account's own things (and found again if a run dies half way).
const marker = 'ZZ Desktop Test';

/// Writes to the real account and puts it back.
///
/// Rules: a test changes only what it created itself, or a setting it read
/// first and restores. Every creation registers its undo at once; undos run
/// newest first, whatever failed. Nothing is sent to a real person, bought,
/// or removed that was there before.
class LiveCrud {
  LiveCrud(this.tester);

  final WidgetTester tester;
  late final ProviderContainer container;
  final _undos = <(String, Future<void> Function())>[];
  final results = <String>[];
  final failures = <String>[];
  final requests = <String>[];

  static final _journal = File('${Directory.systemTemp.path}${Platform.pathSeparator}woxelo-live-journal.txt');

  // ignore: avoid_print
  void log(String line) => print(line);

  /// Only waits. A pump would wait for the window to draw, which Windows stops
  /// doing while the screen is locked, and these tests don't look at it.
  Future<void> settle([int seconds = 1]) => Future<void>.delayed(Duration(seconds: seconds));

  Future<void> start() async {
    await app.main();
    // Long enough for the first frame, which builds the providers.
    for (var i = 0; i < 24 && find.byType(WoxeloApp).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    container = ProviderScope.containerOf(tester.element(find.byType(WoxeloApp)));
    for (var i = 0; i < 30 && container.read(authControllerProvider).value == null; i++) {
      await settle(1);
    }
    expect(container.read(authControllerProvider).value, isNotNull, reason: 'expected a saved session');
    await workspaces();
    client.dio.interceptors.add(InterceptorsWrapper(
      onResponse: (r, handler) {
        _note(r.requestOptions, r.statusCode, null);
        handler.next(r);
      },
      onError: (e, handler) {
        _note(e.requestOptions, e.response?.statusCode, e.response?.data);
        handler.next(e);
      },
    ));
  }

  /// Says where the run happens: things are made in the active workspace, and
  /// someone signed in elsewhere can change which one that is.
  Future<void> workspaces() async {
    final state = await container.read(workspacesProvider.future);
    for (final w in state.list) {
      log('WORKSPACE ${w.id} ${w.name}${w.id == state.active?.id ? ' (active)' : ''}');
    }
  }

  ApiClient get client => container.read(apiClientProvider);

  void _note(RequestOptions o, int? status, Object? body) {
    if (o.method == 'GET' && (status ?? 0) < 400) return;
    var text = '';
    if (body != null) {
      text = body is String ? body : jsonEncode(body);
      if (text.length > 300) text = text.substring(0, 300);
    }
    final line = '${o.method} ${o.path} → $status${text.isEmpty ? '' : ' $text'}';
    requests.add(line);
    log('    $line');
  }

  /// Registers how to take back something just made or changed.
  void undo(String what, Future<void> Function() run) {
    _undos.add((what, run));
    _journal.writeAsStringSync('${DateTime.now().toIso8601String()} MADE $what\n', mode: FileMode.append, flush: true);
  }

  /// The item is gone already (its delete was tested): nothing to take back.
  void undone(String what) {
    _undos.removeWhere((u) => u.$1 == what);
    _journal.writeAsStringSync('${DateTime.now().toIso8601String()} GONE $what\n', mode: FileMode.append, flush: true);
  }

  /// One step. A failure is recorded and the rest goes on; null when it failed.
  /// [serverBug]: fails for now because of the backend, so it is reported but
  /// doesn't fail the run. When it passes, the note can go.
  Future<T?> step<T>(String name, Future<T> Function() run, {String? serverBug}) async {
    try {
      final value = await run();
      results.add('PASS $name');
      log('  PASS $name${serverBug == null ? '' : ' (THE SERVER BUG IS FIXED: $serverBug)'}');
      return value;
    } catch (e) {
      final text = e is ApiException ? '${e.statusCode} ${e.message}' : '$e'.split('\n').take(6).join(' ');
      if (serverBug != null) {
        results.add('SERVER $name');
        log('  SERVER BUG $name: $serverBug ($text)');
        return null;
      }
      results.add('FAIL $name');
      failures.add('$name: $text');
      log('  FAIL $name: $text');
      return null;
    }
  }

  void skip(String name, String why) {
    results.add('SKIP $name');
    log('  SKIP $name: $why');
  }

  Future<void> finish() async {
    for (final (what, run) in _undos.reversed.toList()) {
      try {
        await run();
        undone(what);
        log('  CLEANED $what');
      } catch (e) {
        failures.add('CLEAN UP $what: $e');
        log('  NOT CLEANED $what: $e');
      }
    }
    log('SUMMARY pass ${results.where((r) => r.startsWith('PASS')).length}, fail ${failures.length}, '
        'server bugs ${results.where((r) => r.startsWith('SERVER')).length}, skip ${results.where((r) => r.startsWith('SKIP')).length}');
    for (final f in failures) {
      log('FAILURE $f');
    }
  }
}

/// A 2x2 PNG.
final tinyPng = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFElEQVR4nGP8z8Dwn4GBgYGJAQoAHxcCAk+Uzr4AAAAASUVORK5CYII=');
