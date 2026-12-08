import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/website_builder/settings/delete_site_dialog.dart';
import 'package:woxelo_desktop/features/website_builder/settings/general_section.dart';
import 'package:woxelo_desktop/features/website_builder/settings/seo_section.dart';
import 'package:woxelo_desktop/features/website_builder/settings/website_settings_api.dart';
import 'package:woxelo_desktop/features/website_builder/settings/website_settings_drawer.dart';
import 'package:woxelo_desktop/features/website_builder/website_settings_bindings.dart';

typedef _Call = (String method, String path, Object? body);

/// Answers by method and path under the real API classes. [answer] goes first
/// and may throw; null falls through to the defaults. PATCH goes through a
/// real Dio whose only interceptor answers.
class _FakeClient implements ApiClient {
  _FakeClient() {
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) async {
      try {
        final data = await _run(options.method, options.path, options.data);
        handler.resolve(Response(requestOptions: options, data: data, statusCode: 200));
      } on ApiException catch (e) {
        handler.reject(DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          response: Response(requestOptions: options, statusCode: e.statusCode, data: e.body ?? {'message': e.message}),
        ));
      }
    }));
  }

  @override
  final Dio dio = Dio();
  final calls = <_Call>[];
  FutureOr<Object?> Function(String method, String path, Object? body)? answer;

  List<Map<String, dynamic>> pages = [
    {
      'id': 11,
      'data_category': '1700',
      'pagename': 'about',
      'meta_title': 'About us',
      'meta_description': null,
      'meta_keyword': 'a, b',
      'header_includes': '<!-- woxelo:analytics:start --><script>old()</script><!-- woxelo:analytics:end -->\n<meta name="x">',
    },
    {'id': 12, 'data_category': '1701', 'pagename': 'index', 'meta_title': 'Home', 'header_includes': null},
  ];

  static const _readPosts = ['/websites/builder-settings', '/platforms/project-statistics', '/platforms/platform-data'];

  List<_Call> get writes => [for (final c in calls) if (c.$1 != 'GET' && !_readPosts.contains(c.$2)) c];

  Future<Object?> _run(String method, String path, Object? body) async {
    calls.add((method, path, body));
    final own = await answer?.call(method, path, body);
    if (own != null) return own;
    if (path == '/projects/website/nexora-1') {
      return {
        'project': {
          'id': 337,
          'item': {'id': 9, 'pages': pages, 'favicon': ''},
        },
      };
    }
    if (path == '/websites/builder-settings') {
      return {
        'data': {
          'website': {'name': 'x', 'ga4_measurement_id': 'G-ABC123', 'meta_pixel_id': null, 'secret': 'no'},
        },
      };
    }
    if (path.endsWith('/versions')) {
      return {
        'versions': [
          {'id': 54, 'version': 1, 'created_at': '2026-10-01 10:00:00'},
          {'id': 55, 'version': 2, 'created_at': '2026-11-01 10:00:00', 'pagename': 'index'},
        ],
      };
    }
    if (path.startsWith('/projects-activity-log/')) {
      return {
        'logs': {
          'data': [
            {'id': 1, 'event': 'page_updated', 'created_at': '2026-11-30T10:00:00Z'},
          ],
        },
      };
    }
    if (path == '/integrations') return {'integrations': <Object>[]};
    if (path.startsWith('/platforms/')) return {'data': <String, Object>{}};
    if (method == 'GET') throw UnimplementedError('$method $path');
    return {'message': 'OK $path'};
  }

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, String? fallback}) => _run('GET', path, null);

  @override
  Future<dynamic> post(String path, {Object? body, String? fallback}) => _run('POST', path, body);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _Harness {
  final client = _FakeClient();
  final toasts = <(String, bool)>[];
  final events = <String>[];
  final shared = <String>[];
  String? picked = 'https://cdn.example/icon.png';

  bool open = false;
  Object? projectId = 337;
  Object? websiteId = 9;
  String slug = 'nexora-1';
  String tempName = 'nexora';
  String websiteUrl = 'nexora.woxelosites.com';
  String builderKind = 'website';
  bool published = false;
  bool canPublish = true;
  bool canDelete = true;
  bool optimizing = false;
  late StateSetter _set;

  void update(VoidCallback change) => _set(change);

  WebsiteSettingsBindings _bindings() => WebsiteSettingsBindings(
        slug: slug,
        projectId: projectId,
        websiteId: websiteId,
        siteName: 'Nexora',
        tempName: tempName,
        websiteUrl: websiteUrl,
        projectType: 'ecommerce',
        builderKind: builderKind,
        pages: const [
          {'id': 11, 'pagename': 'about'},
          {'id': 'local-1712', 'pagename': 'new'},
          {'id': 12, 'pagename': 'index'},
          {'id': 12, 'pagename': 'index copy'},
        ],
        isPublished: published,
        canPublish: canPublish,
        publishBlockedReason: canPublish ? '' : "There's nothing to publish yet — generate a page first.",
        canDelete: canDelete,
        deleteBlockedReason: canDelete ? '' : "There's no saved site to delete yet.",
        isOptimizing: optimizing,
        canOptimize: published,
        notify: (m, {error = false}) => toasts.add((m, error)),
        close: () => update(() => open = false),
        sendToChat: (t) {
          events.add('chat:$t');
          update(() => open = false);
        },
        onPublishToggle: () => events.add('publish'),
        onDeleteSite: () => events.add('delete'),
        onViewLive: () => events.add('live'),
        onUrlUpdated: (url) {
          events.add('url:$url');
          update(() {
            websiteUrl = url;
            tempName = toUrlName(url);
          });
        },
        onVersionRestored: () => events.add('restored'),
        onOptimizeWithAi: () => events.add('optimize'),
      );

  Future<void> pump(WidgetTester tester, {bool dark = false, Size size = const Size(1360, 900), bool openNow = true}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(client),
        websiteShareOpenerProvider.overrideWithValue((url) async {
          shared.add(url);
          return true;
        }),
        websiteFaviconPickerProvider.overrideWithValue((_) async => picked),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(builder: (context, set) {
            _set = set;
            return Stack(children: [
              const Center(child: Text('BUILDER')),
              Positioned.fill(child: WebsiteSettingsDrawer(open: open, bindings: _bindings())),
            ]);
          }),
        ),
      ),
    ));
    if (openNow) {
      update(() => open = true);
      await _settle(tester);
    }
  }

  Future<void> go(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).first);
    await _settle(tester, 6);
  }
}

