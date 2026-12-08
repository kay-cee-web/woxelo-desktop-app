import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/react_builder/builder_chrome.dart';
import 'package:woxelo_desktop/features/react_builder/panels/activity_panel.dart';
import 'package:woxelo_desktop/features/react_builder/panels/payments_panel.dart';
import 'package:woxelo_desktop/features/react_builder/panels/settings_panel.dart';
import 'package:woxelo_desktop/features/react_builder/panels/submissions_panel.dart';
import 'package:woxelo_desktop/features/react_builder/panels/theme_panel.dart';
import 'package:woxelo_desktop/features/react_builder/panels/tracking_panel.dart';
import 'package:woxelo_desktop/features/react_builder/panels/versions_panel.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_api.dart';
import 'package:woxelo_desktop/features/react_builder/react_site_session.dart';

import 'support/fake_react_builder_api.dart';

/// Answers the panels' requests from memory and records what they sent.
class _PanelApi extends FakeReactBuilderApi {
  _PanelApi({super.product, super.site});

  final sent = <String, Object?>{};
  Object? fail;

  Map<String, dynamic> trackingData = {'ga4_measurement_id': 'G-OLD', 'meta_pixel_id': null};
  List<ReactPage> submissionPages = [];
  Map<String, dynamic> paymentsData = {};
  List<Map<String, dynamic>> versionList = [];

  void _maybeFail() {
    final f = fail;
    if (f != null) throw f;
  }

  @override
  Future<ReactSite?> saveSettings(String slug, Map<String, dynamic> fields) async {
    sent['saveSettings'] = fields;
    _maybeFail();
    return site!.copyWith({'name': fields['name']});
  }

  @override
  Future<Map<String, dynamic>> tracking(String slug) async {
    calls.add('tracking');
    _maybeFail();
    return trackingData;
  }

  @override
  Future<ReactReply> saveTracking(String slug, Map<String, dynamic> fields) async {
    sent['saveTracking'] = fields;
    _maybeFail();
    return ReactReply({'message': 'Tracking saved.'}, null);
  }

  @override
  Future<ReactPage> submissions(String slug, {int page = 1}) async {
    calls.add('submissions:$page');
    _maybeFail();
    return submissionPages[page - 1];
  }

  @override
  Future<Map<String, dynamic>> payments(String slug) async {
    calls.add('payments');
    _maybeFail();
    return paymentsData;
  }

  @override
  Future<Map<String, dynamic>> savePayments(String slug, Map<String, dynamic> fields) async {
    sent['savePayments'] = fields;
    _maybeFail();
    return {...paymentsData, 'message': null};
  }

  @override
  Future<List<Map<String, dynamic>>> versions(String slug) async {
    calls.add('versions');
    _maybeFail();
    return versionList;
  }

  @override
  Future<ReactSite?> restore(String slug, Object version) async {
    sent['restore'] = version;
    _maybeFail();
    return site!.copyWith({'status': 'building'});
  }
}

class _FakeActivityApi implements ActivityLogApi {
  _FakeActivityApi(this.pages);

  final List<Object?> pages;
  final requested = <String>[];
  Object? fail;

  @override
  Future<ActivityPage> load(Object projectId, {int page = 1, int perPage = activitiesPerPage}) async {
    requested.add('$projectId:$page');
    final f = fail;
    if (f != null) throw f;
    return parseActivityPage(pages[page - 1], page: page, perPage: perPage);
  }
}

class _Harness {
  final notes = <String>[];
  final chat = <String>[];
  var closed = 0;
  var disposed = false;
  late ReactSiteSession session;

  void dispose() {
    if (disposed) return;
    disposed = true;
    session.dispose();
  }
}

Future<_Harness> _pump(
  WidgetTester tester,
  _PanelApi api,
  Widget Function(BuilderPanelContext panel) build, {
  bool dark = false,
  _FakeActivityApi? activity,
  bool editsPending = false,
}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final h = _Harness();
  h.session = ReactSiteSession(api: api, slug: 'acme', pollInterval: const Duration(hours: 1));
  addTearDown(h.dispose);
  await h.session.load();
  final panel = BuilderPanelContext(
    api: api,
    session: h.session,
    notify: h.notes.add,
    close: () => h.closed++,
    sendToChat: h.chat.add,
    openSection: (_) {},
    editsPending: editsPending,
  );
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      if (activity != null) activityLogApiProvider.overrideWithValue(activity),
    ],
    child: MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Scaffold(body: Center(child: SizedBox(width: 640, height: 860, child: KeyedSubtree(key: UniqueKey(), child: build(panel))))),
    ),
  ));
  await _settle(tester);
  return h;
}

