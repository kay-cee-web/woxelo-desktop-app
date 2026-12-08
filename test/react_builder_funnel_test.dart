import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/react_builder/builder_chrome.dart';
import 'package:woxelo_desktop/features/react_builder/panels/funnel/funnel_people_panels.dart';
import 'package:woxelo_desktop/features/react_builder/panels/funnel/funnel_shared.dart';
import 'package:woxelo_desktop/features/react_builder/panels/funnel/funnel_stats_panel.dart';
import 'package:woxelo_desktop/features/react_builder/panels/funnel/funnel_steps_panel.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_api.dart';
import 'package:woxelo_desktop/features/react_builder/react_site_session.dart';

import 'support/fake_react_builder_api.dart';

Map<String, dynamic> _step(int id, String type, String name, {Map<String, dynamic> extra = const {}}) => {
  'id': id,
  'position': id,
  'type': type,
  'name': name,
  'path': '/$type',
  'file': 'src/steps/$type.jsx',
  'variant_file': null,
  'ab': false,
  'ab_split': 50,
  'ab_winner': null,
  'paid': false,
  'offer': null,
  'bump': null,
  ...extra,
};

class _FunnelApi extends FakeReactBuilderApi {
  _FunnelApi() : super(product: ReactProduct.funnel, site: fakeSite());

  List<Map<String, dynamic>> stepList = [
    _step(1, 'optin', 'Free guide'),
    _step(2, 'checkout', 'Checkout', extra: {
      'offer': {'name': 'Course', 'price': 49, 'description': 'The full course'},
      'bump': {'name': 'Workbook', 'price': 9, 'description': '', 'enabled': false},
    }),
    _step(3, 'thankyou', 'Thanks', extra: {'variant_file': 'src/steps/thankyou.b.jsx', 'ab': true, 'ab_winner': 'b'}),
  ];
  List<Map<String, dynamic>>? savedSteps;
  Object? saveError;
  Object? stepsError;

  @override
  Future<List<Map<String, dynamic>>> steps(String slug) async {
    calls.add('steps');
    if (stepsError != null) throw stepsError!;
    return [for (final s in stepList) Map<String, dynamic>.from(s)];
  }

  @override
  Future<ReactReply> saveSteps(String slug, List<Map<String, dynamic>> steps) async {
    calls.add('saveSteps');
    // Through JSON, as the request would go.
    savedSteps = [for (final s in jsonDecode(jsonEncode(steps)) as List) Map<String, dynamic>.from(s as Map)];
    if (saveError != null) throw saveError!;
    stepList = savedSteps!;
    site = site!.copyWith({'updated_at': '2026-11-30T12:00:00Z'});
    return ReactReply({'message': 'Steps saved.', 'steps': stepList, 'funnel': site!.raw}, site);
  }

  @override
  Future<ReactReply> createVariant(String slug, Object stepId) async {
    calls.add('createVariant:$stepId');
    site = site!.copyWith({'status': 'queued'});
    return ReactReply({'funnel': site!.raw}, site);
  }

  @override
  Future<ReactReply> removeVariant(String slug, Object stepId) async {
    calls.add('removeVariant:$stepId');
    return ReactReply({'message': 'Version B removed.', 'funnel': site!.raw}, site);
  }

  @override
  Future<Map<String, dynamic>> stats(String slug, {int? days}) async {
    calls.add('stats:$days');
    return {
      'days': days,
      'totals': {
        'visitors': 120,
        'customers': 30,
        'buyers': 12,
        'orders': 14,
        'revenue': 686,
        'aov': 49,
        'conversion_rate': 10,
        'currency': 'USD',
      },
      'series': [
        {'day': '2026-11-28', 'visits': 30, 'revenue': 0},
        {'day': '2026-11-29', 'visits': 50, 'revenue': 98},
        {'day': '2026-11-30', 'visits': 40, 'revenue': 49},
      ],
      'steps': [
        {'id': 1, 'name': 'Free guide', 'type': 'optin', 'visits': 120, 'conversions': 30, 'revenue': 0, 'rate': 25},
        {
          'id': 3,
          'name': 'Thanks',
          'type': 'thankyou',
          'visits': 12,
          'conversions': 1,
          'revenue': 0,
          'ab': true,
          'ab_winner': 'b',
          'a': {'visits': 6, 'conversions': 0, 'revenue': 0},
          'b': {'visits': 6, 'conversions': 1, 'revenue': 0},
        },
      ],
    };
  }

