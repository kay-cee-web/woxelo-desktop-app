import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/react_builder/builder_chrome.dart';
import 'package:woxelo_desktop/features/react_builder/panels/app/app_builds_panel.dart';
import 'package:woxelo_desktop/features/react_builder/panels/app/app_panel_widgets.dart';
import 'package:woxelo_desktop/features/react_builder/panels/app/app_settings_panel.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_api.dart';
import 'package:woxelo_desktop/features/react_builder/react_site_session.dart';

import 'support/fake_react_builder_api.dart';

class _AppApi extends FakeReactBuilderApi {
  _AppApi({bool published = true}) : super(product: ReactProduct.app, site: fakeSite(published: published));

  Map<String, dynamic> settings = {
    'package_name': 'com.acme.app',
    'version_name': '1.0.0',
    'icon_url': 'https://cdn.example/icon.png',
    'splash_enabled': false,
    'splash_logo_width': 120,
    'splash_bg_color': '#FFFFFF',
    'apple_team_id': 'TEAM1',
    'apple_certificate_password_set': true,
    'admob_enabled': false,
    'aso': {'title': 'Acme', 'tags': ['bakery', 'bread'], 'score': 40},
  };
  Map<String, dynamic>? saved;
  ApiException? saveError;

  List<Map<String, dynamic>> buildList = [];
  Map<String, dynamic> playState = {'connected': false, 'package_name': 'com.acme.app', 'package_locked': false};
  final played = <Map<String, Object?>>[];

  @override
  Future<Map<String, dynamic>> appSettings(String slug) async {
    calls.add('appSettings');
    return settings;
  }

  @override
  Future<Map<String, dynamic>> saveAppSettings(String slug, Map<String, dynamic> fields) async {
    calls.add('saveAppSettings');
    saved = fields;
    if (saveError != null) throw saveError!;
    return {'message': 'App settings saved.', 'settings': settings};
  }

  @override
  Future<Map<String, dynamic>> generateAso(String slug) async {
    calls.add('generateAso');
    return {
      'message': 'Store listing written.',
      'settings': {
        ...settings,
        'version_name': '9.9.9',
        'aso': {'title': 'Acme Bakery Rewards', 'subtitle': 'Fresh bread daily', 'tags': ['a', 'b'], 'score': 85},
      },
    };
  }

  @override
  Future<Map<String, dynamic>> startBuild(String slug, String platform) async {
    calls.add('startBuild:$platform');
    buildList = [
      {'id': 9, 'platform': platform, 'status': 'queued', 'triggered_at': '2026-11-30T10:00:00Z'},
      ...buildList,
    ];
    return {'message': 'Build started.'};
  }

  @override
  Future<List<Map<String, dynamic>>> builds(String slug) async {
    calls.add('builds');
    return buildList;
  }

  @override
  Future<Map<String, dynamic>> play(String slug) async {
    calls.add('play');
    return playState;
  }

  @override
  Future<Map<String, dynamic>> connectPlay(String slug, String returnTo) async {
    calls.add('connectPlay:$returnTo');
    return {'auth_url': 'https://accounts.google.example/auth'};
  }

  @override
  Future<Map<String, dynamic>> disconnectPlay(String slug) async {
    calls.add('disconnectPlay');
    playState = {...playState, 'connected': false};
    return {};
  }

  @override
  Future<Map<String, dynamic>> publishToPlay(String slug, Object buildId, {required String track, String? releaseNotes}) async {
    played.add({'id': buildId, 'track': track, 'notes': releaseNotes});
    return {'message': 'Uploading to Google Play.'};
  }

  @override
  Future<Map<String, dynamic>> promoteOnPlay(String slug, Object buildId, String track) async {
    played.add({'id': buildId, 'promote': track});
    return {'message': 'Moved.'};
  }
}

class _Harness {
  _Harness(this.api, this.session);

  final _AppApi api;
  final ReactSiteSession session;
  final notified = <String>[];
  final opened = <String>[];
  var closed = 0;

  BuilderPanelContext get panel => BuilderPanelContext(
    api: api,
    session: session,
    notify: notified.add,
    close: () => closed++,
    sendToChat: (_) {},
    openSection: opened.add,
  );
}