Future<void> _settle(WidgetTester tester, [int frames = 5]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  // A focused field scrolls itself into view with an animation, and a
  // scrolling view ignores taps: let it finish first.
  await _settle(tester, 3);
  await tester.ensureVisible(finder);
  await _settle(tester, 3);
  await tester.tap(finder);
  await _settle(tester);
}

ApiException _validation(Map<String, List<String>> errors) =>
    ApiException('Validation failed', statusCode: 422, fieldErrors: errors, body: {'message': 'Validation failed', 'errors': errors});

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('theme prompt, hex helpers and activity parsing', () {
    expect(normalizeHex('2d6'), '#22DD66');
    expect(normalizeHex('#zzz'), isNull);
    expect(pickReadableOn('#059669', ['#FFFFFF', '#ECFDF5', '#064E3B']), '#FFFFFF');
    expect(buildThemePrompt(themePresets.first.colors),
        'Apply this color theme to all pages: primary color #059669, palette colors: #ECFDF5, #FFFFFF, #34D399, #059669, #064E3B. ');

    final page = parseActivityPage({
      'logs': {
        'current_page': 1,
        'last_page': 2,
        'total': 3,
        'data': [
          {'id': 1, 'event': 'updated', 'description': 'updated website "Nexora"', 'user_id': 7, 'user_email': 'axel.woxelo@gmail.com', 'user': {'id': 7, 'name': 'Axel'}},
          {'id': 2, 'event': 'website_published', 'subject_label': 'project', 'user_email': 'jo-ann@x.io'},
        ],
      },
      'contributors': [
        {'user_id': 7, 'user_email': 'axel.woxelo@gmail.com', 'actions': 2, 'actor_initial': 'A'},
        {'user_email': 'jo-ann@x.io', 'actions': 1},
      ],
    });
    expect(page.hasMore, isTrue);
    expect(page.total, 3);
    expect(page.activities.first.actor, 'Axel');
    expect(page.activities.last.actor, 'Jo Ann');
    expect(describeActivity(page.activities.first).title, 'Updated website "Nexora"');
    expect(describeActivity(page.activities.last), (title: 'Website published', detail: 'Project'));
    expect(page.contributors.map((c) => c.id), ['7', 'jo-ann@x.io']);
    expect(page.contributors.first.name, 'Axel');
    final now = DateTime(2026, 12, 1, 12);
    expect(formatRelativeTime(DateTime(2026, 11, 30, 12).toIso8601String(), now: now), 'yesterday');
    expect(formatRelativeTime(DateTime(2026, 12, 1, 9).toIso8601String(), now: now), '3 hours ago');
    expect(formatDayLabel(DateTime(2026, 12, 1, 1).toIso8601String(), now: now), 'Today');
    expect(formatDayLabel('nonsense'), 'Earlier');
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('settings: saves, validates and shows field errors ($mode)', (tester) async {
      final api = _PanelApi(site: fakeSite(extra: {'description': 'Fresh bread', 'head_code': '<meta x>'}));
      final h = await _pump(tester, api, (p) => ReactSettingsPanel(panel: p), dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('Site name'), findsOneWidget);
      expect(find.text('Code in <head>'), findsOneWidget);

      // The name is required.
      await tester.enterText(find.byKey(const ValueKey('site-name')), '');
      await _tap(tester, find.text('Save settings'));
      expect(find.text('Please fill out this field.'), findsOneWidget);
      expect(api.sent['saveSettings'], isNull);

      // A 422 shows under its field and in the toast.
      api.fail = _validation({'name': ['The name is too long.']});
      await tester.enterText(find.byKey(const ValueKey('site-name')), 'New Name');
      await _tap(tester, find.text('Save settings'));
      expect(find.text('The name is too long.'), findsOneWidget);
      expect(h.notes.last, 'The name is too long.');
      expect(h.closed, 0);

      api.fail = null;
      await tester.enterText(find.byKey(const ValueKey('site-description')), '  ');
      await _tap(tester, find.text('Save settings'));
      expect(api.sent['saveSettings'], {
        'name': 'New Name',
        'description': null,
        'favicon_url': null,
        'head_code': '<meta x>',
        'body_code': null,
      });
      expect(h.session.site!.name, 'New Name');
      expect(h.closed, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tracking: loads, saves nulls for blanks, errors ($mode)', (tester) async {
      final api = _PanelApi(site: fakeSite());
      final h = await _pump(tester, api, (p) => ReactTrackingPanel(panel: p), dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Saving rebuilds the website.'), findsOneWidget);
      expect(find.text('G-OLD'), findsOneWidget);

      api.fail = _validation({'gtm_container_id': ['Use the GTM-XXXX form.']});
      await tester.enterText(find.byKey(const ValueKey('tracking-gtm_container_id')), 'nope');
      await _tap(tester, find.text('Save tracking'));
      expect(find.text('Use the GTM-XXXX form.'), findsOneWidget);
      expect(h.notes.last, 'Use the GTM-XXXX form.');

      api.fail = null;
      await tester.enterText(find.byKey(const ValueKey('tracking-gtm_container_id')), ' GTM-ABC ');
      await _tap(tester, find.text('Save tracking'));
      final sent = api.sent['saveTracking'] as Map;
      expect(sent.length, 13);
      expect(sent['ga4_measurement_id'], 'G-OLD');
      expect(sent['gtm_container_id'], 'GTM-ABC');
      expect(sent['meta_pixel_id'], isNull);
      expect(find.text('Tracking saved.'), findsOneWidget);
      expect(h.closed, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('submissions: list, load more, empty and error ($mode)', (tester) async {
      final api = _PanelApi(site: fakeSite())
        ..submissionPages = [
          const ReactPage(items: [
            {'id': 1, 'form': 'contact', 'created_at': '2026-11-30T10:00:00Z', 'data': {'full name': 'Ann', 'message': 'Hi there'}},
          ], currentPage: 1, lastPage: 2, total: 2),
          const ReactPage(items: [
            {'id': 2, 'form': 'newsletter', 'created_at': 'later', 'data': {'email': 'b@x.io'}},
          ], currentPage: 2, lastPage: 2, total: 2),
        ];
      await _pump(tester, api, (p) => ReactSubmissionsPanel(panel: p), dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('2 total'), findsOneWidget);
      expect(find.text('CONTACT'), findsOneWidget);
      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('Hi there'), findsOneWidget);
      await _tap(tester, find.text('Load more'));
      expect(api.calls, contains('submissions:2'));
      expect(find.text('b@x.io'), findsOneWidget);
      expect(find.text('later'), findsOneWidget);
      expect(find.text('Load more'), findsNothing);

      final empty = _PanelApi(site: fakeSite())..fail = const ApiException('Server error', statusCode: 500, body: {'message': 'Server error'});
      final h = await _pump(tester, empty, (p) => ReactSubmissionsPanel(panel: p), dark: dark);
      expect(find.text('Messages sent through the forms appear here.'), findsOneWidget);
      expect(h.notes, ['Server error']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('payments: connect, toggle, currency, disconnect ($mode)', (tester) async {
      final api = _PanelApi(site: fakeSite())
        ..paymentsData = {
          'currency': 'usd',
          'paystack_currencies': ['NGN', 'GHS'],
          'providers': {
            'stripe': {'connected': true, 'enabled': true, 'live': false, 'key_hint': '…4242'},
            'paypal': {'connected': false},
          },
        };
      final h = await _pump(tester, api, (p) => ReactPaymentsPanel(panel: p), dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Test mode'), findsOneWidget);
      expect(find.text('key …4242'), findsOneWidget);
      expect(find.text('Not connected'), findsNWidgets(2));
      expect(find.text('Paystack takes NGN, GHS.'), findsOneWidget);
      expect(find.text('Connect at least one to take payments online.'), findsNothing);

      // Currency.
      await tester.enterText(find.byKey(const ValueKey('payments-currency')), 'eur');
      await _tap(tester, find.text('Save'));
      expect(api.sent['savePayments'], {'currency': 'EUR'});
      expect(find.text('Currency saved.'), findsOneWidget);

      // PayPal needs both keys before it connects.
      await _tap(tester, find.text('Connect').first);
      expect(find.text('Please fill out this field.'), findsNWidgets(2));
      await tester.enterText(find.byKey(const ValueKey('payments-paypal-client_id')), ' cid ');
      await tester.enterText(find.byKey(const ValueKey('payments-paypal-secret')), 'sec');
      await _tap(tester, find.text('Live'));
      await _tap(tester, find.text('Sandbox (testing)'));
      await _tap(tester, find.text('Connect').first);
      expect(api.sent['savePayments'], {
        'paypal': {'client_id': 'cid', 'secret': 'sec', 'mode': 'sandbox'},
      });

      // Accept toggles on its own.
      await _tap(tester, find.byKey(const ValueKey('payments-stripe-enabled')));
      expect(api.sent['savePayments'], {'stripe': {'enabled': false}});

      // A provider field error shows under its key.
      api.fail = _validation({'stripe.secret_key': ['That key is not valid.']});
      await tester.enterText(find.byKey(const ValueKey('payments-stripe-secret_key')), 'sk_bad');
      await _tap(tester, find.text('Update'));
      expect(api.sent['savePayments'], {'stripe': {'secret_key': 'sk_bad'}});
      expect(find.text('That key is not valid.'), findsOneWidget);
      expect(h.notes.last, 'That key is not valid.');

      api.fail = null;
      await _tap(tester, find.text('Disconnect'));
      expect(find.text('Disconnect Stripe?'), findsOneWidget);
      await _tap(tester, find.text('Disconnect').last);
      expect(api.sent['savePayments'], {'stripe': {'remove': true}});
      expect(tester.takeException(), isNull);
    });

    testWidgets('payments: a failed load shows the reply and retries ($mode)', (tester) async {
      final api = _PanelApi(site: fakeSite())..fail = const ApiException('x', statusCode: 500, body: {'oops': 1, 'trace': []});
      final h = await _pump(tester, api, (p) => ReactPaymentsPanel(panel: p), dark: dark);
      expect(find.text("Payments couldn't load"), findsOneWidget);
      expect(find.text('{"oops":1}'), findsOneWidget);
      expect(h.notes, ['{"oops":1}']);
      api
        ..fail = null
        ..paymentsData = {'providers': {}};
      await _tap(tester, find.text('Try again'));
      expect(find.text('Connect at least one to take payments online.'), findsOneWidget);
      expect(find.text('Currency'), findsNothing, reason: 'no currency key, no currency box');
      expect(tester.takeException(), isNull);
    });

    testWidgets('versions: list, restore, disabled and errors ($mode)', (tester) async {
      final api = _PanelApi(site: fakeSite())
        ..versionList = [
          {'id': 9, 'created_at': '2026-11-30T10:00:00Z'},
          {'id': 8, 'created_at': '2026-11-29T10:00:00Z'},
        ];
      final h = await _pump(tester, api, (p) => ReactVersionsPanel(panel: p), dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('snapshot of the whole website'), findsOneWidget);
      expect(find.text('Restore'), findsNWidgets(2));

      api.fail = const ApiException('Nope', statusCode: 409, body: {'message': 'A change is running.'});
      await _tap(tester, find.text('Restore').first);
      expect(find.text('Restore this version?'), findsOneWidget);
      await _tap(tester, find.text('Restore').last);
      expect(h.notes.last, 'A change is running.');
      expect(h.closed, 0);

      api.fail = null;
      await _tap(tester, find.text('Restore').first);
      await _tap(tester, find.text('Restore').last);
      expect(api.sent['restore'], 9);
      expect(h.session.site!.status, 'building');
      expect(find.text('Restoring…'), findsOneWidget);
      expect(h.closed, 1);
      expect(tester.takeException(), isNull);

      final pending = await _pump(tester, _PanelApi(site: fakeSite())..versionList = [], (p) => ReactVersionsPanel(panel: p, noun: 'app'),
          dark: dark, editsPending: true);
      // The restored record is building, so its session polls: stop it.
      h.dispose();
      expect(find.text('Wait for the AI to finish and your edits to save before restoring.'), findsOneWidget);
      expect(find.text('No earlier versions yet.'), findsOneWidget);
      expect(find.textContaining('the whole app'), findsOneWidget);
      expect(pending.notes, isEmpty);
    });

    testWidgets('theme: pick, edit, send to chat ($mode)', (tester) async {
      final api = _PanelApi(site: fakeSite());
      final h = await _pump(tester, api, (p) => ReactThemePanel(panel: p), dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('Select a theme below'), findsOneWidget);
      expect(find.text('AaBb'), findsNWidgets(25));

      await _tap(tester, find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Use the Ocean Blue theme'));
      expect(find.text('OK'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('theme-hex-primary')), '#12');
      await _settle(tester, 1);
      expect(find.text('Enter a hex colour, e.g. #2D6A4F.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('theme-hex-primary')), '123');
      await _settle(tester, 1);
      expect(find.text('Save Changes'), findsOneWidget);
      await _tap(tester, find.text('Save Changes'));

      await _tap(tester, find.text('Send to chat'));
      expect(h.chat, [
        'Apply this color theme to all pages: primary color #112233, palette colors: #EFF6FF, #FFFFFF, #60A5FA, #112233, #1E3A8A. ',
      ]);
      expect(find.textContaining('Added to the chat input'), findsOneWidget);
      await _tap(tester, find.text('Cancel'));
      expect(find.text('Select a theme below'), findsOneWidget);
      await _settle(tester, 45);
      expect(tester.takeException(), isNull);
    });

    testWidgets('activity: timeline, filter, load more and errors ($mode)', (tester) async {
      final now = DateTime.now();
      final activity = _FakeActivityApi([
        {
          'logs': {
            'current_page': 1,
            'last_page': 2,
            'total': 3,
            'data': [
              {'id': 1, 'event': 'published', 'description': 'published website "Acme"', 'user_id': 7, 'user': {'id': 7, 'name': 'Axel'}, 'created_at': now.toIso8601String()},
              {'id': 2, 'event': 'updated', 'user_id': 8, 'user_email': 'bo@x.io', 'subject_label': 'page', 'created_at': now.subtract(const Duration(days: 1)).toIso8601String()},
            ],
          },
          'contributors': [
            {'user_id': 7, 'actions': 2, 'actor_initial': 'A'},
            {'user_id': 8, 'user_email': 'bo@x.io', 'actions': 1},
          ],
        },
        {
          'logs': {
            'current_page': 2,
            'last_page': 2,
            'total': 3,
            'data': [
              {'id': 3, 'event': 'deleted', 'description': 'deleted page "Old"', 'user_id': 7, 'created_at': '2025-01-02 10:00:00'},
            ],
          },
          'contributors': [],
        },
      ]);
      final api = _PanelApi(site: fakeSite());
      await _pump(tester, api, (p) => ReactActivityPanel(panel: p), dark: dark, activity: activity);
      expect(tester.takeException(), isNull);
      expect(activity.requested, ['42:1']);
      expect(find.text('Showing 2 of 3'), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('YESTERDAY'), findsOneWidget);
      expect(find.text('Published website "Acme"'), findsOneWidget);
      expect(find.text('Updated'), findsOneWidget);
      expect(find.text('Page'), findsOneWidget);

      await _tap(tester, find.text('Bo').first);
      expect(find.text('1 entry by Bo'), findsOneWidget);
      expect(find.text('Published website "Acme"'), findsNothing);
      await _tap(tester, find.text('Everyone'));

      await _tap(tester, find.text('Load more'));
      expect(activity.requested, ['42:1', '42:2']);
      expect(find.text('Deleted page "Old"'), findsOneWidget);
      expect(find.text('3 entries'), findsOneWidget);
      expect(find.text('Load more'), findsNothing);

      activity.fail = const ApiException('Forbidden', statusCode: 403, body: {'message': 'Forbidden'});
      await _tap(tester, find.text('Refresh'));
      expect(find.textContaining('Forbidden'), findsOneWidget);
      expect(find.text('No activity yet'), findsNothing);
      activity.fail = null;
      await _tap(tester, find.text('Try again'));
      expect(find.text('Published website "Acme"'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // No project id: says so without a request.
      final orphan = _PanelApi(site: fakeSite(extra: {'project_id': null}));
      final none = _FakeActivityApi([]);
      await _pump(tester, orphan, (p) => ReactActivityPanel(panel: p), dark: dark, activity: none);
      expect(find.textContaining('isn’t linked to a project yet'), findsOneWidget);
      expect(none.requested, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('app details: basicOnly sends only the name and description', (tester) async {
    final api = _PanelApi(product: ReactProduct.app, site: fakeSite(name: 'My App'));
    final h = await _pump(tester, api, (p) => ReactSettingsPanel(panel: p, title: 'App details', nameLabel: 'App name', basicOnly: true));
    expect(find.text('App name'), findsOneWidget);
    expect(find.text('Favicon URL'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('site-description')), ' An app ');
    await _tap(tester, find.text('Save settings'));
    expect(api.sent['saveSettings'], {'name': 'My App', 'description': 'An app'});
    expect(h.closed, 1);
  });

  testWidgets('tracking waits while the AI works', (tester) async {
    final api = _PanelApi(site: fakeSite(status: 'generating'));
    final h = await _pump(tester, api, (p) => ReactTrackingPanel(panel: p, noun: 'app'));
    expect(find.textContaining('Saving rebuilds the app.'), findsOneWidget);
    await _tap(tester, find.text('Save tracking'));
    expect(api.sent['saveTracking'], isNull);
    expect(find.byTooltip('Wait for the current build to finish'), findsOneWidget);
    // A busy record polls: stop it before the test ends.
    await tester.pumpWidget(const SizedBox());
    h.dispose();
  });
}