  @override
  Future<ReactPage> customers(String slug, {int page = 1}) async {
    calls.add('customers:$page');
    return ReactPage(
      items: [
        page == 1
            ? {
                'id': 1,
                'name': 'Ada Lovelace',
                'email': 'ada@example.com',
                'phone': '+1 555 0100',
                'orders_count': 1,
                'total_spent': 49,
                'last_step': {'name': 'Checkout'},
                'data': {'name': 'Ada', 'company_size': '10-50'},
                'created_at': '2026-11-29T09:00:00Z',
              }
            : {'id': 2, 'email': 'grace@example.com', 'orders_count': 0, 'total_spent': 0, 'created_at': '2026-11-30T09:00:00Z'},
      ],
      currentPage: page,
      lastPage: 2,
      total: 2,
    );
  }

  @override
  Future<String> exportCustomers(String slug) async {
    calls.add('exportCustomers');
    return 'email,name\nada@example.com,Ada\n';
  }

  @override
  Future<ReactPage> orders(String slug, {int page = 1}) async {
    calls.add('orders:$page');
    return const ReactPage(
      items: [
        {'id': 7, 'status': 'paid', 'amount': 49, 'react_funnel_id': 3, 'created_at': '2026-11-30T09:00:00Z', 'meta': {'utm': 'ads'}},
      ],
      currentPage: 1,
      lastPage: 1,
      total: 1,
    );
  }
}

Future<void> _settle(WidgetTester tester, [int frames = 6]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Mounts [build]'s panel over a loaded session; returns what it notified.
Future<({List<String> notes, ReactSiteSession session})> _pump(
  WidgetTester tester,
  _FunnelApi api,
  Widget Function(BuilderPanelContext panel) build, {
  bool dark = false,
}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final session = ReactSiteSession(api: api, slug: 'acme', pollInterval: const Duration(hours: 1));
  await session.load();
  final notes = <String>[];
  final panel = BuilderPanelContext(
    api: api,
    session: session,
    notify: notes.add,
    close: () {},
    sendToChat: (_) {},
    openSection: (_) {},
  );
  await tester.pumpWidget(ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Scaffold(body: build(panel)),
    ),
  ));
  await _settle(tester);
  return (notes: notes, session: session);
}

