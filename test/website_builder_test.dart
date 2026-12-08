import 'dart:async';
import 'dart:convert';
import 'dart:typed_data' show Endian;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/gallery/image_gallery.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_edit_toolbar.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_preview.dart' show LegalSelection;
import 'package:woxelo_desktop/features/website_builder/settings/website_settings_drawer.dart';
import 'package:woxelo_desktop/features/website_builder/website_builder_api.dart';
import 'package:woxelo_desktop/features/website_builder/website_builder_screen.dart';
import 'package:woxelo_desktop/features/website_builder/website_builder_session.dart';
import 'package:woxelo_desktop/features/website_builder/website_css_framework.dart';
import 'package:woxelo_desktop/features/website_builder/website_jobs.dart';
import 'package:woxelo_desktop/features/website_builder/website_page_html.dart';
import 'package:woxelo_desktop/features/website_builder/website_preview.dart';
import 'package:woxelo_desktop/features/website_builder/website_zip.dart';

/// A small website server: the page list without markup, a page by name, and
/// saves that stick. The real WebsiteBuilderApi runs on it.
class _Server implements ApiClient {
  final gets = <(String, Map<String, dynamic>?)>[];

  /// Every request that isn't a GET.
  final writes = <(String, Map)>[];
  final stored = <String, Map<String, dynamic>>{};
  Map<String, dynamic>? item = {
    'id': 9,
    'name': 'Nexora',
    'slug': 'nexora-1',
    'website_type': 'business',
    'website_url': 'nexorawoxelosites.com',
    'temp_name': 'nexora',
    'status': 0,
  };
  List<Map<String, dynamic>> chats = [];
  FutureOr<Object?> Function(String path, Map body)? onWrite;

  /// Pages whose read by name fails.
  final broken = <String>{};

  void page(String name, String html, {String css = '', String js = ''}) =>
      stored[name] = {'id': stored.length + 1, 'pagename': name, 'htmlcode': html, 'customCss': css, 'customJs': js};

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, String? fallback}) async {
    gets.add((path, query));
    if (!path.startsWith('/projects/website/') || item == null) throw const ApiException('Project not found', statusCode: 404);
    final wanted = query?['pagename'];
    if (broken.contains(wanted)) throw const ApiException('Server error', statusCode: 500);
    return {
      'status': true,
      'project': {
        'id': 337,
        'type': 'website',
        'name': 'Nexora',
        'chats': chats,
        'item': {
          ...item!,
          'pages': [
            for (final p in stored.values)
              if (wanted == null) {'id': p['id'], 'pagename': p['pagename']} else if (p['pagename'] == wanted) p,
          ],
        },
      },
    };
  }

  Future<dynamic> _write(String path, Object? body) async {
    final map = body is Map ? body : const {};
    writes.add((path, map));
    if (path == '/websites/update-ai-website') {
      for (final p in jsonDecode(map['pagesHtml'] as String) as List) {
        stored[p['pageName'] as String]?.addAll({'htmlcode': p['htmlcode'], 'customCss': p['customCss'], 'customJs': p['customJs']});
      }
    }
    return await onWrite?.call(path, map) ?? {'status': true, 'message': 'Done.'};
  }

  @override
  Future<dynamic> post(String path, {Object? body, String? fallback}) => _write(path, body);

  @override
  Future<dynamic> delete(String path, {Object? body, String? fallback}) => _write('DELETE $path', body);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw const ApiException('Not faked');

  List<(String, Map)> get saves => [for (final w in writes) if (w.$1 == '/websites/update-ai-website') w];
  Map savedPage(int i) => (jsonDecode(saves[i].$2['pagesHtml'] as String) as List).single as Map;
}

class _Editor implements WebsitePreviewEditor {
  String? body = '<h1>Home</h1>';
  final calls = <String>[];
  Future<void>? hold;

  @override
  Future<String?> serialize(int revision) async {
    await hold;
    return body;
  }

  @override
  Future<void> dismiss() async => calls.add('dismiss');

  @override
  Future<void> modify(String op, [Object? value]) async => calls.add(value == null ? op : '$op:$value');

  @override
  Future<void> placeMedia(String targetId, Map<String, String> media, {required bool edit}) async =>
      calls.add('media:$targetId:${media['url']}:$edit');
}

class _Jobs extends WebsiteJobsApi {
  final started = <(String, Map, bool)>[];
  final answers = <({bool ok, Map body})>[];
  int polls = 0;

  @override
  Future<({bool ok, Map body})> start(String path, Map<String, dynamic> body, {bool signed = false}) async {
    started.add((path, body, signed));
    return (ok: true, body: {'jobId': 'j${started.length}', 'status': 'queued'});
  }

  @override
  Future<({bool ok, Map body})> poll(String path, String jobId) async {
    polls++;
    return answers.removeAt(0);
  }
}

class _Harness {
  _Harness() {
    server
      ..page('index', '<h1>Home</h1><a href="/about">About</a>', css: '.a{}', js: 'go()')
      ..page('about', '<h1>About us</h1>', css: '.b{}');
  }

