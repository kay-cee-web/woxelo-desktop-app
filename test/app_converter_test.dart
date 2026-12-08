import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/app_converter/app_converter_api.dart';
import 'package:woxelo_desktop/features/app_converter/app_converter_screen.dart';
import 'package:woxelo_desktop/features/app_converter/converter_fields.dart';
import 'package:woxelo_desktop/features/app_converter/converter_phone_preview.dart';
import 'package:woxelo_desktop/features/app_converter/converter_settings_panel.dart';
import 'package:woxelo_desktop/features/app_converter/icon_fit_dialog.dart';
import 'package:woxelo_desktop/features/app_converter/qr_code.dart';
import 'package:woxelo_desktop/features/react_builder/builder_preview.dart';

Json _config() => {
  'app': {'name': 'Acme', 'url': 'https://www.acme.com/', 'bundle_id': 'com.acme.app', 'description': '', 'orientation': 'portrait'},
  'icon': {'url': null, 'background': '#ffffff'},
  'splash': {'enabled': true, 'background': '#112233', 'duration': 1500, 'spinner': true},
  'theme': {'primary': '#3669ec', 'status_bar': 'dark', 'status_bar_color': '#ffffff'},
  'header': {'enabled': true, 'background': '#ffffff', 'color': '#000000', 'title': 'page', 'back': true},
  'tabs': {
    'enabled': true,
    'style': 'classic',
    'background': '#ffffff',
    'active': '#3669ec',
    'color': '#888888',
    'items': [
      {'label': 'Home', 'icon': 'home', 'url': 'https://www.acme.com/'},
      {'label': 'Shop', 'icon': 'store', 'url': 'https://www.acme.com/shop'},
    ],
  },
  'behavior': {'pull_to_refresh': true, 'offline_screen': true, 'external_links': 'inapp', 'internal_hosts': ['acme.com']},
  'push': {'enabled': true, 'ask_after': 2},
  'admob': {'enabled': true, 'banner_position': 'bottom', 'interstitial_every': 0},
  'biometric': {'enabled': true, 'reason': 'Unlock Acme', 'relock_after': 60},
  'deep_links': {'enabled': true, 'hosts': ['acme.com']},
  'ios': {'testflight': false},
};

Json _appRecord([Json extra = const {}]) => {
  'slug': 'acme',
  'name': 'Acme',
  'url': 'https://www.acme.com/',
  'preview_url': 'https://preview.example/?__wx=pass',
  'config': _config(),
  'version_name': '1.2.0',
  'version_code': 4,
  'chats': <Json>[],
  'secrets': <String, dynamic>{},
  'missing': {'android': <String>[], 'ios': ['Add your App Store Connect key']},
  'builds': <Json>[],
  'deep_links': {'assetlinks': '[{"relation": []}]', 'aasa': null},
  'analysis': {
    'name': 'Acme Goods',
    'host': 'acme.com',
    'platform': 'Shopify',
    'colors': {'primary': '#3669ec', 'header': '#ffffff', 'palette': ['#3669ec', '#000000']},
    'tabs': [
      {'label': 'Home', 'icon': 'home', 'url': 'https://www.acme.com/'},
      {'label': 'Contact', 'icon': 'mail', 'url': 'https://www.acme.com/contact'},
    ],
    'checks': [
      {'label': 'HTTPS', 'ok': true, 'detail': 'Your website is secure.'},
      {'label': 'Privacy policy', 'ok': false, 'detail': 'None found.'},
    ],
  },
  ...extra,
};

class FakeConverterApi extends AppConverterApi {
  FakeConverterApi(this.app) : super(null);

  Json? app;
  final calls = <String>[];
  final saved = <Json>[];
  ApiException? failure;
  Json buildsReply = {};
  Map<String, String>? sentPush;
  Map<String, String>? secretFields;

  void _call(String name) {
    calls.add(name);
    final error = failure;
    if (error != null) throw error;
  }

  @override
  Future<Json?> get(String slug) async {
    _call('get:$slug');
    return app;
  }

  @override
  Future<String?> remove(String slug) async {
    _call('remove');
    return 'App deleted.';
  }

  @override
  Future<Json> chat(String slug, String message) async {
    _call('chat:$message');
    return {
      'reply': 'The tab bar is dark now.',
      'config': setPath(_config(), 'tabs.background', '#101010'),
      'changed': ['tabs', 'theme'],
    };
  }

