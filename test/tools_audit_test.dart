import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/storage/session_store.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/tools/audit/audit_api.dart';
import 'package:woxelo_desktop/features/tools/audit/full_website_audit_screen.dart';

class _FakeAuditApi implements AuditApi {
  _FakeAuditApi({this.history = const [], this.historyError});

  final List<AuditHistoryRow> history;
  final AuditFailure? historyError;
  final calls = <(AuditKind, String)>[];
  Completer<AuditReport>? pending;
  int historyFetches = 0;

  @override
  Future<AuditReport> runAudit(AuditKind kind, String websiteUrl) {
    calls.add((kind, websiteUrl));
    pending = Completer<AuditReport>();
    return pending!.future;
  }

  @override
  Future<List<AuditHistoryRow>> fetchFullSiteAudits() async {
    historyFetches++;
    if (historyError != null) throw historyError!;
    return history;
  }
}

List<AuditHistoryRow> _rows() => [
      for (var i = 0; i < 3; i++)
        AuditHistoryRow(
          id: 'abcdef12345$i',
          trackCode: 'AUD-12345$i',
          fullUrl: 'https://site$i.com',
          type: ['SEO Audit', 'Performance Audit', 'Accessibility Audit'][i],
          auditDate: 'Nov 2$i, 2026, 10:00 AM',
          status: 'completed',
          raw: {'full_site_auditTableHtml': '<p>report $i</p>'},
        ),
    ];

Future<void> _pump(WidgetTester tester, {required bool dark, required _FakeAuditApi api}) async {
  tester.view.physicalSize = const Size(1360, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      auditApiProvider.overrideWithValue(api),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: const Scaffold(body: FullWebsiteAuditScreen()),
    ),
  ));
  await _wait(tester);
}

/// 10 × 100ms — never pumpAndSettle (the modal animates forever).
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _done(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 200));
}

/// Answers every request with [status] and [body].
class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);

  final int status;
  final Object? body;
  RequestOptions? last;
  Object? lastData;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    last = options;
    lastData = options.data;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