/// Unmounts the panel and stops the session's timers.
Future<void> _done(WidgetTester tester, ReactSiteSession session) async {
  await tester.pumpWidget(const SizedBox());
  session.dispose();
  await tester.pump();
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('helpers follow the web', () {
    expect(stepTypeLabel('optin'), 'Opt-in');
    expect(stepTypeLabel('lead_magnet'), 'lead magnet');
    expect(stepTypeLabel(null), 'Step');
    expect(moneyIn('USD')(49), r'$49.00');
    expect(moneyIn(null)(12.0), '12');
    expect(fieldValue({'a': 1}), '{"a":1}');
    expect(capitalizeWords(fieldLabel('total_spent')), 'Total Spent');
    final saved = funnelStepForSaving({
      'id': 1,
      'ab_split': '40',
      'offer': {'name': 'x', 'price': '9.5'},
      'bump': {'name': 'y', 'price': ''},
    });
    expect(saved['ab_split'], 40);
    expect((saved['offer'] as Map)['price'], 9.5);
    expect((saved['bump'] as Map)['price'], '', reason: 'an empty price stays for the backend to reject');
  });

  for (final dark in [false, true]) {
    testWidgets('steps: load, edit, save body (${dark ? 'dark' : 'light'})', (tester) async {
      final api = _FunnelApi();
      final r = await _pump(tester, api, (p) => ReactFunnelStepsPanel(panel: p), dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('Saved changes reach your visitors when you publish.'), findsOneWidget);
      expect(find.text('1. Opt-in'), findsOneWidget);
      expect(find.text('2. Checkout'), findsOneWidget);
      expect(find.text('OFFER'), findsOneWidget);
      expect(find.text('ORDER BUMP'), findsOneWidget);
      expect(find.text('Create version B'), findsNWidgets(2));
      expect(find.text('Remove version B'), findsOneWidget);
      expect(find.text('Still testing'), findsNothing, reason: 'step 3 has a winner');
      expect(find.text('Version B'), findsOneWidget);

      // Rename the first step and price the offer.
      await tester.enterText(find.widgetWithText(TextField, 'Free guide'), 'Free ebook');
      await tester.enterText(find.widgetWithText(TextField, '49'), '59.5');
      // Turn on the bump: its fields appear.
      expect(find.widgetWithText(TextField, 'Workbook'), findsNothing);
      await tester.tap(find.text('Offer this at checkout'));
      await _settle(tester, 2);
      expect(find.widgetWithText(TextField, 'Workbook'), findsOneWidget);

      await tester.ensureVisible(find.text('Save steps'));
      await tester.tap(find.text('Save steps'));
      await _settle(tester);
      expect(api.calls, contains('saveSteps'));
      final body = api.savedSteps!;
      expect(body[0]['name'], 'Free ebook');
      expect(body[1]['offer']['price'], 59.5);
      expect(body[1]['bump']['enabled'], isTrue);
      expect(body[2]['ab_split'], 50);
      expect(find.text('Steps saved.'), findsOneWidget);
      expect(r.session.site!.updatedAt, '2026-11-30T12:00:00Z', reason: 'the reply reached the builder');
      expect(api.calls.where((c) => c == 'steps'), hasLength(2), reason: 'the new version reloads the list');
      expect(r.notes, isEmpty);
      expect(tester.takeException(), isNull);
      await _done(tester, r.session);
    });
  }

  testWidgets('steps: a 422 shows under its field; dirty blocks version B', (tester) async {
    final api = _FunnelApi()
      ..saveError = const ApiException('The name is required.',
          statusCode: 422, fieldErrors: {'steps.0.name': ['The name is required.']});
    final r = await _pump(tester, api, (p) => ReactFunnelStepsPanel(panel: p));
    await tester.enterText(find.widgetWithText(TextField, 'Free guide'), '');
    await tester.pump();
    // Unsaved changes: Create version B waits.
    await tester.tap(find.text('Create version B').first);
    await _settle(tester, 2);
    expect(find.text('Create version B?'), findsNothing);

    await tester.ensureVisible(find.text('Save steps'));
    await tester.tap(find.text('Save steps'));
    await _settle(tester);
    expect(r.notes, ['The name is required.']);
    expect(find.text('The name is required.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _done(tester, r.session);
  });

  testWidgets('steps: create and remove version B reach the builder', (tester) async {
    final api = _FunnelApi();
    final r = await _pump(tester, api, (p) => ReactFunnelStepsPanel(panel: p));
    await tester.tap(find.text('Create version B').first);
    await _settle(tester, 3);
    expect(find.text('Create version B?'), findsOneWidget);
    expect(find.text('The AI writes a second version of "Free guide". This uses AI tokens.'), findsOneWidget);
    await tester.tap(find.text('Create'));
    await _settle(tester, 3);
    expect(api.calls, contains('createVariant:1'));
    expect(r.session.site!.status, 'queued');
    expect(r.session.aiBusy, isTrue, reason: 'the builder now polls the AI run');

    // While the AI works nothing else changes.
    await tester.ensureVisible(find.text('Remove version B'));
    await tester.tap(find.text('Remove version B'));
    await _settle(tester, 3);
    expect(find.text('Remove version B?'), findsNothing);

    r.session.setSite(fakeSite());
    await _settle(tester, 2);
    await tester.tap(find.text('Remove version B'));
    await _settle(tester, 3);
    expect(find.text('"Thanks" goes back to one version.'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await _settle(tester, 3);
    expect(api.calls, contains('removeVariant:3'));
    expect(find.text('Version B removed.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _done(tester, r.session);
  });

  testWidgets('steps: empty and failed loads', (tester) async {
    final api = _FunnelApi()..stepList = [];
    final r = await _pump(tester, api, (p) => ReactFunnelStepsPanel(panel: p));
    expect(find.text("The funnel's steps appear here once it's built."), findsOneWidget);
    await _done(tester, r.session);

    final failing = _FunnelApi()..stepsError = const ApiException('Funnel not found.', statusCode: 404);
    final r2 = await _pump(tester, failing, (p) => ReactFunnelStepsPanel(panel: p));
    expect(r2.notes, ['Funnel not found.']);
    await _done(tester, r2.session);
  });

  for (final dark in [false, true]) {
    testWidgets('stats render and the period reloads (${dark ? 'dark' : 'light'})', (tester) async {
      final api = _FunnelApi();
      final r = await _pump(tester, api, (p) => ReactFunnelStatsPanel(panel: p), dark: dark);
      expect(tester.takeException(), isNull);
      expect(api.calls, contains('stats:30'));
      for (final label in ['Visitors', 'Customers', 'Buyers', 'Orders', 'Revenue', 'Average order', 'Conversion', 'Visits', 'By step']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('120'), findsOneWidget);
      expect(find.text(r'$686.00'), findsOneWidget);
      expect(find.text('10%'), findsOneWidget);
      expect(find.text('1. Free guide'), findsOneWidget);
      expect(find.text(r'120 visits · 30 conversions · $0.00 · 25%'), findsOneWidget);
      expect(find.text('Version B · winner'), findsOneWidget);
      expect(find.text('Version A'), findsOneWidget);
      expect(find.text('Nov 30: 40', findRichText: true), findsOneWidget, reason: 'the latest day by default');
      expect(find.bySemanticsLabel('Visits per day. Peak 50.'), findsOneWidget);

      await tester.tap(find.text('7 days'));
      await _settle(tester);
      expect(api.calls, contains('stats:7'));
      expect(tester.takeException(), isNull);
      await _done(tester, r.session);
    });
  }

  for (final dark in [false, true]) {
    testWidgets('customers: paging and CSV export (${dark ? 'dark' : 'light'})', (tester) async {
      final api = _FunnelApi();
      final saved = <String, Uint8List>{};
      final r = await _pump(
        tester,
        api,
        (p) => ReactFunnelCustomersPanel(
          panel: p,
          saveFile: (name, bytes) async {
            saved[name] = bytes;
            return null;
          },
        ),
        dark: dark,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('2 total'), findsOneWidget);
      expect(find.text('Ada Lovelace'), findsOneWidget);
      expect(find.text('ada@example.com'), findsOneWidget);
      expect(find.text('+1 555 0100'), findsOneWidget);
      expect(find.textContaining('1 order · '), findsOneWidget);
      expect(find.textContaining('Reached Checkout'), findsOneWidget);
      expect(find.text('Company Size'), findsOneWidget);
      expect(find.text('10-50'), findsOneWidget);

      await tester.tap(find.text('Load more'));
      await _settle(tester);
      expect(api.calls, contains('customers:2'));
      expect(find.text('grace@example.com'), findsOneWidget);
      expect(find.text('Load more'), findsNothing);

      await tester.tap(find.text('Export CSV'));
      await _settle(tester);
      expect(api.calls, contains('exportCustomers'));
      expect(utf8.decode(saved['acme-customers.csv']!), 'email,name\nada@example.com,Ada\n');
      expect(r.notes, isEmpty);
      expect(tester.takeException(), isNull);
      await _done(tester, r.session);
    });
  }

  for (final dark in [false, true]) {
    testWidgets('orders list every field the backend sends (${dark ? 'dark' : 'light'})', (tester) async {
      final api = _FunnelApi();
      final r = await _pump(tester, api, (p) => ReactFunnelOrdersPanel(panel: p), dark: dark);
      expect(tester.takeException(), isNull);
      expect(api.calls, contains('orders:1'));
      expect(find.text('1 total'), findsOneWidget);
      expect(find.text('Order #7'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('paid'), findsOneWidget);
      expect(find.text('{"utm":"ads"}'), findsOneWidget);
      expect(find.text('React Funnel Id'), findsNothing);
      expect(find.text('Load more'), findsNothing);
      await _done(tester, r.session);
    });
  }
}
