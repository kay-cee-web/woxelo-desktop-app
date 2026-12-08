import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/analytics/analytics_api.dart';
import 'package:woxelo_desktop/features/analytics/analytics_shared.dart';
import 'package:woxelo_desktop/features/analytics/website_statistics_screen.dart';

class _FakeApi implements WebsiteStatisticsApi {
  _FakeApi({this.failStats = false, this.failPlatform = false, this.failDetails = false, this.emptyDetails = false});

  final bool failStats;
  final bool failPlatform;
  final bool failDetails;
  final bool emptyDetails;
  final calls = <String>[];

  static List<PlatformRecord> _orders() => [
        {
          'id': 1,
          'created_at': '2026-11-20T10:00:00Z',
          'first_name': 'Ada',
          'last_name': 'Obi',
          'email': 'ada@example.com',
          'total': 15000,
          'payment_method': 'card',
          'payment_status': 'paid',
          'platformuser_id': 7,
          'track_code': 'TRK1234567890ABC',
          'address': 'Lekki',
          'city': 'Lagos',
          'country': 'NG',
          'phone': '0800',
          'items': [
            {'id': 1, 'name': 'Shoe', 'price': 5000, 'quantity': 3, 'currency': 'NGN', 'status': 1, 'image': '/tmp/a.png'},
          ],
        },
        {
          'id': 2,
          'created_at': '2026-11-20T12:30:00Z',
          'customer': 'Walk-in',
          'total': 2000,
          'payment_status': 'pending',
          'status': 'pending',
          'delivery_status': 'processing',
        },
        for (var i = 3; i <= 12; i++)
          {
            'id': i,
            'created_at': '2026-11-21T09:00:00Z',
            'first_name': 'Buyer$i',
            'total': 100 * i,
            'payment_status': 'failed',
            'platformuser_id': 7,
          },
      ];

  static PlatformData platform() => {
        'orders': _orders(),
        'users': [
          {'id': 1, 'first_name': 'bola', 'last_name': 'Ade', 'email': 'bola@example.com', 'city': 'Abuja', 'created_at': '2026-11-21T08:00:00Z'},
          {'id': 2, 'first_name': 'Chi', 'created_at': '2026-11-22T08:00:00Z'},
        ],
        'reviews': [
          {'id': 1, 'name': 'Rita', 'email': 'rita@example.com', 'review_star': 4, 'review': 'Lovely', 'created_at': '2026-11-22T08:00:00Z'},
          {'id': 2, 'name': 'Sam', 'review_star': 5, 'review': 'Great', 'created_at': '2026-11-22T09:00:00Z'},
        ],
        'comments': [
          {'id': 1, 'author': 'Dee', 'comment': 'Nice site', 'created_at': '2026-11-23T08:00:00Z'},
        ],
        'formdata': [
          {
            'id': 1,
            'project_id': 9,
            'email_address': 'eve@example.com',
            'data': '{"full_name":"Eve","message":"Hello","project_id":"9"}',
            'created_at': '2026-11-23T10:00:00Z',
          },
        ],
      };

  @override
  Future<ProjectStats> fetchProjectStats(String projectId) async {
    calls.add('stats:$projectId');
    if (failStats) throw const ApiException('Stats are down');
    return ProjectStats.fromResponse({
      'data': {
        'visitors': {'today': 5, 'week': 40, 'month': 1500},
        'page_views': {'today': 12, 'week': 90, 'month': 300},
        'online_users': 3,
        'traffic_sources': [
          {'source': 'Direct', 'visitors': 10},
          {'source': 'Google', 'visitors': 5},
          {'source': 'Facebook', 'visitors': 0},
        ],
      },
    });
  }

  @override
  Future<PlatformData> fetchPlatformData(String projectId) async {
    calls.add('platform:$projectId');
    if (failPlatform) throw const ApiException('Platform is down');
    return platform();
  }