Future<_Harness> _pump(WidgetTester tester, _AppApi api, Widget Function(BuilderPanelContext panel) build, {bool dark = false}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = ReactSiteSession(api: api, slug: 'acme', pollInterval: const Duration(hours: 1));
  addTearDown(session.dispose);
  await session.load();
  final h = _Harness(api, session);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Scaffold(body: Center(child: SizedBox(width: 640, height: 740, child: build(h.panel)))),
    ),
  ));
  await _settle(tester);
  return h;
}

Future<void> _settle(WidgetTester tester, [int frames = 6]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) await tester.ensureVisible(finder);
  await _settle(tester, 3);
  await tester.tap(finder);
  await _settle(tester);
}

/// Tears the panel down so its timers stop.
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('payload: blanks go as null, the blank password is left out, tags split', () {
    final form = <String, Object>{
      for (final tab in appSettingsTabs)
        for (final f in tab.fields) f.key: f.type == AppFieldType.toggle ? false : '',
    };
    form['aso.tags'] = ' a, b ,,c ';
    form['splash_logo_width'] = '200';
    form['package_name'] = '  com.x.y ';
    final payload = appSettingsPayload(form);
    expect(payload['package_name'], 'com.x.y');
    expect(payload['splash_logo_width'], 200);
    expect(payload['splash_timeout'], isNull);
    expect(payload.containsKey('splash_timeout'), isTrue);
    expect(payload.containsKey('apple_certificate_password'), isFalse);
    expect((payload['aso'] as Map)['tags'], ['a', 'b', 'c']);
    expect((payload['aso'] as Map)['title'], isNull);
    expect(payload['push_enabled'], isFalse);
    expect(playReturnUrl('acme'), endsWith('/react-app-builder/acme?panel=builds'));
  });

  for (final dark in [false, true]) {
    testWidgets('App info loads and saves (${dark ? 'dark' : 'light'})', (tester) async {
      final api = _AppApi();
      final h = await _pump(tester, api, (p) => AppSettingsPanel(panel: p, tabs: const ['info']), dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('STORE IDENTITY'), findsOneWidget);
      expect(find.text('APP ICON'), findsOneWidget);
      expect(find.text('SPLASH SCREEN'), findsOneWidget);
      expect(find.text('Package name'), findsOneWidget);
      expect(find.text('12/150'), findsOneWidget, reason: 'the counter');
      expect(find.text('ASO Score'), findsNothing);
      expect(find.text('Apple Team ID'), findsNothing);

      await tester.enterText(find.widgetWithText(TextField, '1.0.0'), '1.0.1');
      await tester.tap(find.text('Show a splash screen'));
      await _settle(tester);
      await tester.enterText(find.widgetWithText(TextField, '120'), '');
      await _tap(tester, find.text('Save changes'));

      final saved = api.saved!;
      expect(saved['version_name'], '1.0.1');
      expect(saved['splash_enabled'], isTrue);
      expect(saved['splash_logo_width'], isNull);
      expect(saved['icon_url'], 'https://cdn.example/icon.png');
      expect(saved['apple_team_id'], 'TEAM1', reason: 'every field goes, as on the web');
      expect(saved.containsKey('apple_certificate_password'), isFalse);
      expect((saved['aso'] as Map)['tags'], ['bakery', 'bread']);
      expect(h.closed, 1);
      expect(find.text('App settings saved.'), findsOneWidget);
      expect(api.calls.where((c) => c == 'get').length, 2, reason: 'onSaved refreshes the project');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Store listing: score, Generate with AI fills only the listing', (tester) async {
    final api = _AppApi();
    await _pump(tester, api, (p) => AppSettingsPanel(panel: p, tabs: const ['store']), dark: true);
    expect(find.text('ASO Score'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'bakery, bread'), findsOneWidget);

    await _tap(tester, find.text('Generate with AI'));
    expect(api.calls, contains('generateAso'));
    expect(find.text('85'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Acme Bakery Rewards'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'a, b'), findsOneWidget);

    await _tap(tester, find.text('Save changes'));
    expect((api.saved!['aso'] as Map)['subtitle'], 'Fresh bread daily');
    expect(api.saved!['version_name'], '1.0.0', reason: 'generate only replaces the aso fields');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Push & credentials stack two tabs; the password and field errors', (tester) async {
    final api = _AppApi()
      ..saveError = const ApiException('bad', statusCode: 422, fieldErrors: {
        'apple_team_id': ['The Apple Team ID must be 10 characters.'],
      }, body: {'message': 'Validation failed'});
    final h = await _pump(tester, api, (p) => AppSettingsPanel(panel: p, tabs: const ['push', 'ios']));
    expect(find.text('PUSH NOTIFICATIONS'), findsOneWidget);
    expect(find.text('IOS SIGNING (APP STORE)'), findsOneWidget);
    expect(find.text('Saved. Leave empty to keep it.'), findsOneWidget);

    final password = find.ancestor(of: find.text('Saved. Leave empty to keep it.'), matching: find.byType(TextField));
    await tester.enterText(password, 'hunter2');
    await _tap(tester, find.text('Turn on push notifications'));
    await _tap(tester, find.text('Save changes'));

    expect(api.saved!['apple_certificate_password'], 'hunter2');
    expect(api.saved!['push_enabled'], isTrue);
    expect(find.text('The Apple Team ID must be 10 characters.'), findsOneWidget);
    expect(h.notified, ['The Apple Team ID must be 10 characters.']);
    expect(h.closed, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdMob saves its toggle and IDs', (tester) async {
    final api = _AppApi();
    await _pump(tester, api, (p) => AppSettingsPanel(panel: p, tabs: const ['admob']));
    expect(find.text('Rewarded ad unit ID'), findsOneWidget);
    await _tap(tester, find.text('Turn on AdMob ads'));
    final appId = find.descendant(
      of: find.ancestor(of: find.text('App ID'), matching: find.byType(Column)).first,
      matching: find.byType(TextField),
    );
    await tester.enterText(appId, ' ca-app-pub-1~2 ');
    await _tap(tester, find.text('Save changes'));
    expect(api.saved!['admob_enabled'], isTrue);
    expect(api.saved!['admob_app_id'], 'ca-app-pub-1~2');
    expect(api.saved!['admob_banner_id'], isNull);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('Builds: list, downloads, start a build (${dark ? 'dark' : 'light'})', (tester) async {
      final api = _AppApi(published: false)
        ..buildList = [
          {
            'id': 1,
            'platform': 'android',
            'status': 'finished',
            'apk_url': 'https://dl.example/app.apk',
            'aab_url': 'https://dl.example/app.aab',
            'expires_at': '2026-12-07T10:00:00Z',
            'triggered_at': '2026-11-30T10:00:00Z',
            'play': {'can_publish': true},
          },
          {'id': 2, 'platform': 'ios', 'status': 'failed', 'failure_reason': 'Signing failed', 'triggered_at': '2026-11-29T10:00:00Z'},
          {'id': 3, 'platform': 'android', 'status': 'building', 'play': {'needs_rebuild': true}},
        ];
      final opened = <String>[];
      final h = await _pump(
        tester,
        api,
        (p) => AppBuildsPanel(panel: p, pollInterval: const Duration(hours: 1), openUrl: (url) async {
          opened.add(url);
          return true;
        }),
        dark: dark,
      );
      expect(tester.takeException(), isNull);
      expect(api.calls, containsAllInOrder(['appSettings', 'play', 'builds']));
      expect(find.text('Ready'), findsOneWidget);
      expect(find.text('Failed'), findsOneWidget);
      expect(find.text('Building'), findsOneWidget);
      expect(find.text('Signing failed'), findsOneWidget);
      expect(find.textContaining('Links expire'), findsOneWidget);
      expect(find.text('Connect Google Play above to publish this build.'), findsOneWidget);
      expect(find.text('Made before Play signing — start a new Android build to publish.'), findsOneWidget);

      // Not published: the notice links to Publish, and building is off.
      expect(find.text('Publish the app first — the build loads the published version.'), findsOneWidget);
      await _tap(tester, find.text('Publish it'));
      expect(h.opened, ['publish']);
      await _tap(tester, find.text('Build Android'));
      expect(api.calls.where((c) => c.startsWith('startBuild')), isEmpty);

      await _tap(tester, find.text('APK'));
      expect(opened, ['https://dl.example/app.apk']);

      // Published: Android builds.
      h.session.setSite(fakeSite(published: true));
      await _settle(tester);
      expect(find.text('Publish it'), findsNothing);
      await _tap(tester, find.text('Build Android'));
      expect(api.calls, contains('startBuild:android'));
      expect(find.text('Build started.'), findsOneWidget);
      expect(find.text('Queued'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    });
  }

  testWidgets('Builds: no icon and no Apple team say so', (tester) async {
    final api = _AppApi()..settings = {};
    final h = await _pump(tester, api, (p) => AppBuildsPanel(panel: p, openUrl: (_) async => true));
    expect(find.text('No builds yet.'), findsOneWidget);
    expect(find.text('Add an app icon in App settings first.'), findsOneWidget);
    await _tap(tester, find.text('App settings'));
    expect(h.opened, ['info']);
    expect(find.byTooltip('Add your iOS signing details in App settings → iOS signing'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Google Play not connected: connect opens Google, focus re-reads the status', (tester) async {
    final api = _AppApi();
    final opened = <String>[];
    await _pump(tester, api, (p) => AppBuildsPanel(panel: p, openUrl: (url) async {
      opened.add(url);
      return true;
    }));
    expect(find.text('Connect once, then publish builds straight to your Play Console'), findsOneWidget);
    expect(find.text(' · change it in App settings → App info until the first upload'), findsOneWidget);

    await _tap(tester, find.text('Connect Google Play'));
    expect(api.calls.where((c) => c.startsWith('connectPlay:')).single, endsWith('/react-app-builder/acme?panel=builds'));
    expect(opened, ['https://accounts.google.example/auth']);
    expect(find.textContaining('Finish connecting in your browser.'), findsOneWidget);

    api.playState = {...api.playState, 'connected': true, 'package_locked': true, 'upload_key_sha256': 'AB:CD'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(tester);
    expect(find.text('Connected — publish any finished Android build below'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
    expect(find.text('AB:CD'), findsOneWidget);
    expect(find.textContaining('Finish connecting in your browser.'), findsNothing);

    // The Refresh button reads it again too.
    final before = api.calls.where((c) => c == 'play').length;
    await _tap(tester, find.byTooltip('Refresh'));
    expect(api.calls.where((c) => c == 'play').length, before + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Google Play connected: publish, move to track, disconnect', (tester) async {
    final api = _AppApi()
      ..playState = {
        'connected': true,
        'package_name': 'com.acme.app',
        'package_locked': true,
        'first_time': 'Create the app in Play Console first.',
        'tracks': {'internal': 'Internal testing', 'beta': 'Open testing', 'production': 'Production'},
      }
      ..buildList = [
        {'id': 5, 'platform': 'android', 'status': 'finished', 'play': {'can_publish': true}},
        {'id': 6, 'platform': 'android', 'status': 'finished', 'play': {'published': true, 'track': 'internal', 'track_label': 'Internal testing', 'status': 'draft'}},
      ];
    await _pump(tester, api, (p) => AppBuildsPanel(panel: p, openUrl: (_) async => true), dark: true);
    expect(find.text('First version: Create the app in Play Console first.', findRichText: true), findsOneWidget);
    expect(find.text('Internal testing · draft'), findsOneWidget);

    await _tap(tester, find.text('Publish').first);
    expect(find.text('Publish to Google Play'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  Faster checkout ');
    await _tap(tester, find.widgetWithText(PlayButton, 'Publish').last);
    expect(api.played.single, {'id': 5, 'track': 'internal', 'notes': 'Faster checkout'});
    expect(find.text('Uploading to Google Play.'), findsOneWidget);

    await _tap(tester, find.text('Move to track'));
    expect(find.text('Move to another track'), findsOneWidget);
    expect(find.text("What's new ", findRichText: true), findsNothing);
    await _tap(tester, find.text('Move'));
    expect(api.played.last, {'id': 6, 'promote': 'beta'}, reason: 'internal is not offered when moving');

    await _tap(tester, find.text('Disconnect'));
    expect(find.text('Disconnect Google Play for this workspace? You can connect again any time.'), findsOneWidget);
    await _tap(tester, find.text('Disconnect').last);
    expect(api.calls, contains('disconnectPlay'));
    expect(find.text('Connect Google Play'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