Future<void> _settle(WidgetTester tester, [int frames = 8]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _settle(tester, 5);
}

Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField));

String _value(WidgetTester tester, String key) => tester.widget<TextField>(_field(key)).controller!.text;

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('field rules', () {
    expect(toUrlName(' https://My Shop!.woxelosites.com/x '), 'my-shop');
    expect(validateUrlName('ab'), 'Use at least 3 characters.');
    expect(validateUrlName('--'), 'Enter a name for your site address.');
    expect(validateUrlName('my-shop'), '');
    expect(buildSiteUrl('noxora'), 'https://noxora.woxelosites.com');
    expect(normalizeDomain('HTTPS://www.Techie.com/a'), 'techie.com');
    expect(validateDomain('techie'), startsWith('Enter a domain like'));
    expect(normalizeTracking('google_ads_conversion_id', ' 123456789 '), 'AW-123456789');
    expect(normalizeTracking('google_site_verification', '<meta name="g" content="abc" />'), 'abc');
    expect(isValidTrackingValue('gtm_container_id', 'nope'), isFalse);
    expect(isValidTrackingValue('gtm_container_id', ' '), isTrue);
    expect(trackingGroups.values.expand((k) => k).toSet(), trackingKeys.toSet());
    expect(trackingFields.keys.toSet(), trackingKeys.toSet());
    expect(stripAnalyticsBlock('a\n<!-- woxelo:analytics:start -->x<!-- woxelo:analytics:end -->\n'), 'a');
    expect(stripAnalyticsBlock('<!-- woxelo:analytics:end --><!-- woxelo:analytics:start -->'),
        '<!-- woxelo:analytics:end --><!-- woxelo:analytics:start -->');
  });

  group('page SEO route', () {
    SeoPage page() => SeoPage.fromJson(const {'id': 11, 'data_category': '1700', 'pagename': 'a b'}, 0);

    test('a 404 and a model mismatch try the next identifier, and what worked is remembered', () async {
      final client = _FakeClient();
      client.answer = (_, path, _) {
        if (path.contains('/11/')) throw const ApiException('Route not found.', statusCode: 404);
        if (path.contains('/1700/')) {
          throw const ApiException(r'Argument #3 ($page) must be of type App\Models\Websitepage, string given',
              statusCode: 500);
        }
        return null;
      };
      final api = WebsiteSettingsApi(client);
      await api.savePageSeo(slug: 's', page: page());
      await api.savePageSeo(slug: 's', page: page());
      expect(client.calls.map((c) => c.$2), [
        '/websites/s/pages/11/seo',
        '/websites/s/pages/1700/seo',
        '/websites/s/pages/a%20b/seo',
        '/websites/s/pages/a%20b/seo',
      ]);
    });

    test('a 405 is retried with the verb it names; a 422 ends the walk', () async {
      final client = _FakeClient();
      client.answer = (method, _, _) {
        if (method == 'POST') {
          throw const ApiException('The POST method is not supported. Supported methods: PATCH.', statusCode: 405);
        }
        return null;
      };
      await WebsiteSettingsApi(client).savePageSeo(slug: 's', page: page());
      expect(client.calls.map((c) => c.$1), ['POST', 'PATCH']);

      final strict = _FakeClient()..answer = (_, _, _) => throw const ApiException('Too long.', statusCode: 422);
      await expectLater(WebsiteSettingsApi(strict).savePageSeo(slug: 's', page: page()),
          throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Too long. (422)')));
      expect(strict.calls, hasLength(1));
    });
  });

  for (final (size, dark) in [
    (const Size(1360, 900), false),
    (const Size(1360, 900), true),
    (const Size(1265, 680), false),
    (const Size(1265, 680), true),
  ]) {
    testWidgets('every section loads and nothing is written (${size.width.toInt()}, ${dark ? 'dark' : 'light'})',
        (tester) async {
      final h = _Harness()..published = true;
      await h.pump(tester, dark: dark, size: size, openNow: false);
      expect(h.client.calls, isEmpty, reason: 'nothing is read while closed');
      expect(find.text('Site Settings'), findsNothing);
      h.update(() => h.open = true);
      await _settle(tester);
      final panel = tester.getRect(find
          .ancestor(of: find.text('Site Settings'), matching: find.byType(AnimatedPositioned))
          .first);
      expect(panel, Rect.fromLTRB(size.width - 640, 0, size.width, size.height), reason: '45% would be under 640');
      expect(find.text('General Settings'), findsOneWidget);
      expect(find.text('Unpublish site'), findsOneWidget);
      expect(find.text('Sharing options'), findsOneWidget);
      expect(find.text('nexora'), findsOneWidget);
      await _tap(tester, find.text('Connect a custom domain'));
      expect(find.text('ns2.woxelosites.com'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await h.go(tester, 'SEO');
      expect(find.text('SEO & Tracking'), findsOneWidget);
      expect(_value(tester, 'seo-meta_title'), 'Home', reason: 'index first');
      expect(find.text('1 tracking ID is configured'), findsOneWidget);
      for (final (tab, shows) in [
        ('Favicon', 'No favicon yet'),
        ('Pixels', 'TikTok Pixel ID'),
        ('Verification', 'Bing Webmaster Tools'),
        ('Meta data', 'Auto-optimize with AI'),
      ]) {
        await h.go(tester, tab);
        expect(find.text(shows), findsOneWidget);
        expect(tester.takeException(), isNull, reason: tab);
      }
      for (final (label, shows) in [
        ('Theme', 'COLOUR THEME'),
        ('Integrations', 'CONNECTED SERVICES'),
        ('Version History', 'Version 2'),
        ('Activity Logs', 'Page updated'),
        ('Analytics', 'Website Analytics'),
      ]) {
        await h.go(tester, label);
        expect(find.textContaining(shows), findsWidgets, reason: label);
        expect(tester.takeException(), isNull, reason: label);
      }
      expect(h.client.calls.map((c) => c.$2), contains('/projects-activity-log/337/activity'));
      expect(h.client.writes, isEmpty);
      expect(h.events, isEmpty);

      await tester.tap(find.byTooltip('Close settings'));
      await _settle(tester, 5);
      expect(find.text('Site Settings'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Esc and the backdrop close it, also after typing in a field', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester, 5);
    expect(h.open, isFalse);

    h.update(() => h.open = true);
    await _settle(tester);
    await tester.tapAt(const Offset(100, 400));
    await _settle(tester, 5);
    expect(h.open, isFalse);

    h.update(() => h.open = true);
    await _settle(tester);
    await _tap(tester, find.byTooltip('Edit site address'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester, 3);
    expect(h.open, isTrue, reason: 'the first Esc only leaves the field');
    expect(find.byKey(const ValueKey('site-address-name')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester, 5);
    expect(h.open, isFalse);
  });

  testWidgets('publish, unpublish, view live, delete and sharing call the builder', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    expect(find.text('Draft — not published'), findsOneWidget);
    expect(find.text('View live'), findsNothing);
    expect(find.text('Sharing options'), findsNothing);
    await _tap(tester, find.text('Publish site'));
    h.update(() => h.published = true);
    await tester.pump();
    await _tap(tester, find.text('Unpublish site'));
    await _tap(tester, find.text('View live'));
    await _tap(tester, find.text('Delete site'));
    expect(h.events, ['publish', 'publish', 'live', 'delete']);
    await _tap(tester, find.byTooltip('Share on WhatsApp'));
    expect(h.shared.single, 'https://wa.me/?text=Check%20out%20Nexora%20https%3A%2F%2Fnexora.woxelosites.com');

    h.update(() {
      h.published = false;
      h.canPublish = false;
      h.canDelete = false;
    });
    await tester.pump();
    expect(find.textContaining("There's nothing to publish yet"), findsOneWidget);
    expect(find.text("There's no saved site to delete yet."), findsOneWidget);
    await _tap(tester, find.text('Publish site'));
    await _tap(tester, find.text('Delete site'));
    expect(h.events, hasLength(4));
    expect(h.client.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the site address: validation, the request, the new name and an error', (tester) async {
    final h = _Harness();
    await h.pump(tester, size: const Size(1265, 680));
    h.client.answer = (_, path, body) => path == '/websites/update-website-url'
        ? {'temp_name': (body as Map)['temp_name'], 'message': 'Saved it.'}
        : null;
    final field = find.byKey(const ValueKey('site-address-name'));

    // The same name sends nothing.
    await _tap(tester, find.byTooltip('Edit site address'));
    await _tap(tester, find.byTooltip('Save address'));
    expect(field, findsNothing);
    expect(h.client.writes, isEmpty);

    await _tap(tester, find.byTooltip('Edit site address'));
    await tester.enterText(field, 'ab');
    await _tap(tester, find.byTooltip('Save address'));
    expect(find.text('Use at least 3 characters.'), findsOneWidget);
    expect(h.client.writes, isEmpty);

    await tester.enterText(field, 'https://My-Shop.woxelosites.com/');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester, 5);
    expect(h.client.writes.single.$2, '/websites/update-website-url');
    expect(h.client.writes.single.$3, {'temp_name': 'my-shop', 'slug': 'nexora-1'});
    expect(h.events, ['url:https://my-shop.woxelosites.com']);
    expect(h.toasts.single, ('Saved it.', false));
    expect(find.text('my-shop'), findsOneWidget);

    h.client.answer = (_, _, _) => throw const ApiException('That name is taken.', statusCode: 422);
    await _tap(tester, find.byTooltip('Edit site address'));
    await tester.enterText(field, 'other');
    await _tap(tester, find.byTooltip('Save address'));
    expect(find.text('That name is taken.'), findsOneWidget);
    expect(h.toasts.last, ('That name is taken.', true));
    expect(field, findsOneWidget, reason: 'what was typed stays');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a custom domain: validation, success, refusals', (tester) async {
    final h = _Harness();
    await h.pump(tester, size: const Size(1265, 680));
    await _tap(tester, find.text('Connect a custom domain'));
    final field = find.byKey(const ValueKey('custom-domain'));
    await _tap(tester, find.text('Connect domain'));
    expect(h.client.writes, isEmpty, reason: 'off while empty');
    await tester.enterText(field, 'techie');
    await tester.pump();
    await _tap(tester, find.text('Connect domain'));
    expect(find.text('Enter a domain like techie.com — without www or https://.'), findsOneWidget);
    expect(h.client.writes, isEmpty);

    await tester.enterText(field, 'https://www.Techie.com');
    await tester.pump();
    await _tap(tester, find.text('Connect domain'));
    expect(h.client.writes.single.$2, '/store-custom-domain');
    expect(h.client.writes.single.$3, {'website': 9, 'custom_domain': 'techie.com'});
    expect(find.textContaining('techie.com is connected.', findRichText: true), findsOneWidget);

    h.client.answer = (_, _, _) => {
          'success': false,
          'errors': {
            'custom_domain': ['Already connected.'],
          },
        };
    await tester.enterText(field, 'b.com');
    await tester.pump();
    await _tap(tester, find.text('Connect domain'));
    expect(find.text('Already connected.'), findsOneWidget);
    expect(h.toasts.last, ('Already connected.', true));
    expect(tester.takeException(), isNull);
  });

  testWidgets('meta data saves only the changed pages, without the old tracking block', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await h.go(tester, 'SEO');
    expect(find.text('All changes saved'), findsOneWidget, reason: 'taking the old block out is not an edit');
    await _tap(tester, find.text('Save Changes'));
    expect(h.client.writes, isEmpty);

    await _tap(tester, find.text('index'));
    await _tap(tester, find.text('about').last);
    expect(_value(tester, 'seo-meta_title'), 'About us');
    expect(_value(tester, 'seo-header_includes'), '<meta name="x">');
    await tester.enterText(_field('seo-meta_title'), 'About Nexora');
    await tester.pump();
    expect(find.text('12/60'), findsOneWidget);

    // Edits survive a look at another section.
    await h.go(tester, 'General');
    await h.go(tester, 'SEO');
    expect(_value(tester, 'seo-meta_title'), 'About Nexora');
    expect(find.text('You have unsaved changes'), findsOneWidget);

    await _tap(tester, find.text('Save Changes'));
    final (method, path, body) = h.client.writes.single;
    expect((method, path), ('POST', '/websites/nexora-1/pages/11/seo'));
    expect(body, {
      'meta_title': 'About Nexora',
      'meta_description': '',
      'meta_keywords': 'a, b',
      'header_includes': '<meta name="x">',
    });
    expect(find.text('All changes saved'), findsOneWidget);
    expect(h.toasts.single.$2, isFalse);

    h.client.answer = (_, path, _) =>
        path.endsWith('/seo') ? throw const ApiException('Server fault', statusCode: 500) : null;
    await tester.enterText(_field('seo-meta_title'), 'Again');
    await tester.pump();
    await _tap(tester, find.text('Save Changes'));
    expect(find.text('Couldn\'t save "about": Server fault (500)'), findsOneWidget);
    expect(find.text('You have unsaved changes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tracking: tidied, checked and sent whole, with the stored IDs kept', (tester) async {
    final h = _Harness();
    await h.pump(tester, size: const Size(1265, 680));
    await h.go(tester, 'SEO');
    await _tap(tester, find.text('Analytics').last); // The first is in the nav.
    expect(_value(tester, 'tracking-ga4_measurement_id'), 'G-ABC123');
    await tester.enterText(_field('tracking-gtm_container_id'), 'nope');
    await tester.pump();
    expect(find.text("Doesn't look like a valid Google Tag Manager Container ID."), findsOneWidget);
    await _tap(tester, find.text('Save tracking'));
    expect(h.client.writes, isEmpty);

    await tester.enterText(_field('tracking-gtm_container_id'), ' gtm-abcd12 ');
    FocusManager.instance.primaryFocus!.unfocus();
    await _settle(tester, 2);
    expect(_value(tester, 'tracking-gtm_container_id'), 'GTM-ABCD12');
    await _tap(tester, find.text('Save tracking'));
    final (method, path, body) = h.client.writes.single;
    expect((method, path), ('PATCH', '/websites/nexora-1/tracking'));
    expect(body, {
      for (final key in trackingKeys) key: '',
      'ga4_measurement_id': 'G-ABC123',
      'gtm_container_id': 'GTM-ABCD12',
    });
    expect(find.text('All changes saved'), findsOneWidget);

    h.client.answer = (_, path, _) => path.endsWith('/tracking') ? throw const ApiException('No.', statusCode: 403) : null;
    await tester.enterText(_field('tracking-hotjar_id'), '3456789');
    await tester.pump();
    await _tap(tester, find.text('Save tracking'));
    expect(find.text('No.'), findsOneWidget);
    expect(h.toasts.last, ('No.', true));
    expect(tester.takeException(), isNull);
  });

  testWidgets('stored values that could not be read can not be saved over', (tester) async {
    final h = _Harness();
    h.client.answer = (_, path, _) => path == '/websites/builder-settings'
        ? throw const ApiException('Tracking is down', statusCode: 500)
        : null;
    await h.pump(tester);
    await h.go(tester, 'SEO');
    await h.go(tester, 'Pixels');
    expect(find.text('Tracking is down'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await _tap(tester, find.text('Save tracking'));

    final api = WebsiteSettingsApi(h.client);
    expect(() => api.loadTracking('nexora-1'), throwsA(isA<ApiException>()));
    expect(h.client.writes, isEmpty);

    h.client.answer = (_, path, _) =>
        path.startsWith('/projects/website/') ? throw const ApiException('Settings are down', statusCode: 500) : null;
    h.update(() => h.open = false);
    await _settle(tester, 5);
    h.update(() => h.open = true);
    await _settle(tester);
    await h.go(tester, 'SEO');
    expect(find.text('Settings are down'), findsOneWidget);
    expect(find.text('Save Changes'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no pages yet: tracking still works', (tester) async {
    final h = _Harness()..client.pages = [];
    await h.pump(tester);
    await h.go(tester, 'SEO');
    expect(find.textContaining('This site has no saved pages yet.'), findsOneWidget);
    expect(find.text('Save Changes'), findsNothing);
    await h.go(tester, 'Pixels');
    expect(find.text('Save tracking'), findsOneWidget);
  });

  testWidgets('the favicon saves when picked, not when the gallery is closed', (tester) async {
    final h = _Harness()..picked = null;
    await h.pump(tester);
    await h.go(tester, 'SEO');
    await h.go(tester, 'Favicon');
    expect(find.text('Save Changes'), findsNothing);
    await _tap(tester, find.text('Choose from gallery'));
    expect(h.client.writes, isEmpty);

    h.client.answer = (_, _, _) => throw const ApiException(r'Undefined variable $filePath', statusCode: 500);
    h.picked = 'https://cdn.example/icon.png';
    await _tap(tester, find.text('Choose from gallery'));
    expect(find.text(r'Undefined variable $filePath'), findsOneWidget);
    expect(find.text('No favicon yet'), findsOneWidget);

    h.client.answer = null;
    await _tap(tester, find.text('Choose from gallery'));
    expect(h.client.writes.last.$2, '/websites/upload-favicon');
    expect(h.client.writes.last.$3, {'slug': 'nexora-1', 'favicon': 'https://cdn.example/icon.png'});
    expect(find.text('Favicon set'), findsOneWidget);
    tester.takeException(); // The test HTTP client answers images with a 400.
  });

  testWidgets('after an AI optimize the rows are read again; untouched columns keep what was typed', (tester) async {
    final h = _Harness()..published = true;
    await h.pump(tester);
    await h.go(tester, 'SEO');
    await tester.enterText(_field('seo-meta_keyword'), 'mine');
    await tester.pump();
    await _tap(tester, find.text('Optimize with AI'));
    expect(h.events, ['optimize']);
    h.update(() => h.optimizing = true);
    await tester.pump();
    expect(find.text('Optimizing…'), findsOneWidget);
    h.client.pages = [
      h.client.pages[0],
      {...h.client.pages[1], 'meta_title': 'AI title'},
    ];
    h.update(() => h.optimizing = false);
    await _settle(tester, 5);
    expect(_value(tester, 'seo-meta_title'), 'AI title');
    expect(_value(tester, 'seo-meta_keyword'), 'mine');
    expect(h.client.writes, isEmpty);
    await _tap(tester, find.text('Save Changes'));
    expect((h.client.writes.single.$3 as Map)['meta_title'], 'AI title');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a theme fills the chat', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await h.go(tester, 'Theme');
    await tester.tap(find.bySemanticsLabel(RegExp('Use the Ocean Blue theme')));
    await _settle(tester, 2);
    await tester.tap(find.text('OK'));
    await _settle(tester, 2);
    await tester.tap(find.text('Send to chat'));
    await _settle(tester, 5);
    expect(h.events.single, startsWith('chat:Apply this color theme'));
    expect(h.client.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restoring walks the saved pages with the same version', (tester) async {
    final h = _Harness();
    await h.pump(tester, size: const Size(1265, 680));
    h.client.answer = (_, path, _) {
      if (path.contains('/pages/website/11/')) throw const ApiException('Version not found', statusCode: 404);
      return path.endsWith('/restore') ? {'message': 'Rolled back.'} : null;
    };
    await h.go(tester, 'Version History');
    expect(find.text('2 saved versions'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Version 2')).dy, lessThan(tester.getTopLeft(find.text('Version 1')).dy));
    await tester.tap(find.text('Restore').first);
    await _settle(tester);
    expect(h.client.writes.map((c) => c.$2), [
      '/projects-version-history/337/pages/website/11/versions/55/restore',
      '/projects-version-history/337/pages/website/12/versions/55/restore',
    ], reason: 'no unsaved page, no page twice');
    expect(h.events, ['restored']);
    expect(h.toasts.single, ('Rolled back.', false));
    expect(h.client.calls.where((c) => c.$2.endsWith('/versions')), hasLength(2), reason: 'the list is read again');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a restore no page took is an error, and so is an unknown kind', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    h.client.answer =
        (_, path, _) => path.endsWith('/restore') ? throw const ApiException('Invalid page type.', statusCode: 422) : null;
    await h.go(tester, 'Version History');
    await tester.tap(find.text('Restore').first);
    await _settle(tester);
    expect(find.text('Invalid page type.'), findsOneWidget);
    expect(h.events, isEmpty);

    h.update(() => h.builderKind = '');
    await tester.pump();
    final before = h.client.writes.length;
    await tester.tap(find.text('Restore').first);
    await _settle(tester);
    expect(find.text('Missing project type'), findsOneWidget);
    expect(h.client.writes, hasLength(before));

    h.client.answer = (_, path, _) => throw const ApiException('History is down', statusCode: 500);
    await tester.tap(find.text('Refresh'));
    await _settle(tester);
    expect(find.text('History is down'), findsOneWidget);
    h.client.answer = null;
    await tester.tap(find.text('Try again'));
    await _settle(tester);
    expect(find.text('Version 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a site with no project, id, address or slug yet', (tester) async {
    final h = _Harness()
      ..projectId = null
      ..websiteId = null
      ..slug = ''
      ..tempName = ''
      ..websiteUrl = '';
    await h.pump(tester);
    expect(find.text('Your public URL appears here once the site is published.'), findsOneWidget);
    expect(find.text('No public address yet'), findsOneWidget);
    expect(find.text('Site slug'), findsNothing);
    for (final (label, shows) in [
      ('SEO', 'This site has no slug yet. Reload the project and try again.'),
      ('Version History', 'No earlier versions yet'),
      ('Activity Logs', 'This site isn’t linked to a project yet.'),
      ('Analytics', "Analytics aren't available yet"),
    ]) {
      await h.go(tester, label);
      expect(find.textContaining(shows), findsOneWidget, reason: label);
    }
    expect(h.client.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a save that answers after the drawer closed still reports', (tester) async {
    final h = _Harness();
    final gate = Completer<Object?>();
    await h.pump(tester);
    h.client.answer = (_, path, _) => path.endsWith('/seo') ? gate.future : null;
    await h.go(tester, 'SEO');
    await tester.enterText(_field('seo-meta_title'), 'New');
    await tester.pump();
    await tester.tap(find.text('Save Changes'));
    await _settle(tester, 2);
    expect(find.text('Saving…'), findsOneWidget);
    h.update(() => h.open = false);
    await _settle(tester, 5);
    gate.complete({'message': 'Done.'});
    await _settle(tester, 2);
    expect(h.toasts.single, ('Done.', false));
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('the delete dialog wants the name (${dark ? 'dark' : 'light'})', (tester) async {
      tester.view.physicalSize = const Size(1265, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final answers = [Completer<String?>(), Completer<String?>()];
      var calls = 0;
      bool? result;
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Scaffold(body: Builder(builder: (c) {
          context = c;
          return const SizedBox.expand();
        })),
      ));
      void show() => unawaited(showDeleteSiteDialog(context, siteName: ' Nexora ', onDelete: () => answers[calls++].future)
          .then((r) => result = r));

      show();
      await _settle(tester, 3);
      expect(find.text('Delete this site'), findsOneWidget);
      await tester.tap(find.text('Delete site'));
      await tester.enterText(find.byType(TextField), 'Nexor');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _settle(tester, 2);
      expect(calls, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester, 3);
      expect(result, isFalse);

      result = null;
      show();
      await _settle(tester, 3);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      await tester.enterText(find.byType(TextField), '  nexora ');
      await tester.pump();
      await tester.tap(find.text('Delete site'));
      await _settle(tester, 2);
      expect(find.text('Deleting…'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.tapAt(const Offset(5, 5));
      await _settle(tester, 2);
      expect(find.text('Deleting…'), findsOneWidget, reason: 'it stays while deleting');
      answers[0].complete('Could not delete this site.');
      await _settle(tester, 2);
      expect(find.text('Could not delete this site.'), findsOneWidget);
      expect(result, isNull);
      await tester.tap(find.text('Delete site'));
      answers[1].complete(null);
      await _settle(tester, 4);
      expect(result, isTrue);
      expect(calls, 2);
      expect(find.text('Delete this site'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