  final server = _Server();
  final editor = _Editor();
  final jobs = _Jobs();
  final files = <(String, Uint8List)>[];
  final opened = <String>[];
  final aiPosts = <(String, Map)>[];
  FutureOr<({int status, Object? body})> Function(String path, Map body)? onAi;
  final draws = <WebsitePreviewRequest>[];
  late WebsitePreviewBridge bridge;
  late GoRouter router;

  /// Whether a drawn page says it loaded.
  bool loads = true;

  WebsitePreviewRequest get drawn => draws.last;

  Future<void> pump(
    WidgetTester tester, {
    bool dark = false,
    Size size = const Size(1360, 900),
    String? prompt,
    bool isNew = false,
    bool buildAction = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = GoRouter(initialLocation: '/', routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('HOME'))),
      GoRoute(path: '/new-project', builder: (_, _) => const Scaffold(body: Text('NEW PROJECT'))),
      GoRoute(
        path: '/website-builder-mode',
        builder: (_, _) => WebsiteBuilderScreen(slug: 'nexora-1', type: 'website', isNew: isNew),
      ),
    ]);
    addTearDown(router.dispose);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(server),
      websiteBuilderApiProvider.overrideWithValue(WebsiteBuilderApi(server, aiPost: (path, body) async {
        aiPosts.add((path, body));
        return await onAi!(path, body);
      })),
      websiteJobsApiProvider.overrideWithValue(jobs),
      websitePreviewSurfaceProvider.overrideWithValue((context, request, b) {
        bridge = b..editor = editor;
        if (draws.isEmpty || draws.last != request) {
          draws.add(request);
          if (loads) WidgetsBinding.instance.addPostFrameCallback((_) => b.onLoaded?.call(request.revision));
        }
        return const ColoredBox(color: Colors.white, child: Center(child: Text('PAGE')));
      }),
      websiteSnippetSurfaceProvider.overrideWithValue((_, html) => const Text('SNIPPET')),
      websiteFileSaverProvider.overrideWithValue((name, bytes) async => files.add((name, bytes))),
      websiteLinkOpenerProvider.overrideWithValue((url) async => opened.add(url)),
      websiteImagePickerProvider.overrideWithValue((_, _) async => const GalleryImage(url: 'https://cdn.example/a.png')),
      websiteBuildActionProvider.overrideWithValue(buildAction),
    ]);
    addTearDown(container.dispose);
    if (prompt != null) container.read(pendingWebsitePromptProvider.notifier).stage(prompt);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: dark ? AppTheme.dark() : AppTheme.light(), routerConfig: router),
    ));
    unawaited(router.push('/website-builder-mode'));
    await _settle(tester);
    if (prompt != null) expect(container.read(pendingWebsitePromptProvider), isNull, reason: 'read once');
  }

  Future<void> edit(WidgetTester tester) async {
    await _tap(tester, find.bySemanticsLabel('Edit Mode switch'));
    await _settle(tester, 12);
    expect(drawn.editMode, isTrue);
  }

  void type(String body) {
    editor.body = body;
    bridge.onDirty!(drawn.revision);
  }
}

Future<void> _settle(WidgetTester tester, [int frames = 25]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pump();
  await tester.tap(finder.first);
  await _settle(tester, 4);
}

Future<void> _menu(WidgetTester tester, String item) async {
  await _tap(tester, find.byTooltip('Quick Actions'));
  await _tap(tester, find.text(item));
}

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).first, text);
  await tester.pump();
  await tester.tap(find.bySemanticsLabel('Send message'));
  await _settle(tester);
}

Finder _text(String text) => find.textContaining(text, findRichText: true);