  @override
  Future<Json?> saveConfig(String slug, Json config) async {
    _call('config');
    saved.add(cloneJson(config));
    return config;
  }

  @override
  Future<Json?> upload(String slug, PickedUpload file, String kind) async {
    _call('upload:$kind:${file.name}');
    return {
      'icon': {'url': null},
      'splash': {'logo_url': 'https://cdn.example/splash.png'},
    };
  }

  @override
  Future<Json?> saveSecrets(String slug,
      {Map<String, PickedUpload> files = const {}, Map<String, String> fields = const {}, String fallback = ''}) async {
    _call('secrets:${[...files.keys, ...fields.keys].join(',')}');
    secretFields = fields;
    return {
      'secrets': {for (final key in files.keys) key: true, ...fields},
    };
  }

  @override
  Future<Json?> removeSecrets(String slug, List<String> keys) async {
    _call('removeSecrets:${keys.join(',')}');
    return {'secrets': <String, dynamic>{}};
  }

  @override
  Future<Json> saveVersion(String slug, String versionName) async {
    _call('version:$versionName');
    return {'version_name': versionName};
  }

  @override
  Future<Json?> reanalyze(String slug) async {
    _call('reanalyze');
    return {'analysis': {'name': 'Acme Reborn'}};
  }

  @override
  Future<Json> builds(String slug) async {
    _call('builds');
    return buildsReply;
  }

  @override
  Future<Json?> startBuild(String slug, String platform) async {
    _call('build:$platform');
    return {'id': 7, 'platform': platform, 'status': 'queued', 'version': '1.2.0', 'created_at': '2026-11-06T10:00:00'};
  }

  @override
  Future<String> downloadUrl(String slug, Object buildId, String type) async {
    _call('download:$buildId:$type');
    return 'https://files.example/$buildId.$type';
  }

  @override
  Future<Json> push(String slug) async {
    _call('push');
    return {
      'devices': {'android': 3, 'ios': 1},
      'pushes': [
        {'id': 1, 'title': 'Sale', 'body': 'Today only', 'created_at': '2026-11-06T10:00:00'},
      ],
    };
  }

  @override
  Future<Json> sendPush(String slug, Map<String, String> message) async {
    _call('sendPush');
    sentPush = message;
    return {'devices': 1};
  }
}

/// A page that can talk: records what it is sent, and [link] speaks for it.
class _TalkingPage {
  final messages = <Json>[];
  late ConverterPreviewLink link;

  late final surface = ConverterSurface((context, request) {
    link = request.link..attach(messages.add);
    return Text('PAGE ${request.url}');
  }, messaging: true);

  Json? last(String type) => messages.where((m) => m['type'] == type).lastOrNull;
}

Future<void> _settle(WidgetTester tester, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<GoRouter> _pump(
  WidgetTester tester,
  FakeConverterApi api, {
  bool dark = false,
  _TalkingPage? page,
  PickedUpload? picked,
  List<String>? opened,
  Size size = const Size(1360, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(initialLocation: '/react-app-converter/acme', routes: [
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('HOME'))),
    GoRoute(path: '/react-projects', builder: (_, _) => const Scaffold(body: Text('PROJECTS'))),
    GoRoute(path: '/react-app-converter/:slug', builder: (_, s) => AppConverterScreen(slug: s.pathParameters['slug']!)),
  ]);
  addTearDown(router.dispose);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appConverterApiProvider.overrideWithValue(api),
      previewSurfaceProvider.overrideWithValue((context, request) => Text('PREVIEW ${request.url} #${request.reloadToken}')),
      if (page != null) converterPreviewSurfaceProvider.overrideWithValue(page.surface),
      converterFilePickerProvider.overrideWithValue((_) async => picked),
      converterOpenUrlProvider.overrideWithValue((url) async => opened?.add(url)),
    ],
    child: MaterialApp.router(theme: dark ? AppTheme.dark() : AppTheme.light(), routerConfig: router),
  ));
  await _settle(tester);
  return router;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _settle(tester, 4);
}