  @override
  Future<List<VisitorRow>> fetchStatisticDetails(
      {required String projectId, required String dataType, required String timeRange}) async {
    calls.add('details:$dataType:$timeRange');
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (failDetails) throw const ApiException('Details are down');
    if (emptyDetails) return const [];
    return [
      VisitorRow.fromApi({
        'visitor_id': 'abc-123',
        'country': 'Nigeria',
        'country_code': 'NG',
        'flag': '🇳🇬',
        'ip': '10.0.0.1',
        'browser': 'Chrome',
        'page': '/home',
        'traffic_source': 'Google',
      }),
      VisitorRow.fromApi({'visitor_id': 'def-456'}),
    ];
  }

  @override
  Future<void> updateOrderDeliveryStatus(Object? platformUserId, Object? orderId, String deliveryStatus) async {
    calls.add('delivery:$orderId:$deliveryStatus');
    if (platformUserId == null) throw const ApiException('Platform user ID is required');
  }
}

Future<void> _pump(WidgetTester tester,
    {required bool dark, required _FakeApi api, String? projectId = '42', String? name = 'My Site'}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [websiteStatisticsApiProvider.overrideWithValue(api)],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        body: WebsiteStatisticsScreen(
          slug: 'website123_abc',
          projectId: projectId,
          projectName: name,
          projectType: 'website',
        ),
      ),
    ),
  ));
  await _wait(tester);
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _wait(tester);
}

Finder get _page => find.byType(Scrollable).first;

Future<void> _scrollTo(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200, scrollable: _page);
  await _wait(tester);
}