void main() {
  setUpAll(() {
    AppTheme.useGoogleFonts = false;
    WebsiteBuilderSession.typingStep = const Duration(milliseconds: 1);
    WebsiteJob.pollInterval = const Duration(milliseconds: 200);
  });

  group('documents', () {
    test('a fragment gets the shell, and everything injected is marked for the save', () {
      final html = websitePreviewDocument(
        htmlcode: '<style>p{}</style><div class="row"><div class="col-md-6">Hi</div></div>',
        pageCss: '.x{}',
        pageJs: 'go()',
        revision: 7,
        slug: 's</script>',
      );
      expect(html, isNot(contains('<style>p{}</style>')));
      expect(html, contains('window.__woxeloDoc = 7;'));
      expect(html, contains('<base data-source="base" href="https://app.woxelo.com/">'));
      expect(html, contains('bootstrap@5.3.3/dist/css'));
      expect(html.indexOf('.x{}'), lessThan(html.indexOf('</head>')));
      expect(html, isNot(contains('s</script>"')));
      final body = html.substring(html.indexOf('<body>'));
      for (final tag in RegExp(r'<(script|style)[^>]*>').allMatches(body)) {
        expect(tag[0], contains('data-source'), reason: 'or a save would write it into the page');
      }
    });

    test('a whole document keeps its head, with no second base', () {
      final html = websitePreviewDocument(
          htmlcode: '<!DOCTYPE html><html><head><base href="https://x.example/"></head><body><p>a</p></body></html>', revision: 1);
      expect('<base'.allMatches(html), hasLength(1));
      expect('<html'.allMatches(html), hasLength(1));
      expect(html.indexOf('__woxeloDoc'), lessThan(html.indexOf('x.example')));
    });

    test('frameworks: one or none', () {
      expect(detectCssFramework(html: '<div class="col-md-6 mt-3">').inject, [bootstrapFramework]);
      final tw = detectCssFramework(html: "<div class='md:flex w-[32px]'>", css: '--tw-ring-color: red');
      expect(tw.primary, tailwindFramework);
      expect(tw.inject, isEmpty);
      expect(detectCssFramework(html: '<div class="flex hero">').primary, isNull);
      expect(buildWebsitePageHtml(htmlcode: '<div class="md:flex">'), allOf(contains('cdn.tailwindcss.com'), isNot(contains('bootstrap.min.css'))));
    });

    test('the template renderer marks the class it adds', () {
      final html = renderTemplatePageHtml(htmlcode: '<section id="a"></section><section class="b"></section>');
      expect(html, contains('<section id="a" class="$templateSectionClass" data-woxelo-class="1">'));
      expect(html, contains('<section class="b">'));
    });

    test('links, fragments, addresses', () {
      const pages = ['index', 'About'];
      expect(findPageByHref('/about?x=1#team', pages), 'About');
      expect(findPageByHref('../about.html', pages), 'About');
      expect(findPageByHref('https://site.com/home', pages), 'index');
      expect(findPageByHref('/shop', pages), isNull);
      expect(liveLinkFor('/shop', 'https://a.example'), 'https://a.example/shop');
      expect(liveLinkFor('https://b.example/x', 'https://a.example'), 'https://b.example/x');
      expect(toHtmlFragment('<!DOCTYPE html><html><head><title>t</title></head><body class="b"><header>H</header></body></html>'),
          '<header>H</header>');
      expect(toHtmlFragment('<p>a</p>'), '<p>a</p>');
      expect(websiteAddress('nexorawoxelosites.com'), 'https://nexora.woxelosites.com');
      expect(websiteAddress('https://nexora.woxelosites.com/a'), 'https://nexora.woxelosites.com/a');
      expect(websiteAddress('shop.example'), 'https://shop.example');
      expect(websiteAddress(''), '');
      expect(stripLeadingJsonLd('{"@context":"x}"} {"a":1} run()'), 'run()');
      expect(stripLeadingJsonLd('{ run() }'), '{ run() }');
      expect(normalizeCloneUrl('acme.com'), 'https://acme.com/');
      expect(normalizeCloneUrl('acme'), '');
      expect(cloneProblem('acme.com/login', '5'), contains("can't be cloned"));
      expect(cloneProblem('acme.com', '101'), 'Choose between 1 and 100 pages.');
      expect(cloneProblem('acme.com', ''), isNull);
    });

    test('stored chats', () {
      final chats = parseWebsiteChats([
        {'role': 'user', 'message': 'Hello'},
        {'role': 'ai', 'message': jsonEncode({'type': 'website_create'})},
        {'role': 'ai', 'message': jsonEncode({'type': 'page_edit', 'section': 'hero'})},
        {'role': 'ai', 'message': {'type': 'page_update', 'changes': [1, 2]}},
        {'role': 'ai', 'message': '<b>Bold</b> &amp; plain'},
      ]);
      expect(chats.map((c) => c.text),
          ['Hello', 'Updated the hero section.', '✅ Updated 2 sections on your page', 'Bold & plain']);
      expect(chats.first.isUser, isTrue);
    });

    test('the zip', () {
      expect(crc32(utf8.encode('123456789')), 0xCBF43926);
      const pages = [
        WebsitePage(id: 1, pagename: 'index', htmlcode: '<a href="/about">A</a>', pageCss: '.a{}'),
        WebsitePage(id: 2, pagename: 'About', htmlcode: '<a href="/">H</a><a href="https://x.example">X</a>', pageJs: 'go()'),
      ];
      final files = websiteZipFiles(pages);
      expect(files.keys, ['index.html', 'css/index.css', 'about.html', 'js/about.js']);
      expect(files['index.html'], allOf(contains('href="about.html"'), contains('href="css/index.css"')));
      expect(files['about.html'], allOf(contains('href="index.html"'), contains('href="https://x.example"'), contains('src="js/about.js"')));
      final zip = buildStoredZip(files, at: DateTime(2026, 12, 2));
      expect(zip.sublist(0, 4), [0x50, 0x4B, 3, 4]);
      final end = ByteData.sublistView(zip, zip.length - 22);
      expect(end.getUint32(0, Endian.little), 0x06054B50);
      expect(end.getUint16(10, Endian.little), 4);
      final start = end.getUint32(16, Endian.little);
      expect(start + end.getUint32(12, Endian.little), zip.length - 22);
      expect(ByteData.sublistView(zip, start).getUint32(0, Endian.little), 0x02014B50);
    });
  });

  for (final dark in [false, true]) {
    for (final size in const [Size(1360, 900), Size(1265, 680)]) {
      testWidgets('loads, switches page, edits (${dark ? 'dark' : 'light'}, ${size.width.toInt()})', (tester) async {
        final h = _Harness();
        h.server
          ..item!['status'] = 1
          ..chats = [
            {'role': 'user', 'message': 'Make a site'},
            {'role': 'ai', 'message': 'Here it is.'},
          ];
        await h.pump(tester, dark: dark, size: size);
        expect(find.text('Nexora'), findsOneWidget);
        expect(_text('Here it is.'), findsOneWidget);
        expect(find.text('PAGE'), findsOneWidget);
        expect(find.text('Loading page'), findsNothing);
        expect(find.text('View Live'), findsOneWidget);
        expect(h.draws, hasLength(1), reason: 'the list and the page make one draw');
        expect(h.drawn.html, contains('<h1>Home</h1>'));
        expect(h.server.gets.map((g) => g.$2?['pagename']), [null, 'index']);

        await _tap(tester, find.byTooltip('Choose a page'));
        await _tap(tester, find.text('About'));
        await _settle(tester, 12);
        expect(h.drawn.html, contains('About us'));
        expect(h.drawn.pagename, 'about');
        expect(h.server.gets.last.$2, {'pagename': 'about'});

        await h.edit(tester);
        expect(_text('double-click or right-click it to edit'), findsOneWidget);
        h.bridge.onSelect!(const LegalSelection(id: 'element-1', rect: Rect.fromLTWH(100, 300, 300, 40), fontSize: 18));
        await _settle(tester, 2);
        expect(find.byType(LegalEditToolbar), findsOneWidget);
        expect(h.server.writes, isEmpty, reason: 'opening, switching and entering edit mode write nothing');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a missing project says so', (tester) async {
    final h = _Harness();
    h.server.item = null;
    await h.pump(tester);
    expect(find.text('Project not found'), findsOneWidget);
    await _tap(tester, find.text('Create again'));
    expect(find.text('NEW PROJECT'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no pages yet: Refresh looks again', (tester) async {
    final h = _Harness();
    h.server.stored.clear();
    await h.pump(tester);
    expect(find.text('No pages to display yet'), findsOneWidget);
    expect(find.text('Edit Mode'), findsNothing);
    h.server.page('index', '<h1>Built</h1>');
    await _tap(tester, find.text('Refresh'));
    await _settle(tester, 12);
    expect(h.drawn.html, contains('Built'));
  });

  testWidgets('preview links switch page, or open the live site', (tester) async {
    final h = _Harness();
    h.server.item!['status'] = 1;
    await h.pump(tester);
    h.bridge.onLink!('/about.html');
    await _settle(tester, 12);
    expect(h.drawn.pagename, 'about');
    h.bridge.onLink!('/shop');
    await _settle(tester, 2);
    expect(h.opened, ['https://nexora.woxelosites.com/shop']);
    await _tap(tester, find.text('View Live'));
    expect(h.opened.last, 'https://nexora.woxelosites.com');
  });

  group('saving', () {
    testWidgets('a tick with no edit, or an edit that changed nothing, writes nothing', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await _settle(tester, 160);
      expect(h.server.writes, isEmpty, reason: 'just opened');
      await h.edit(tester);
      await _settle(tester, 160);
      expect(h.server.writes, isEmpty, reason: 'editing, nothing typed');
      h.bridge.onDirty!(h.drawn.revision);
      await _settle(tester, 160);
      expect(h.server.writes, isEmpty, reason: 'reads the same as at the start');
      expect(tester.takeException(), isNull);
    });

    testWidgets('no write from a page that never loaded, came back empty, or is another draw', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      h.loads = false;
      await _tap(tester, find.bySemanticsLabel('Edit Mode switch'));
      await _settle(tester, 4);
      h.type('<h1>X</h1>');
      await _settle(tester, 160);
      expect(h.server.writes, isEmpty, reason: 'no baseline');

      h.bridge.onLoaded!(h.drawn.revision);
      await _settle(tester, 2);
      h.type('');
      await _settle(tester, 160);
      expect(h.server.writes, isEmpty, reason: 'empty');
      h.bridge.onDirty!(h.drawn.revision - 1);
      await tester.pump();
      expect(h.server.writes, isEmpty);
    });

    testWidgets('autosave writes the one edited page and leaves the editor alone', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.edit(tester);
      final draws = h.draws.length;
      h.type('<style>x{}</style><h1>Typed</h1>');
      await _settle(tester, 160);
      expect(h.server.saves, hasLength(1));
      expect(h.server.saves.single.$2['slug'], 'nexora-1');
      expect(h.server.saves.single.$2['save_chat'], 'no');
      expect(h.server.savedPage(0), {'pageName': 'index', 'htmlcode': '<h1>Typed</h1>', 'customCss': '.a{}', 'customJs': 'go()'});
      expect(find.text('Saved'), findsOneWidget);
      expect(h.draws, hasLength(draws), reason: 'not redrawn');
      expect(h.drawn.editMode, isTrue);
      await _settle(tester, 160);
      expect(h.server.saves, hasLength(1), reason: 'nothing new to save');

      // Leaving edit mode shows the saved page, not the one from before.
      await _tap(tester, find.bySemanticsLabel('Edit Mode switch'));
      await _settle(tester, 12);
      expect(h.drawn.editMode, isFalse);
      expect(h.drawn.html, contains('Typed'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Save Changes saves and ends the session; a failure keeps the edit', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.edit(tester);
      h.type('<h1>Mine</h1>');
      await tester.pump();
      h.server.onWrite = (_, _) => throw const ApiException('Disk full', statusCode: 500);
      await _tap(tester, find.text('Save Changes'));
      expect(_text('Could not save to server: Disk full. Changes kept locally.'), findsOneWidget);
      expect(h.drawn.editMode, isTrue);
      h.server.onWrite = null;
      await _tap(tester, find.text('Save Changes'));
      await _settle(tester, 12);
      expect(h.server.saves, hasLength(2));
      expect(h.server.savedPage(1)['htmlcode'], '<h1>Mine</h1>');
      expect(h.drawn.editMode, isFalse);
      expect(h.drawn.html, contains('Mine'));
      expect(_text('Changes saved!'), findsOneWidget);
    });

    testWidgets('a page picked while the old one is read is never written over', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.edit(tester);
      h.type('<h1>Index edit</h1>');
      final reading = Completer<void>();
      h.editor.hold = reading.future;
      await _settle(tester, 160);
      await _tap(tester, find.byTooltip('Choose a page'));
      await _tap(tester, find.text('About'));
      await _tap(tester, find.text('Leave'));
      reading.complete();
      await _settle(tester, 12);
      expect(h.server.saves, isEmpty);
      expect(h.server.stored['about']!['htmlcode'], '<h1>About us</h1>');
      expect(h.drawn.pagename, 'about');
    });

    testWidgets('switching page with an unsaved edit asks first', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.edit(tester);
      h.type('<h1>Mine</h1>');
      await tester.pump();
      await _tap(tester, find.byTooltip('Choose a page'));
      await _tap(tester, find.text('About'));
      expect(find.text('Unsaved changes'), findsOneWidget);
      await _tap(tester, find.text('Stay'));
      expect(h.drawn.pagename, 'index');
    });

    testWidgets('a page that could not be read cannot be edited', (tester) async {
      final h = _Harness();
      h.server.broken.add('index');
      await h.pump(tester);
      await _tap(tester, find.bySemanticsLabel('Edit Mode switch'));
      await _settle(tester, 6);
      expect(h.drawn.editMode, isFalse);
      expect(find.text('Save Changes'), findsNothing);
      expect(h.server.writes, isEmpty);
    });

    testWidgets('a page that starts over is drawn from its last save, never saved as it began', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.edit(tester);
      h.type('<h1>Autosaved</h1>');
      await _settle(tester, 160);
      expect(h.server.saves, hasLength(1));
      h.type('<h1>Pending</h1>');
      final old = h.drawn.revision;
      // The document reloaded: it reads as it did before the autosave.
      h.editor.body = '<h1>Home</h1>';
      h.bridge.onLost!(old);
      await _settle(tester, 160);
      expect(h.server.saves, hasLength(1));
      expect(h.drawn.revision, greaterThan(old));
      expect(h.drawn.html, contains('Autosaved'));
    });

    testWidgets('changing the preview size keeps the surface', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.edit(tester);
      final before = tester.element(find.text('PAGE'));
      await _tap(tester, find.byTooltip('Choose preview size'));
      await _tap(tester, find.text('Mobile'));
      await _settle(tester, 5);
      expect(tester.element(find.text('PAGE')), same(before));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the toolbar and images', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.edit(tester);
      h.bridge.onSelect!(const LegalSelection(id: 'element-1', rect: Rect.fromLTWH(100, 400, 300, 40), fontSize: 18));
      await _settle(tester, 2);
      await _tap(tester, find.byTooltip('Bold'));
      await _tap(tester, find.byTooltip('Insert Element'));
      await _tap(tester, find.text('Image'));
      expect(h.editor.calls, ['bold', 'dismiss', 'media:element-1:https://cdn.example/a.png:false']);
      expect(tester.takeException(), isNull);
    });
  });

  group('chat', () {
    Future<_Harness> reply(WidgetTester tester, Object? body, {int status = 200}) async {
      final h = _Harness();
      h.onAi = (_, _) => (status: status, body: body);
      await h.pump(tester);
      await _send(tester, 'Do it');
      return h;
    }

    testWidgets('page_edit changes the page named, and nothing is saved from here', (tester) async {
      final h = await reply(tester, {
        'status': true,
        'reply': {'type': 'page_edit', 'page': 'index', 'summary': 'Bolder now.', 'data': {'htmlcode': '<h1>Bold</h1>'}},
      });
      final (path, body) = h.aiPosts.single;
      expect(path, '/projects/337/ai-website-chat');
      expect(body['message'], 'Do it');
      expect(body['website_slug'], 'nexora-1');
      expect(body['website_id'], 9);
      expect(body['pagename'], 'index');
      expect(body['save_chat'], 'yes');
      expect(body['model'], isNotEmpty);
      expect(h.drawn.html, allOf(contains('<h1>Bold</h1>'), contains('.a{}')));
      expect(_text('Bolder now.'), findsWidgets);
      expect(h.server.writes, isEmpty);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    });

    testWidgets('page_update without markup reads the page again', (tester) async {
      final h = _Harness();
      h.onAi = (_, _) {
        h.server.stored['index']!['htmlcode'] = '<p>S</p>';
        return (status: 200, body: {'status': true, 'reply': {'type': 'page_update'}});
      };
      await h.pump(tester);
      await _send(tester, 'Shorter');
      await _settle(tester, 12);
      expect(h.drawn.html, contains('<p>S</p>'));
      expect(_text('Page updated successfully!'), findsWidgets);
    });

    testWidgets('page_create adds a page without moving', (tester) async {
      final h = await reply(tester, {
        'status': true,
        'reply': {'type': 'page_create', 'page': 'shop', 'data': {'htmlcode': '<h1>Shop</h1>'}},
      });
      expect(_text('"shop" page created successfully!'), findsWidgets);
      expect(h.drawn.pagename, 'index');
      await _tap(tester, find.byTooltip('Choose a page'));
      expect(find.text('Shop'), findsOneWidget);
    });

    testWidgets('website_create shows the index and builds the pages left, once each', (tester) async {
      final h = _Harness();
      h.onAi = (_, body) {
        if (body['message'] == 'New site') {
          return (status: 200, body: {
            'status': true,
            'reply': {
              'type': 'website_create',
              'reply': 'Your site is up.',
              'pages': [{'pagename': 'index', 'htmlcode': '<h1>Fresh</h1>'}],
              'remaining_pages': ['contact', 'shop'],
            },
          });
        }
        final name = RegExp('"(.+)"').firstMatch(body['message'] as String)![1];
        return (status: 200, body: {
          'status': true,
          'reply': {'type': 'website_create', 'pages': [{'pagename': name, 'htmlcode': '<p>$name</p>'}], 'remaining_pages': ['contact', 'shop']},
        });
      };
      await h.pump(tester);
      await _send(tester, 'New site');
      await _settle(tester);
      expect(h.drawn.html, contains('Fresh'));
      expect(_text('Your site is up.'), findsOneWidget);
      expect(h.aiPosts.map((p) => p.$2['message']), ['New site', 'Create the "contact" page', 'Create the "shop" page']);
      expect(h.aiPosts.last.$2['save_chat'], 'no');
      expect(h.server.writes, isEmpty);
    });

    testWidgets('website_rebuild replaces the page showing', (tester) async {
      final h = await reply(tester, {
        'status': true,
        'type': 'website_rebuild',
        'website_name': 'Nexora',
        'pages': [{'pagename': 'index', 'htmlcode': '<h1>Rebuilt</h1>'}],
      });
      expect(h.drawn.html, contains('Rebuilt'));
      expect(_text('"Nexora" has been rebuilt!'), findsOneWidget);
    });

    testWidgets('questions and plain answers are typed out', (tester) async {
      final h = await reply(tester, {
        'status': true,
        'reply': {'type': 'page_request', 'questions': ['Which city?', 'Which year?']},
      });
      expect(_text('Which year?'), findsOneWidget);
      h.onAi = (_, _) => (status: 200, body: {
            'status': true,
            'reply': {'type': 'website_plan', 'website_summary': 'A bakery site.', 'questions': ['Name?']},
          });
      await _send(tester, 'Plan');
      expect(_text('A bakery site.'), findsOneWidget);
      h.onAi = (_, _) => (status: 200, body: {'status': true, 'reply': {'type': 'answer', 'message': 'Your subscription section is live.'}});
      await _send(tester, 'Why');
      expect(_text('Your subscription section is live.'), findsOneWidget);
    });

    testWidgets('out of tokens, with the reason the server hides in a 200', (tester) async {
      await reply(tester, {'status': false, 'message': 'Failed to process AI request', 'error': 'You have run out of AI tokens.'});
      expect(_text('You have run out of AI tokens.'), findsWidgets);
      expect(_text('Failed to process'), findsNothing);
      // The test font's square letters overflow the shared top-up button by a pixel.
      tester.takeException();
    });

    testWidgets('an edit in hand is saved before the AI is asked', (tester) async {
      final h = _Harness();
      h.onAi = (_, _) {
        expect(h.server.saves, hasLength(1));
        return (status: 200, body: {'status': true, 'reply': {'message': 'Ok'}});
      };
      await h.pump(tester);
      await h.edit(tester);
      h.type('<h1>Typed</h1>');
      await _send(tester, 'Go on');
      expect(h.aiPosts, hasLength(1));
      expect(h.server.savedPage(0)['htmlcode'], '<h1>Typed</h1>');
    });

    testWidgets('a staged prompt goes out once, and waits for a record not there yet', (tester) async {
      final h = _Harness();
      final pages = Map.of(h.server.stored);
      h.server.stored.clear();
      h.onAi = (_, _) {
        h.server.stored.addAll(pages);
        return (status: 404, body: {'message': 'Item not found'});
      };
      await h.pump(tester, prompt: 'A site for my bakery');
      await _settle(tester, 40);
      expect(h.aiPosts.single.$2['message'], 'A site for my bakery');
      expect(_text('Item not found'), findsNothing);
      expect(h.drawn.html, contains('<h1>Home</h1>'));
      expect(h.server.writes, isEmpty);
    });

    testWidgets('just created: one success message, saved to the project', (tester) async {
      final h = _Harness();
      await h.pump(tester, isNew: true);
      final (path, body) = h.server.writes.single;
      expect(path, '/projects/save-template-custom-message');
      expect(body['message'], contains('Nexora'));
    });

    testWidgets('quick commands fill the box; leaving mid-reply asks', (tester) async {
      final h = _Harness();
      final answer = Completer<({int status, Object? body})>();
      h.onAi = (_, _) => answer.future;
      await h.pump(tester);
      await _tap(tester, find.text('Visual Edit'));
      await _tap(tester, find.text('/rebuild website'));
      expect(h.aiPosts, isEmpty);
      await tester.tap(find.bySemanticsLabel('Send message'));
      await _settle(tester, 4);
      await _tap(tester, find.byTooltip('Back'));
      expect(find.text('Leave this page?'), findsOneWidget);
      await _tap(tester, find.text('Leave'));
      await _settle(tester, 5);
      expect(find.text('HOME'), findsOneWidget);
      answer.complete((status: 200, body: {'status': true, 'reply': {'message': 'late'}}));
      await _settle(tester, 5);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('deleting a page takes two steps', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await _menu(tester, 'Delete page');
    await _tap(tester, find.text('Index').last);
    await _tap(tester, find.text('Delete page').last);
    expect(h.server.writes, isEmpty);
    await _tap(tester, find.text('Yes, delete "Index"'));
    await _settle(tester, 12);
    expect(h.server.writes.single.$1, 'DELETE /projects/337/website/nexora-1/pages/index');
    expect(h.drawn.pagename, 'about');
    expect(h.drawn.html, contains('About us'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Site Settings: the drawer gets a whole address, publishes, and sends to chat', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    WebsiteSettingsDrawer drawer() => tester.widget(find.byType(WebsiteSettingsDrawer));
    expect(drawer().open, isFalse);
    await _tap(tester, find.text('Site Settings'));
    expect(drawer().open, isTrue);
    final b = drawer().bindings;
    expect((b.websiteUrl, b.tempName, b.projectId, b.websiteId), ('https://nexora.woxelosites.com', 'nexora', 337, 9));
    expect((b.canPublish, b.canDelete, b.isPublished), (true, true, false));
    expect(h.server.writes.map((w) => '${w.$1} ${w.$2}'), ['/websites/builder-settings {slug: nexora-1}'], reason: 'a read, whatever its verb');

    b.onPublishToggle();
    await _settle(tester, 4);
    expect('${h.server.writes.last}', '(/websites/publish, {slug: nexora-1})');
    expect(drawer().bindings.isPublished, isTrue);
    expect(find.text('View Live'), findsWidgets);
    drawer().bindings.onPublishToggle();
    await _settle(tester, 4);
    expect(h.server.writes.last.$1, '/websites/unpublish');

    final seo = Completer<Object?>();
    h.server.onWrite = (path, _) => path == '/websites/seo-optimization' ? seo.future : null;
    drawer().bindings.onOptimizeWithAi();
    await _settle(tester, 2);
    expect(drawer().bindings.isOptimizing, isTrue);
    seo.complete({'message': 'Optimized.'});
    await _settle(tester, 2);
    expect(drawer().bindings.isOptimizing, isFalse);

    drawer().bindings.sendToChat('Use blue');
    await _settle(tester, 6);
    expect(drawer().open, isFalse);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Use blue');
    expect(h.aiPosts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting the site needs its name, then leaves', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    tester.widget<WebsiteSettingsDrawer>(find.byType(WebsiteSettingsDrawer)).bindings.onDeleteSite();
    await _settle(tester, 4);
    await _tap(tester, find.text('Delete site'));
    expect(h.server.writes, isEmpty);
    await tester.enterText(find.byType(TextField).last, 'nexora');
    await tester.pump();
    await _tap(tester, find.text('Delete site'));
    await _settle(tester, 6);
    expect(h.server.writes.single.$1, 'DELETE /projects/337');
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('copy and ZIP, reading the pages not opened yet', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _menu(tester, 'Copy code');
    expect(copied, startsWith('<h1>Home</h1>'));
    await _tap(tester, find.text('Download ZIP'));
    expect(h.files.single.$1, 'nexora-1.zip');
    expect(latin1.decode(h.files.single.$2), allOf(contains('about.html'), contains('About us')));
    expect(find.text('Build website'), findsNothing, reason: 'off the menu, as on the web');
    expect(h.draws, hasLength(1));
    expect(h.server.writes, isEmpty);
  });

  for (final size in const [Size(1360, 900), Size(1265, 680)]) {
    testWidgets('clone: checks, crawl, then batches with the mode only on the first (${size.width.toInt()})', (tester) async {
      final h = _Harness();
      h.jobs.answers.addAll([
        (ok: true, body: {'status': 'processing'}),
        (ok: true, body: {
          'status': 'done',
          'source': 'https://acme.com',
          'site': {'website_name': 'Acme', 'description': 'We make things', 'website_type': ''},
          'pages': [
            for (final n in ['index', 'team', 'shop'])
              {'pagename': n, 'htmlcode': '<p>$n</p>', 'customCss': '.c{}', 'external_scripts': ['https://x.example/a.js']},
          ],
        }),
      ]);
      await h.pump(tester, size: size, dark: size.width < 1300);
      await _menu(tester, 'Clone website');
      final url = find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));
      expect(url, findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'https://yourwebsite.com'), 'acme.com/login');
      await tester.pump();
      await _tap(tester, find.text('Clone'));
      expect(_text("can't be cloned"), findsOneWidget);
      expect(h.jobs.started, isEmpty);
      await tester.enterText(find.widgetWithText(TextField, 'https://yourwebsite.com'), 'acme.com');
      await tester.pump();
      await tester.tap(find.text('Clone'));
      await _settle(tester, 8);
      expect(h.jobs.started.single.$1, '/api/website-clone');
      expect(h.jobs.started.single.$2, {'url': 'https://acme.com/', 'maxPages': 5});
      expect(h.jobs.started.single.$3, isTrue, reason: 'the web sends the token with the clone request');
      expect(find.text('Clone ready'), findsOneWidget);
      expect(find.text('SNIPPET'), findsOneWidget);
      expect(find.text('→ index-2'), findsOneWidget);
      expect(h.server.writes, isEmpty);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Replace'));
      await _tap(tester, find.text('Cancel').last);
      await _tap(tester, find.text('Merge'));
      expect(_text('Nothing is removed.'), findsOneWidget);
      expect(h.server.writes, isEmpty);
      await _tap(tester, find.text('Add the pages'));
      await _settle(tester, 12);
      final sent = [for (final w in h.server.writes) w.$2];
      expect(h.server.writes.map((w) => w.$1).toSet(), {'/websites/update-website-clone-data'});
      expect(sent.map((b) => b['mode']), ['merge', 'merge']);
      expect((sent.first['website_name'], sent.first['website_description'], sent.first.containsKey('website_type')),
          ('Acme', 'We make things', false));
      expect(sent.last.containsKey('website_name'), isFalse);
      final pages = [for (final b in sent) ...jsonDecode(b['pageData'] as String) as List];
      expect(pages.map((p) => p['pageName']), ['index-2', 'team', 'shop']);
      expect(pages.every((p) => '${p['data_category']}'.isNotEmpty), isTrue);
      expect(find.text('Clone ready'), findsNothing);
      expect(_text('3 pages saved. index → index-2.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('a sync or replace of several batches only says so on the first', () async {
    final server = _Server();
    final result = await WebsiteBuilderApi(server).applyPages(slug: 's', mode: cloneSync, pages: [
      for (var i = 0; i < 5; i++) {'pagename': 'p$i', 'htmlcode': 'x'},
    ]);
    expect(result.success, isTrue);
    expect(server.writes.map((w) => w.$2['mode']), ['sync', 'merge', 'merge']);
  });

  testWidgets('build: one job per page; a failed save keeps the pages', (tester) async {
    final h = _Harness();
    Map done(String name, [List<String> left = const []]) => {
          'status': 'done',
          'reply': 'Built $name.',
          'remainingPages': left,
          'pages': [{'pagename': name, 'htmlcode': '<p>$name</p>', 'page_css': '.p{}'}],
        };
    h.jobs.answers.addAll([(ok: true, body: done('Home', ['Team'])), (ok: true, body: done('Team'))]);
    h.server.onWrite = (_, _) => throw const ApiException('No', statusCode: 500);
    await h.pump(tester, buildAction: true);
    await _menu(tester, 'Build website');
    expect(h.jobs.started, isEmpty);
    await _tap(tester, find.textContaining('A homepage for a dental clinic'));
    await tester.tap(find.text('Build page'));
    await _settle(tester, 12);
    expect(h.jobs.started.map((s) => s.$1), ['/api/website-build', '/api/website-build']);
    expect(h.jobs.started.every((s) => !s.$3), isTrue, reason: 'no token');
    expect(h.jobs.started.last.$2['existingPages'], ['index', 'about', 'Home']);
    expect(find.text('Page ready'), findsOneWidget);
    await _tap(tester, find.text('Merge'));
    await _tap(tester, find.text('Add the pages'));
    await _tap(tester, find.text('Cancel').last);
    expect(find.text('Page ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