AuditApi _apiWith(_Adapter adapter) {
  final client = ApiClient(SessionStore());
  client.dio.httpClientAdapter = adapter;
  return AuditApi(client);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('audit tab: empty, tabs switch ($mode)', (tester) async {
      final api = _FakeAuditApi();
      await _pump(tester, dark: dark, api: api);

      expect(find.text('SEO & Site Audit'), findsOneWidget);
      expect(find.text('Full Website Audit'), findsOneWidget);
      expect(find.text('Real-Time SEO Audits'), findsOneWidget);
      expect(find.text("The ideas you'll get"), findsOneWidget);
      expect(find.text('255'), findsOneWidget);

      // Disabled with an empty URL.
      await tester.tap(find.text('Audit Website').last);
      await _wait(tester);
      expect(api.calls, isEmpty);
      expect(find.text('SEO Audit Report'), findsNothing);

      await tester.tap(find.text('Web Accessibility Audit'));
      await _wait(tester);
      expect(find.text('Paving the Way to a Barrier-Free Web'), findsOneWidget);
      expect(find.text('Issue severity'), findsOneWidget);
      expect(find.text('288'), findsOneWidget);

      await tester.tap(find.text('Performance Optimization'));
      await _wait(tester);
      expect(find.text('Comprehensive Performance Audit Insights'), findsOneWidget);
      expect(find.text('METRICS'), findsOneWidget);
      expect(find.text('58'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('audit modal: running → report, Esc ($mode)', (tester) async {
      final api = _FakeAuditApi();
      await _pump(tester, dark: dark, api: api);

      await tester.enterText(find.byType(TextField), '  https://acme.com ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _wait(tester);

      expect(api.calls, [(AuditKind.seo, 'https://acme.com')]);
      expect(find.text('SEO Audit Report'), findsOneWidget);
      expect(find.text('SCANNING'), findsOneWidget);
      expect(find.text('Scanning your website...'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // ~1.2% every 60ms: past 20% after 1s+ → phase 2.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Evaluating accessibility requirements...'), findsOneWidget);
      expect(find.text('Active'), findsNothing);

      // Esc is ignored while scanning.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('SEO Audit Report'), findsOneWidget);

      api.pending!.complete(const AuditReport(reportHtml: '<h1>Report</h1>', historyTableHtml: ''));
      await _wait(tester);
      expect(find.text('Your report is ready'), findsOneWidget);
      expect(find.text('Open report'), findsOneWidget);
      expect(find.text('Save as HTML'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('SEO Audit Report'), findsNothing);
      await _done(tester);
    });

    testWidgets('audit modal: failure and retry, accessibility ($mode)', (tester) async {
      final api = _FakeAuditApi();
      await _pump(tester, dark: dark, api: api);

      await tester.tap(find.text('Web Accessibility Audit'));
      await _wait(tester);
      await tester.enterText(find.byType(TextField), 'https://acme.com');
      await tester.pump();
      await tester.tap(find.text('Audit Website').last);
      await _wait(tester);

      expect(find.text('Web Accessibility Audit Report'), findsOneWidget);
      expect(find.text('Preparing accessibility scan...'), findsOneWidget);
      expect(find.text('Evaluating ARIA Landmarks'), findsOneWidget);

      api.pending!.completeError(const AuditFailure('The website URL field must be a valid URL.'));
      await _wait(tester);
      expect(find.text('Audit Failed'), findsOneWidget);
      expect(find.text('The website URL field must be a valid URL.'), findsOneWidget);

      await tester.tap(find.text('Try Again'));
      await _wait(tester);
      expect(api.calls.length, 2);
      expect(find.text('SCANNING'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await _wait(tester);
      expect(find.text('Web Accessibility Audit Report'), findsNothing);
      await _done(tester);
    });

    testWidgets('performance modal scanning ($mode)', (tester) async {
      final api = _FakeAuditApi();
      await _pump(tester, dark: dark, api: api);
      await tester.tap(find.text('Performance Optimization'));
      await _wait(tester);
      await tester.enterText(find.byType(TextField), 'https://acme.com');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _wait(tester);
      expect(api.calls.single.$1, AuditKind.performance);
      expect(find.text('Performance Optimization Audit'), findsOneWidget);
      expect(find.text('Measuring page load speed...'), findsOneWidget);
      // No phase card on this modal.
      expect(find.text('SCANNING'), findsNothing);
      await _done(tester);
    });

    testWidgets('history: results, list view, menu ($mode)', (tester) async {
      final api = _FakeAuditApi(history: _rows());
      await _pump(tester, dark: dark, api: api);

      await tester.tap(find.text('Audit History'));
      await _wait(tester);
      expect(api.historyFetches, 1);
      expect(find.text('Site Audit History'), findsOneWidget);
      expect(find.text('AUD-123450'), findsNWidgets(2)); // title + Track Code row
      expect(find.text('Showing 1 to 3 of 3 entries'), findsOneWidget);
      expect(find.text('completed'), findsNWidgets(3));

      await tester.enterText(find.byType(TextField), 'site1');
      await _wait(tester);
      expect(find.text('Showing 1 to 1 of 1 entries'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await _wait(tester);

      await tester.tap(find.byTooltip('List view'));
      await _wait(tester);
      expect(find.text('TRACK CODE'), findsOneWidget);
      expect(find.text('ACTIONS'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('TRACK CODE'));
      await _wait(tester);
      await tester.tap(find.text('TRACK CODE'));
      await _wait(tester);
      // Descending: the last code comes first.
      final first = tester.getTopLeft(find.text('AUD-123452')).dy;
      final last = tester.getTopLeft(find.text('AUD-123450')).dy;
      expect(first, lessThan(last));

      await tester.tap(find.byTooltip('Actions').first);
      await _wait(tester);
      expect(find.text('View Details'), findsOneWidget);
      expect(find.text('Download Report'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _wait(tester);
      expect(find.text('Delete audit'), findsOneWidget);
      expect(find.textContaining('Are you sure you want to delete audit AUD-123452?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await _wait(tester);
      expect(find.text('Delete audit'), findsNothing);

      // Per-page select is a keyboard list too.
      await tester.tap(find.byTooltip('Entries per page'));
      await _wait(tester);
      expect(find.text('50'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('50'), findsNothing);

      // Back and forth refetches, like the web.
      await tester.tap(find.text('Audit Website'));
      await _wait(tester);
      await tester.tap(find.text('Audit History'));
      await _wait(tester);
      expect(api.historyFetches, 2);
      await _done(tester);
    });

    testWidgets('history: empty and error ($mode)', (tester) async {
      await _pump(tester, dark: dark, api: _FakeAuditApi());
      await tester.tap(find.text('Audit History'));
      await _wait(tester);
      expect(find.text('No audits found'), findsOneWidget);
      expect(find.text('Run your first audit to see results here.'), findsOneWidget);
      await _done(tester);

      final api = _FakeAuditApi(historyError: const AuditFailure('Session expired. Please log in again.'));
      await _pump(tester, dark: dark, api: api);
      await tester.tap(find.text('Audit History'));
      await _wait(tester);
      expect(find.text('Session expired. Please log in again.'), findsOneWidget);
      await tester.tap(find.text('Try Again'));
      await _wait(tester);
      expect(api.historyFetches, 2);
      await _done(tester);
    });
  }

  group('AuditApi unwrapping', () {
    test('SEO success rewrites asset paths and posts the web body', () async {
      final adapter = _Adapter(200, {
        'full_site_auditTableHtml': '<img src="/assets/a.png"><link href="/assets/b.css">',
        'fullsiteauditTableHtml': '<form action="/api/x"></form>',
      });
      final report = await _apiWith(adapter).runAudit(AuditKind.seo, '  https://acme.com ');
      expect(adapter.last!.path, '/audit-website-seo-audit');
      expect(adapter.last!.method, 'POST');
      expect(adapter.lastData, {'seo_audit_website_url': 'https://acme.com'});
      expect(report.reportHtml,
          '<img src="https://api.woxelo.com/assets/a.png"><link href="https://api.woxelo.com/assets/b.css">');
      expect(report.historyTableHtml, '<form action="https://api.woxelo.com/api/x"></form>');
    });

    test('validation errors: first message, field name cleaned', () async {
      final seo = _apiWith(_Adapter(422, {
        'message': 'x',
        'errors': {
          'seo_audit_website_url': ['The seo audit website url field must be a valid URL.'],
        },
      }));
      expect(
          () => seo.runAudit(AuditKind.seo, 'bad'),
          throwsA(isA<AuditFailure>()
              .having((e) => e.message, 'message', 'The website URL field must be a valid URL.')));

      final perf = _apiWith(_Adapter(422, {
        'errors': {
          'performance_optimization_audit_website_url': ['The performance optimization audit website url is required.'],
        },
      }));
      expect(() => perf.runAudit(AuditKind.performance, 'x'),
          throwsA(isA<AuditFailure>().having((e) => e.message, 'message', 'The website URL is required.')));
    });

    test('no report / server error messages', () async {
      expect(() => _apiWith(_Adapter(200, {'message': 'Nope'})).runAudit(AuditKind.accessibility, 'x'),
          throwsA(isA<AuditFailure>()
              .having((e) => e.message, 'message', 'Accessibility audit failed. No report was returned.')));
      expect(() => _apiWith(_Adapter(200, {})).runAudit(AuditKind.performance, 'x'),
          throwsA(isA<AuditFailure>()
              .having((e) => e.message, 'message', 'Performance audit failed. No report was returned.')));
      expect(() => _apiWith(_Adapter(500, {})).runAudit(AuditKind.seo, 'x'),
          throwsA(isA<AuditFailure>().having((e) => e.message, 'message', 'Request failed (500)')));
    });

    test('history normalisation and sort', () async {
      final adapter = _Adapter(200, {
        'data': [
          {'id': 7, 'url': 'https://a.com', 'created_at': '2026-11-20T10:00:00'},
          {'_id': '0123456789abcdef', 'websiteUrl': 'https://b.com', 'type': 'SEO Audit', 'created_at': '2026-11-22T09:30:00'},
          {'code': 'X-1', 'createdAt': 'garbage'},
          {},
        ],
      });
      final rows = await _apiWith(adapter).fetchFullSiteAudits();
      expect(adapter.last!.path, '/website-audit');
      expect(rows.map((r) => r.trackCode), ['AUD-89abcdef', 'AUD-7', 'X-1', 'AUD-00AUD4']);
      expect(rows[0].auditDate, 'Nov 22, 2026, 9:30 AM');
      expect(rows[1].fullUrl, 'https://a.com');
      expect(rows[1].type, 'Full Site Audit');
      expect(rows[1].status, 'completed');
      expect(rows[2].auditDate, 'Invalid date');
      expect(rows[3].auditDate, 'Unknown date');
      expect(rows[3].id, 'audit-4');
      expect(rows[3].fullUrl, 'N/A');
    });

    test('history errors', () async {
      expect(() => _apiWith(_Adapter(500, {'message': 'Boom'})).fetchFullSiteAudits(),
          throwsA(isA<AuditFailure>().having((e) => e.message, 'message', 'Failed to fetch audit history: Boom')));
      expect(() => _apiWith(_Adapter(200, {'data': {'data': []}})).fetchFullSiteAudits(),
          throwsA(isA<AuditFailure>().having(
              (e) => e.message, 'message', 'Unexpected response format from server - expected array of audits')));
    });
  });
}