Future<void> _closeByBackdrop(WidgetTester tester) async {
  await tester.tapAt(const Offset(5, 5));
  await _wait(tester);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('formatting helpers', () {
    expect(formatNumber(null), '0');
    expect(formatNumber('abc'), '0');
    expect(formatNumber(999), '999');
    expect(formatNumber(1500), '1.5k');
    expect(formatNumber('12'), '12');
    expect(dateKey('2026-11-20T23:30:00Z'), '2026-11-20');
    expect(dateKey('2026-11-20'), '2026-11-20');
    expect(dateKey('nope'), '');
    expect(dateKey(null), '');
    expect(longDay('2026-11-20'), 'Friday, November 20');
    expect(chartDay('2026-11-20'), 'Nov 20');
    expect(shortDate(null), 'Invalid Date');
    expect(jsLocale(15000), '15,000');
    expect(jsLocale('15000.00'), '15000.00');
    expect(rangeByValue('bogus').value, '30d');
    expect(TablePagination.pagesFor(1, 5), [1, 2, 3, 4, 5]);
    expect(TablePagination.pagesFor(2, 20), [1, 2, 3, 4, 5, null, 20]);
    expect(TablePagination.pagesFor(10, 20), [1, null, 9, 10, 11, null, 20]);
    expect(TablePagination.pagesFor(19, 20), [1, null, 16, 17, 18, 19, 20]);
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('cards, range switch, tabs, pagination, chart ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, dark: dark, api: api);
      expect(api.calls, containsAll(['stats:42', 'platform:42']));

      // Breadcrumb + title.
      expect(find.text('Projects'), findsOneWidget);
      expect(find.text('My Site'), findsOneWidget);
      expect(find.text('Analytics'), findsNWidgets(2));

      // Default range 30d.
      expect(find.text('1.5k'), findsOneWidget);
      expect(find.text('300'), findsOneWidget);
      expect(find.text('This Month'), findsNWidgets(2));
      expect(find.text('Right now'), findsOneWidget);
      expect(find.text('3 on the site now'), findsOneWidget);
      expect(find.text('Updated on each refresh'), findsOneWidget);
      expect(find.text('2 active channels'), findsOneWidget);
      expect(find.text('Direct'), findsOneWidget);
      expect(find.text('Facebook'), findsNothing, reason: 'channels without traffic are not active');
      expect(find.byKey(const ValueKey('trend-marker-month')), findsNWidgets(2));
      expect(find.text('View Details'), findsNWidgets(4));

      // Range switch re-reads the buckets; no refetch.
      final before = api.calls.length;
      await _tap(tester, find.text('24h').first);
      expect(find.text('Today'), findsNWidgets(2));
      expect(find.text('5'), findsWidgets);
      expect(find.text('12'), findsWidgets);
      expect(find.byKey(const ValueKey('trend-marker-today')), findsNWidgets(2));
      await _tap(tester, find.text('7d').first);
      expect(find.text('This Week'), findsNWidgets(2));
      expect(find.text('40'), findsOneWidget);
      expect(find.text('90'), findsOneWidget);
      expect(api.calls.length, before);
      expect(tester.takeException(), isNull);

      // Platform data: orders, 12 rows over two pages.
      expect(find.text('Platform Data'), findsOneWidget);
      expect(find.text('12 orders total'), findsOneWidget);
      expect(find.text('#1'), findsOneWidget);
      expect(find.text('Ada Obi'), findsOneWidget);
      expect(find.text('Walk-in'), findsOneWidget);
      expect(find.text('₦15,000'), findsWidgets);
      expect(find.text('Card'), findsOneWidget);
      expect(find.text('Paid'), findsWidgets);
      expect(find.text('Failed'), findsWidgets);
      expect(find.text('Processing'), findsOneWidget);
      expect(find.text('Buyer11'), findsNothing);
      await _scrollTo(tester, find.text('Showing 1–10 of 12'));
      await _tap(tester, find.text('2').last);
      expect(find.text('Showing 11–12 of 12'), findsOneWidget);
      expect(find.text('Buyer11'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Activity chart for orders.
      await _scrollTo(tester, find.text('Activity Over Time'));
      expect(find.text('Orders trend across all dates'), findsOneWidget);
      expect(find.text('Revenue'), findsOneWidget);
      expect(find.text('₦15,000'), findsWidgets);
      expect(find.text('Click a point for details'), findsOneWidget);
      for (final d in ['20', '21', '22', '23']) {
        expect(find.byKey(ValueKey('chart-point-2026-11-$d')), findsOneWidget);
      }
      // Hover draws the tooltip.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('chart-point-2026-11-20'))));
      await _wait(tester);
      expect(tester.takeException(), isNull);

      // Every tab: table and chart switch together; page resets to 1.
      await _scrollTo(tester, find.text('Platform Data'));
      await _tap(tester, find.text('Users'));
      expect(find.text('2 users total'), findsOneWidget);
      expect(find.text('bola Ade'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('Abuja'), findsOneWidget);
      expect(find.text('Nov 21, 2026'), findsWidgets);
      expect(find.textContaining('Showing'), findsNothing);

      await _tap(tester, find.text('Reviews'));
      expect(find.text('2 reviews total'), findsOneWidget);
      expect(find.text('“Lovely”'), findsOneWidget);
      await _scrollTo(tester, find.text('Avg Rating'));
      expect(find.text('4.5 ★'), findsOneWidget);

      await _scrollTo(tester, find.text('Platform Data'));
      await _tap(tester, find.text('Comments'));
      expect(find.text('Dee'), findsOneWidget);
      expect(find.text('Nice site'), findsOneWidget);

      await _tap(tester, find.text('Form data'));
      expect(find.text('1 form data total'), findsOneWidget);
      expect(find.text('Platform Type'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('website'), findsOneWidget);
      expect(find.text('eve@example.com'), findsOneWidget);
      expect(find.text('Full Name: Eve', findRichText: true), findsOneWidget);
      expect(find.text('Message: Hello', findRichText: true), findsOneWidget);
      expect(find.textContaining('Project Id', findRichText: true), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('visitor details modal ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, dark: dark, api: api);

      // Opens straight away with a loader, then fills.
      await tester.tap(find.text('View Details').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Total Visitors — This Month'), findsOneWidget);
      expect(find.text('Loading…'), findsOneWidget);
      await _wait(tester);
      expect(api.calls.last, 'details:visitor:month');
      expect(find.text('2 records'), findsOneWidget);
      for (final h in ['SESSION KEY', 'COUNTRY', 'CODE & FLAG', 'IP ADDRESS', 'BROWSER', 'PAGE', 'SOURCE']) {
        expect(find.text(h), findsOneWidget);
      }
      expect(find.text('abc-123'), findsOneWidget);
      expect(find.text('Nigeria'), findsOneWidget);
      expect(find.text('10.0.0.1'), findsOneWidget);
      expect(find.text('Chrome'), findsOneWidget);
      expect(find.text('/home'), findsOneWidget);
      expect(find.text('🌍'), findsOneWidget);
      expect(find.text('Click outside or press Esc to close'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // X closes.
      await _tap(tester, find.byTooltip('Close'));
      expect(find.text('Total Visitors — This Month'), findsNothing);

      // Range drives the card's request; Esc closes.
      await _tap(tester, find.text('24h').first);
      await _tap(tester, find.text('View Details').at(2));
      expect(find.text('Page Views — Today'), findsOneWidget);
      expect(api.calls.last, 'details:page_view:today');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Page Views — Today'), findsNothing);

      // Online and Traffic Sources ignore the range; the backdrop closes.
      await _tap(tester, find.text('View Details').at(1));
      expect(find.text('Online Visitors'), findsNWidgets(2));
      expect(api.calls.last, 'details:online:today');
      await _closeByBackdrop(tester);
      await _tap(tester, find.text('View Details').at(3));
      expect(api.calls.last, 'details:traffic_source:month');
      await _closeByBackdrop(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('visitor details empty and error ($mode)', (tester) async {
      await _pump(tester, dark: dark, api: _FakeApi(emptyDetails: true));
      await _tap(tester, find.text('View Details').first);
      expect(find.text('0 records'), findsOneWidget);
      expect(find.text('No visitor data found for this time period'), findsOneWidget);
      await _closeByBackdrop(tester);

      await _pump(tester, dark: dark, api: _FakeApi(failDetails: true));
      await _tap(tester, find.text('View Details').first);
      expect(find.text('No visitor data found for this time period'), findsOneWidget);
      await _closeByBackdrop(tester);
      expect(find.text('Details are down'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('chart points open day modals ($mode)', (tester) async {
      await _pump(tester, dark: dark, api: _FakeApi());

      Future<void> point(String day) async {
        await _scrollTo(tester, find.byKey(ValueKey('chart-point-$day')));
        await _tap(tester, find.byKey(ValueKey('chart-point-$day')));
      }

      // Orders on the 20th: two orders, one with items and an address.
      await point('2026-11-20');
      expect(find.text('Orders — Friday, November 20'), findsOneWidget);
      expect(find.text('2 orders • ₦17,000 total'), findsOneWidget);
      expect(find.text('Ada Obi'), findsWidgets);
      expect(find.text('#1 · TRK123456789…'), findsOneWidget);
      expect(find.text('Completed'), findsNothing);
      expect(find.text('Pending'), findsWidgets);
      expect(find.text('1 ITEM'), findsOneWidget);
      expect(find.text('Shoe'), findsOneWidget);
      expect(find.text('₦5,000 × 3'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Order total'), findsOneWidget);
      expect(find.text('Shipping address'), findsOneWidget);
      expect(find.text('Lekki, Lagos, NG'), findsOneWidget);
      expect(find.text('Payment status'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await _closeByBackdrop(tester);

      // A day with no orders (the 22nd only has users and reviews).
      await point('2026-11-22');
      expect(find.text('No orders for this date'), findsOneWidget);
      expect(find.text('0 orders • ₦0 total'), findsOneWidget);
      await _closeByBackdrop(tester);

      // Users.
      await _scrollTo(tester, find.text('Platform Data'));
      await _tap(tester, find.text('Users'));
      await point('2026-11-21');
      expect(find.text('Users — Saturday, November 21'), findsOneWidget);
      expect(find.text('1 users on this day'), findsOneWidget);
      expect(find.text('Joined'), findsWidgets);
      expect(find.text('11/21/2026'), findsOneWidget);
      await _closeByBackdrop(tester);

      // Reviews.
      await _scrollTo(tester, find.text('Platform Data'));
      await _tap(tester, find.text('Reviews'));
      await point('2026-11-22');
      expect(find.text('Reviews — Sunday, November 22'), findsOneWidget);
      expect(find.text('“Great”'), findsWidgets);
      await _closeByBackdrop(tester);

      // Comments; a day without any.
      await _scrollTo(tester, find.text('Platform Data'));
      await _tap(tester, find.text('Comments'));
      await point('2026-11-23');
      expect(find.text('Comments — Monday, November 23'), findsOneWidget);
      expect(find.text('Nice site'), findsWidgets);
      await _closeByBackdrop(tester);
      await point('2026-11-20');
      expect(find.text('No comments for this date'), findsOneWidget);
      await _closeByBackdrop(tester);

      // Form data: system keys hidden.
      await _scrollTo(tester, find.text('Platform Data'));
      await _tap(tester, find.text('Form data'));
      await point('2026-11-23');
      expect(find.text('Form data — Monday, November 23'), findsOneWidget);
      expect(find.text('Email Address'), findsWidgets);
      expect(find.text('Data'), findsWidgets);
      expect(find.text('Project Id'), findsNothing);
      await _closeByBackdrop(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('delivery status saves or reverts ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, dark: dark, api: api);

      // Order 1 has a platform user: the change sticks.
      await _tap(tester, find.text('Pending').first);
      for (final s in ['Pending', 'Processing', 'Shipped', 'Out for Delivery', 'Delivered', 'Cancelled']) {
        expect(find.text(s), findsWidgets);
      }
      await _tap(tester, find.text('Shipped').last);
      expect(api.calls.last, 'delivery:1:shipped');
      expect(find.text('Shipped'), findsOneWidget);
      expect(find.text('Delivery status updated successfully'), findsOneWidget);

      // Order 2 has none: the request is rejected and the pill reverts.
      await _tap(tester, find.text('Processing').first);
      await _tap(tester, find.text('Delivered').last);
      expect(api.calls.last, 'delivery:2:delivered');
      expect(find.text('Processing'), findsOneWidget);
      expect(find.text('Delivered'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('load errors leave empty states ($mode)', (tester) async {
      await _pump(tester, dark: dark, api: _FakeApi(failStats: true, failPlatform: true));
      expect(find.text('Platform is down'), findsOneWidget);
      expect(find.text('Nobody on the site'), findsOneWidget);
      expect(find.text('Live count, not tied to the range'), findsOneWidget);
      expect(find.text('0 active channels'), findsOneWidget);
      expect(find.text('No channels yet'), findsOneWidget);
      expect(find.text('0 orders total'), findsOneWidget);
      expect(find.text('No orders yet'), findsOneWidget);
      await _scrollTo(tester, find.text('No orders data yet'));
      await _scrollTo(tester, find.text('Platform Data'));
      for (final (tab, empty) in [
        ('Users', 'No users yet'),
        ('Reviews', 'No reviews yet'),
        ('Comments', 'No comments yet'),
        ('Form data', 'No form submissions yet'),
      ]) {
        await _tap(tester, find.text(tab));
        expect(find.text(empty), findsOneWidget);
      }
      expect(find.text('No form data data yet'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Stats alone failing toasts its own message.
      await _pump(tester, dark: dark, api: _FakeApi(failStats: true));
      expect(find.text('Stats are down'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('missing project id ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, dark: dark, api: api, projectId: null, name: null);
      expect(find.text('website123_abc'), findsOneWidget, reason: 'the slug labels the crumb');
      expect(find.text("We couldn't find this project"), findsOneWidget);
      expect(find.text('Open this page from your project dashboard so we know which site to report on.'),
          findsOneWidget);
      expect(find.text('Project data not found. Please open this page from your project dashboard.'), findsOneWidget);
      expect(api.calls, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