Finder _hint(String text) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == text);

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is ConverterField && w.label == label),
  matching: find.byType(TextField),
);

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('addresses, paths, colours and lines', () {
    const preview = 'https://preview.example/?__wx=pass';
    expect(reloadAddress(preview, 'https://preview.example/shop?a=1&__wxp=2'), 'https://preview.example/shop?a=1&__wx=pass');
    expect(Uri.parse(reloadAddress('https://preview.example/x', 'https://acme.com/shop')).queryParameters['u'], 'https://acme.com/shop');
    expect(reloadAddress(preview, ''), preview);
    expect(converterPathOf('https://preview.example/shop?a=1&__wx=pass'), '/shop?a=1');
    expect(hostOf('https://www.acme.com/x'), 'acme.com');
    expect(isDarkHex('#111'), isTrue);
    expect(isDarkHex('#ffffff'), isFalse);
    expect(toLines('Acme.com, shop.acme.com\n\n'), ['acme.com', 'shop.acme.com']);
    final source = _config();
    expect(getPath(setPath(source, 'a.b.c', 1), 'a.b.c'), 1);
    expect(source.containsKey('a'), isFalse, reason: 'a copy is changed');
    expect(converterSectionFor('Add your App Store Connect key'), 'ios');
    expect(converterSectionFor('Push: upload google-services.json'), 'push');
  });

  test('QR code decodes back to its text', () {
    for (final text in ['https://files.example/7.apk', 'https://files.example/app.apk?sig=${'a1B2' * 90}']) {
      final qr = QrMatrix.encode(text);
      expect(_decodeQr(qr), text);
    }
  });

  for (final dark in [false, true]) {
    testWidgets('loads and every section opens (${dark ? 'dark' : 'light'})', (tester) async {
      final api = FakeConverterApi(_appRecord({
        'chats': [
          {'role': 'user', 'content': 'Hello'},
          {'role': 'assistant', 'content': 'Hi there'},
        ],
        'secrets': {'firebase_account': true, 'firebase_project': 'acme-1', 'asc_key': true, 'asc_key_id': 'K1'},
        'builds': [
          {'id': 1, 'platform': 'ios', 'status': 'failed', 'version': '1.1.0', 'error': 'Bad profile', 'created_at': '2026-11-06T10:00:00'},
          {'id': 2, 'platform': 'android', 'status': 'finished', 'version': '1.0.0', 'files': <Json>[]},
        ],
      }));
      await _pump(tester, api, dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('Acme'), findsOneWidget);
      expect(find.text('Acme Goods'), findsOneWidget);
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('PREVIEW https://preview.example/?__wx=pass #0'), findsOneWidget);
      expect(find.text('com.acme.app · v1.2.0'), findsOneWidget);
      expect(find.text('2 tabs · Classic'), findsOneWidget);
      expect(find.text('iOS failed'), findsOneWidget);
      expect(find.byIcon(converterSections['push']!.icon), findsOneWidget);

      for (final section in converterSections.values) {
        await _tap(tester, find.text(section.title));
        expect(find.byTooltip('Back to settings'), findsOneWidget, reason: section.title);
        expect(tester.takeException(), isNull, reason: section.title);
        await _tap(tester, find.byTooltip('Back to settings'));
      }
      expect(api.saved, isEmpty, reason: 'looking around saves nothing');
    });
  }

  testWidgets('chat: sends, shows what changed, and a refused message returns', (tester) async {
    final api = FakeConverterApi(_appRecord());
    final page = _TalkingPage();
    await _pump(tester, api, page: page);
    final box = _hint('Ask for a change, e.g. make the tab bar dark');
    await tester.enterText(box, '  Make it dark ');
    await tester.pump();
    await tester.tap(find.byTooltip('Send (uses AI tokens)'));
    await _settle(tester);
    expect(api.calls, contains('chat:Make it dark'));
    expect(find.text('Tab bar updated'), findsOneWidget);
    expect(find.text('Colours updated'), findsOneWidget);
    expect(getPath(page.last('wx-config'), 'config.tabs.background'), '#101010', reason: 'the preview shows it at once');
    expect(api.saved, isEmpty, reason: 'the backend already has it');

    api.failure = const ApiException('You are out of AI tokens.', statusCode: 403);
    await tester.enterText(box, 'Another');
    await tester.pump();
    await tester.tap(find.byTooltip('Send (uses AI tokens)'));
    await _settle(tester);
    expect(find.text('You are out of AI tokens.'), findsOneWidget);
    expect(tester.widget<TextField>(box).controller!.text, 'Another');
    api.failure = null;

    await _tap(tester, find.text('Make the tab bar dark'));
    expect(api.calls.last, 'chat:Make the tab bar dark');
    expect(tester.takeException(), isNull);
  });

  testWidgets('preview: ready, page, back, splash, offline, device and reload', (tester) async {
    final api = FakeConverterApi(_appRecord());
    final page = _TalkingPage();
    await _pump(tester, api, page: page);
    page.messages.clear();
    page.link.receive({'type': 'wx-ready'});
    await _settle(tester, 2);
    expect(page.last('wx-config')!['platform'], 'ios');

    page.link.receive({'type': 'wx-page', 'url': 'https://preview.example/shop?__wx=pass'});
    await _settle(tester, 2);
    expect(find.text('/shop'), findsOneWidget);

    await _tap(tester, find.byTooltip('Back in the app'));
    expect(page.last('wx-back'), isNotNull);
    await _tap(tester, find.text('Splash'));
    expect(page.last('wx-splash'), isNotNull);
    await _tap(tester, find.text('Offline'));
    expect(page.last('wx-offline')!['on'], isTrue);
    await _tap(tester, find.text('Offline'));
    expect(page.last('wx-offline')!['on'], isFalse);

    await _tap(tester, find.text('Pixel 8'));
    expect(page.last('wx-config')!['platform'], 'android');
    expect((await SharedPreferences.getInstance()).getString(converterDeviceKey), 'pixel');

    await _tap(tester, find.byTooltip('Reload'));
    expect(find.text('PAGE https://preview.example/shop?__wx=pass'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('design sections save the whole config after a moment', (tester) async {
    final api = FakeConverterApi(_appRecord());
    await _pump(tester, api);
    await _tap(tester, find.text('App info'));
    await tester.enterText(_field('App name'), 'Acme Go');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Saving'), findsOneWidget);
    await tester.enterText(_field('App name'), 'Acme Go!');
    await _settle(tester);
    expect(api.saved, hasLength(1), reason: 'typing is gathered into one save');
    expect(getPath(api.saved.last, 'app.name'), 'Acme Go!');
    expect(getPath(api.saved.last, 'deep_links.hosts'), ['acme.com'], reason: 'the rest goes along');
    expect(find.text('Saved'), findsOneWidget);

    await tester.enterText(_field('Icon background'), '#12');
    await _settle(tester);
    expect(api.saved, hasLength(1), reason: 'a half-typed colour waits');
    await tester.enterText(_field('Icon background'), '#123456');
    await _settle(tester);
    expect(getPath(api.saved.last, 'icon.background'), '#123456');

    await tester.enterText(find.descendant(of: find.byWidgetPredicate((w) => w is ConverterField && w.label == 'Version'), matching: find.byType(TextField)), '2.0.0');
    await tester.pump();
    await _tap(tester, find.text('Save'));
    expect(api.calls, contains('version:2.0.0'));
    await _tap(tester, find.text('Read my website again'));
    expect(find.text('Acme Reborn'), findsOneWidget);

    await _tap(tester, find.byTooltip('Back to settings'));
    expect(find.text('com.acme.app · v2.0.0'), findsOneWidget);
    await _tap(tester, find.text('Colours & splash'));
    await _tap(tester, find.text('1.5 seconds'));
    await _tap(tester, find.text('3 seconds'));
    await _settle(tester);
    expect(getPath(api.saved.last, 'splash.duration'), 3000, reason: 'numbers stay numbers');

    api.failure = const ApiException('The name is taken.', statusCode: 422);
    await _tap(tester, find.text('Loading spinner'));
    await _settle(tester);
    expect(find.text('Not saved'), findsOneWidget);
    expect(find.text('The name is taken.'), findsOneWidget);
    api.failure = null;
    expect(tester.takeException(), isNull);
  });

  testWidgets('tabs: style, add, pick a page, icon, move and remove', (tester) async {
    final api = FakeConverterApi(_appRecord());
    await _pump(tester, api);
    await _tap(tester, find.text('Tab bar').last);
    List<String> labels() => [for (final i in asJsonList(getPath(api.saved.last, 'tabs.items'))) '${i['label']}'];

    await _tap(tester, find.text('Floating'));
    await _tap(tester, find.text('Add a tab'));
    await _settle(tester);
    expect(getPath(api.saved.last, 'tabs.style'), 'floating');
    expect(labels(), ['Home', 'Shop', 'Contact'], reason: 'the first page not used yet');

    await _tap(tester, find.text('Add a tab'));
    await _settle(tester);
    expect(labels().last, 'New tab');
    await _tap(tester, find.byTooltip('Pages on your website').last);
    await tester.tap(find.text('https://www.acme.com/contact').last);
    await _settle(tester);
    final added = asJsonList(getPath(api.saved.last, 'tabs.items')).last;
    expect(added, {'label': 'Contact', 'icon': 'mail', 'url': 'https://www.acme.com/contact'});

    await _tap(tester, find.byTooltip('Change icon').first);
    await _tap(tester, find.byTooltip('heart'));
    await _tap(tester, find.byTooltip('Move down').first);
    await _tap(tester, find.byTooltip('Remove tab').last);
    await _settle(tester);
    expect(labels(), ['Shop', 'Home', 'Contact']);
    expect(getPath(asJsonList(getPath(api.saved.last, 'tabs.items'))[1], 'icon'), 'heart');
    expect(tester.takeException(), isNull);
  });

  testWidgets('behaviour lines, AdMob number, and a waiting change is saved on leaving', (tester) async {
    final api = FakeConverterApi(_appRecord());
    await _pump(tester, api);
    await _tap(tester, find.text('How it behaves'));
    await tester.enterText(_field('Your website addresses'), 'Acme.com\n*.acme.com,');
    await _settle(tester);
    expect(getPath(api.saved.last, 'behavior.internal_hosts'), ['acme.com', '*.acme.com']);
    expect(tester.widget<TextField>(_field('Your website addresses')).controller!.text, 'Acme.com\n*.acme.com,', reason: 'kept as typed');
    await _tap(tester, find.byTooltip('Back to settings'));
    await _tap(tester, find.text('AdMob ads'));
    await tester.enterText(_field('Full-screen ad every … pages'), '6');
    await tester.pump();
    final before = api.saved.length;
    await tester.tap(find.byTooltip('Back'));
    await _settle(tester, 4);
    expect(find.text('HOME'), findsOneWidget);
    expect(api.saved, hasLength(before + 1));
    expect(getPath(api.saved.last, 'admob.interstitial_every'), 6);
  });

  testWidgets('push: devices, key files and sending', (tester) async {
    final api = FakeConverterApi(_appRecord());
    await _pump(tester, api, picked: PickedUpload(name: 'key.json', bytes: Uint8List(3)));
    await _tap(tester, find.text('Push notifications'));
    expect(find.text('3 Android'), findsOneWidget);
    expect(find.text('Upload the service account key to send from here.'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('upload-firebase_account')));
    expect(api.calls, contains('secrets:firebase_account'));

    await _tap(tester, find.text('Send to everyone'));
    expect(find.text('Please fill out this field.'), findsNWidgets(2));
    expect(api.calls, isNot(contains('sendPush')));
    await tester.enterText(_hint('Title'), 'Big sale');
    await tester.enterText(_hint('Message'), 'Half price');
    await _tap(tester, find.text('Send to everyone'));
    expect(api.sentPush, {'title': 'Big sale', 'body': 'Half price'});
    expect(find.text('Sent to 1 phone.'), findsOneWidget);
    expect(tester.widget<TextField>(_hint('Title')).controller!.text, isEmpty);

    await _tap(tester, find.byTooltip('Remove Service account key'));
    await tester.tap(find.text('Remove'));
    await _settle(tester, 5);
    expect(api.calls, contains('removeSecrets:firebase_account'));
    expect(find.text('Upload the service account key to send from here.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('build: what is missing leads to its section, Apple details save', (tester) async {
    final api = FakeConverterApi(_appRecord());
    await _pump(tester, api);
    await _tap(tester, find.text('Build app'));
    await _tap(tester, find.text('Build iOS app'));
    expect(api.calls, isNot(contains('build:ios')), reason: 'blocked while something is missing');
    await _tap(tester, find.text('Add your App Store Connect key'));
    expect(find.text('iOS signing'), findsOneWidget);
    await tester.enterText(_field('Key ID'), ' 2X9R4HXF34 ');
    await _tap(tester, find.text('Save'));
    expect(api.secretFields, {'asc_key_id': '2X9R4HXF34'}, reason: 'trimmed, and empty fields stay out');
    expect(tester.takeException(), isNull);
  });

  testWidgets('build: starts, is watched, then downloads', (tester) async {
    final api = FakeConverterApi(_appRecord());
    final opened = <String>[];
    await _pump(tester, api, opened: opened);
    await _tap(tester, find.text('Build app'));
    await _tap(tester, find.text('Build Android app'));
    expect(api.calls, contains('build:android'));
    expect(find.text('Building…'), findsOneWidget);
    expect(find.text('Waiting'), findsOneWidget);

    api.buildsReply = {
      'builds': [
        {
          'id': 7,
          'platform': 'android',
          'status': 'finished',
          'version': '1.2.0',
          'files': [
            {'type': 'apk', 'size': 12582912},
            {'type': 'aab'},
          ],
        },
      ],
    };
    await tester.pump(const Duration(seconds: 8));
    await _settle(tester, 4);
    expect(find.text('Android app is ready to download.'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    await _tap(tester, find.text('APK · 12.0 MB'));
    expect(opened, ['https://files.example/7.apk']);
    await _tap(tester, find.text('Install on a phone'));
    expect(find.byType(QrCodeView), findsOneWidget);
    final polls = api.calls.where((c) => c == 'builds').length;
    await tester.pump(const Duration(seconds: 20));
    expect(api.calls.where((c) => c == 'builds').length, polls, reason: 'nothing left to watch');
    expect(tester.takeException(), isNull);
  });

  testWidgets('icons: a wide picture is made square, splash goes as it is', (tester) async {
    final bytes = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 60, 30), Paint()..color = const Color(0xFFFF0000));
      final image = await recorder.endRecording().toImage(60, 30);
      return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    final wide = PickedUpload(name: 'logo.png', bytes: bytes!);
    final pending = await tester.runAsync(() => checkIcon(wide));
    expect((pending!.image.width, pending.image.height), (60, 30));
    final made = await tester.runAsync(() => drawIcon(pending.image, 'fit', const Color(0xFF00FF00)));
    final square = await tester.runAsync(() => checkIcon(PickedUpload(name: 'x.png', bytes: made!)));
    expect(square, isNull, reason: '1024 × 1024 is ready to go');
    await expectLater(
      tester.runAsync(() async {
        try {
          await checkIcon(PickedUpload(name: 'x.png', bytes: Uint8List(4)));
          return '';
        } on IconProblem catch (e) {
          return e.message;
        }
      }),
      completion('That file could not be read as an image.'),
    );

    final api = FakeConverterApi(_appRecord());
    await _pump(tester, api, picked: wide);
    await _tap(tester, find.text('App info'));
    await tester.tap(find.text('Upload'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Make it a square icon'), findsOneWidget);
    expect(find.textContaining('This image is 60 × 30'), findsOneWidget);
    expect(find.textContaining('smaller than 512 pixels'), findsOneWidget);
    await tester.tap(find.text('Fit inside'));
    await tester.pump();
    await tester.tap(find.text('Use this icon'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(api.calls, contains('upload:icon:logo-1024.png'));
    expect(find.text('Make it a square icon'), findsNothing);

    await _tap(tester, find.byTooltip('Back to settings'));
    await _tap(tester, find.text('Colours & splash'));
    await _tap(tester, find.text('Upload'));
    await _settle(tester);
    expect(api.calls, contains('upload:splash:logo.png'));
    expect(getPath(api.saved.last, 'splash.logo_url'), 'https://cdn.example/splash.png');
    expect(tester.takeException(), isNull);
  });

  testWidgets('delete asks first; a refusal stays', (tester) async {
    final api = FakeConverterApi(_appRecord());
    await _pump(tester, api);
    await _tap(tester, find.byTooltip('Delete app'));
    expect(find.text('Delete this app?'), findsOneWidget);
    expect(api.calls, isNot(contains('remove')));
    api.failure = const ApiException('A build is running.');
    await tester.tap(find.text('Delete'));
    await _settle(tester, 5);
    expect(find.text('A build is running.'), findsOneWidget);
    api.failure = null;
    await _tap(tester, find.byTooltip('Delete app'));
    await tester.tap(find.text('Delete'));
    await _settle(tester, 5);
    expect(find.text('PROJECTS'), findsOneWidget);
  });

  testWidgets('not found, an empty answer, and Back', (tester) async {
    final api = FakeConverterApi(null)..failure = const ApiException('App not found.', statusCode: 404);
    await _pump(tester, api);
    expect(find.text('App not found.'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await _settle(tester, 3);
    expect(find.text('HOME'), findsOneWidget);

    await _pump(tester, FakeConverterApi(null));
    expect(find.text('The backend returned no app.'), findsOneWidget);
  });

  testWidgets('small window: the assistant and settings slide over', (tester) async {
    await _pump(tester, FakeConverterApi(_appRecord()), size: const Size(900, 700));
    expect(find.text('Acme Goods'), findsNothing);
    await _tap(tester, find.byTooltip('Close settings'));
    expect(find.text('App info'), findsNothing);
    await _tap(tester, find.byTooltip('Assistant'));
    expect(find.text('Acme Goods'), findsOneWidget);
    await _tap(tester, find.byTooltip('Close the assistant'));
    expect(find.text('Acme Goods'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

/// Reads a level-L, byte-mode code the way a scanner does: the mask from the
/// format bits, the zigzag, the block interleaving, then the text.
String _decodeQr(QrMatrix qr) {
  final n = qr.size, version = (n - 17) ~/ 4;
  final m = qr.modules;
  // (blocks, data codewords per short block, long blocks) from the standard.
  const layout = {
    2: (1, 34, 0),
    3: (1, 55, 0),
    12: (4, 92, 2), // 2 × 92 and 2 × 93
    13: (4, 107, 0),
  };
  final (blocks, short, long) = layout[version] ?? (throw StateError('Add version $version to the test'));

  var format = 0;
  for (var i = 0; i < 8; i++) {
    if (m[8][n - 1 - i]) format |= 1 << i;
  }
  for (var i = 8; i < 15; i++) {
    if (m[n - 15 + i][8]) format |= 1 << i;
  }
  // The standard's fifteen-bit strings for level L, masks 0–7.
  const formats = [0x77C4, 0x72F3, 0x7DAA, 0x789D, 0x662F, 0x6318, 0x6C41, 0x6976];
  final mask = formats.indexOf(format);
  expect(mask, isNonNegative, reason: 'valid level-L format bits');

  bool masked(int r, int c) => switch (mask) {
    0 => (r + c) % 2 == 0,
    1 => r % 2 == 0,
    2 => c % 3 == 0,
    3 => (r + c) % 3 == 0,
    4 => (r ~/ 2 + c ~/ 3) % 2 == 0,
    5 => (r * c) % 2 + (r * c) % 3 == 0,
    6 => ((r * c) % 2 + (r * c) % 3) % 2 == 0,
    _ => ((r + c) % 2 + (r * c) % 3) % 2 == 0,
  };
  const centres = {2: [6, 18], 3: [6, 22], 12: [6, 32, 58], 13: [6, 34, 62]};
  final align = centres[version]!;
  bool reserved(int r, int c) {
    if (r == 6 || c == 6) return true;
    if ((r < 9 && c < 9) || (r < 9 && c >= n - 8) || (r >= n - 8 && c < 9)) return true;
    if (version >= 7 && ((r < 6 && c >= n - 11) || (c < 6 && r >= n - 11))) return true;
    for (final a in align) {
      for (final b in align) {
        final corner = (a == 6 && b == 6) || (a == 6 && b == align.last) || (a == align.last && b == 6);
        if (!corner && (r - a).abs() <= 2 && (c - b).abs() <= 2) return true;
      }
    }
    return false;
  }

  final bits = <int>[];
  var up = true;
  for (var col = n - 1; col > 0; col -= 2) {
    if (col == 6) col--;
    for (var i = 0; i < n; i++) {
      final r = up ? n - 1 - i : i;
      for (final c in [col, col - 1]) {
        if (!reserved(r, c)) bits.add(m[r][c] != masked(r, c) ? 1 : 0);
      }
    }
    up = !up;
  }
  int read(List<int> from, int at, int count) => from.sublist(at, at + count).fold(0, (a, b) => a << 1 | b);
  final words = [for (var i = 0; i + 8 <= bits.length; i += 8) read(bits, i, 8)];
  final parts = List.generate(blocks, (_) => <int>[]);
  var at = 0;
  for (var i = 0; i <= short; i++) {
    for (var b = 0; b < blocks; b++) {
      if (i < short || b >= blocks - long) parts[b].add(words[at++]);
    }
  }
  final data = [for (final part in parts) ...part].expand((w) => [for (var i = 7; i >= 0; i--) (w >> i) & 1]).toList();
  expect(read(data, 0, 4), 4, reason: 'byte mode');
  final countBits = version < 10 ? 8 : 16;
  final length = read(data, 4, countBits);
  return String.fromCharCodes([for (var i = 0; i < length; i++) read(data, 4 + countBits + i * 8, 8)]);
}
