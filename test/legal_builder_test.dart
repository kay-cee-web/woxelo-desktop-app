import 'dart:async';
import 'dart:convert';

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
import 'package:woxelo_desktop/features/analytics/analytics_api.dart';
import 'package:woxelo_desktop/features/gallery/image_gallery.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_builder_api.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_builder_session.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_edit_toolbar.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_html_format.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_page_builder_screen.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_preview.dart';
import 'package:woxelo_desktop/features/react_builder/panels/activity_panel.dart';
import 'package:woxelo_desktop/features/tools/integrations/integrations_api.dart';

/// Answers by path; a handler may throw. The real LegalBuilderApi runs on it,
/// so the requests' paths and bodies are tested too.
class _FakeClient implements ApiClient {
  final gets = <String>[];
  final posts = <(String, Map)>[];
  Map<String, dynamic>? record;
  List<Map<String, dynamic>> chats = [];
  FutureOr<Map<String, dynamic>> Function(String path, Map body)? onPost;
  List<Map<String, dynamic>> versions = [];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, String? fallback}) async {
    gets.add(path);
    if (path.endsWith('/versions')) return {'versions': versions};
    if (path.startsWith('/projects/legal_page/')) {
      if (record == null) throw const ApiException('Not found', statusCode: 404);
      return {
        'status': true,
        'project': {'id': 337, 'type': 'legal_page', 'name': 'Privacy', 'item': record, 'chats': chats},
      };
    }
    throw UnimplementedError('GET $path');
  }

  @override
  Future<dynamic> post(String path, {Object? body, String? fallback}) async {
    final map = body is Map ? body : const {};
    posts.add((path, map));
    return onPost!(path, map);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _FakeEditor implements LegalPreviewEditor {
  String? body = '<h1>Privacy</h1><p>Edited text.</p>';
  final calls = <String>[];

  @override
  Future<String?> serialize(String customJs) async {
    calls.add('serialize:$customJs');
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

class _FakeIntegrations implements IntegrationsApi {
  @override
  Future<List<Map<String, dynamic>>> fetchAll() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _FakeActivity implements ActivityLogApi {
  Object? projectId;

  @override
  Future<ActivityPage> load(Object projectId, {int page = 1, int perPage = activitiesPerPage}) async {
    this.projectId = projectId;
    return parseActivityPage({
      'logs': {
        'data': [
          {'id': 1, 'event': 'page_updated', 'user_id': 4, 'created_at': '2026-11-30T10:00:00Z'},
        ],
      },
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _FakeStats implements WebsiteStatisticsApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<Never>.error(const ApiException('Failed to load statistics.'));
}

Map<String, dynamic> _record({String html = '<h1>Privacy</h1><p>We keep your data safe.</p>'}) => {
      'id': 9,
      'project_id': 337,
      'name': 'Privacy Policy',
      'type': 'privacy-policy',
      'slug': 'privacy-1',
      'htmlcode': html,
      'customCss': '.x{color:red}',
      'customJs': 'var a = 1;',
    };

class _Harness {
  final client = _FakeClient();
  final editor = _FakeEditor();
  final activity = _FakeActivity();
  final saved = <(String, Uint8List)>[];
  late LegalPreviewBridge bridge;
  late LegalPreviewRequest drawn;
  late GoRouter router;

  Future<void> pump(WidgetTester tester, {bool dark = false, bool fromTemplate = false, String? prompt, double width = 1360}) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = GoRouter(initialLocation: '/', routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('HOME'))),
      GoRoute(
        path: '/legal-page-builder/:slug',
        builder: (_, s) => LegalPageBuilderScreen(slug: s.pathParameters['slug']!, type: 'legal_page', fromTemplate: fromTemplate),
      ),
    ]);
    addTearDown(router.dispose);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      legalBuilderApiProvider.overrideWithValue(LegalBuilderApi(client)),
      legalPreviewSurfaceProvider.overrideWithValue((context, request, b) {
        bridge = b..editor = editor;
        drawn = request;
        return const ColoredBox(color: Colors.white, child: Center(child: Text('DOCUMENT')));
      }),
      legalFileSaverProvider.overrideWithValue((name, bytes) async => saved.add((name, bytes))),
      legalImagePickerProvider.overrideWithValue((_, _) async => const GalleryImage(url: 'https://cdn.example/a.png')),
      integrationsApiProvider.overrideWithValue(_FakeIntegrations()),
      activityLogApiProvider.overrideWithValue(activity),
      websiteStatisticsApiProvider.overrideWithValue(_FakeStats()),
    ]);
    addTearDown(container.dispose);
    if (prompt != null) container.read(pendingLegalPromptProvider.notifier).stage(prompt);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: dark ? AppTheme.dark() : AppTheme.light(), routerConfig: router),
    ));
    router.push('/legal-page-builder/privacy-1');
    await _settle(tester);
    if (prompt != null) expect(container.read(pendingLegalPromptProvider), isNull, reason: 'read once');
  }
}

Future<void> _settle(WidgetTester tester, [int frames = 25]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.bySemanticsLabel('Send message'));
  await _settle(tester);
}

Finder _text(String text) => find.textContaining(text, findRichText: true);

void main() {
  setUpAll(() {
    AppTheme.useGoogleFonts = false;
    LegalBuilderSession.typingStep = const Duration(milliseconds: 1);
  });

  group('reading and rendering', () {
    test('the document: styles out, markdown in, custom CSS and JS last', () {
      final html = renderLegalPageHtml(
        htmlContent: '<style>p{}</style>## Data\n**Rights**: yes',
        title: 'T',
        customCss: '.x{}',
        customJs: 'go()',
      );
      expect(html, contains('<title>T</title>'));
      expect(html, contains('<h2>Data</h2>'));
      expect(html, contains('<h3>Rights</h3>'));
      expect(html, isNot(contains('<style>p{}</style>')));
      expect(html, contains('<style>\n.x{}\n</style>'));
      expect(html, contains('<script>\ngo()\n</script>'));
      expect(html, isNot(contains('[data-editable]:hover')));
      expect(renderLegalPageHtml(htmlContent: 'x', editMode: true), contains('[data-editable]:hover'));
    });

    test('stored chats', () {
      LegalChatMessage ai(Map m) => parseLegalChat({'role': 'ai', 'message': jsonEncode(m)});
      expect(parseLegalChat({'role': 'user', 'message': '{"a":1}'}).text, '{"a":1}');
      expect(parseLegalChat({'role': 'ai', 'message': 'plain'}).messageType, 'answer');
      expect(ai({'type': 'data_request', 'data_needed': ['business_name']}).text, endsWith('1. **business name**'));
      expect(ai({'type': 'page_request', 'questions': ['Where?'], 'page': 'eula'}).text, startsWith('To create your eula'));
      expect(ai({'type': 'page_edit', 'page': 'eula'}).text, "I've updated the eula. Check the preview.");
    });

    test('versions, stored check, colours and formatting', () {
      final v = parseLegalVersions({
        'data': [
          {'id': 1, 'created_at': '2026-11-01 10:00:00', 'version': 1},
          {'id': 3},
          {'id': 2, 'created_at': '2026-11-02 10:00:00', 'page': {'pagename': 'home'}},
        ],
      });
      expect(v.map((e) => e.id), ['2', '1', '3']);
      expect(v.first.pageName, 'home');
      expect(looksStored('<p>a</p> <p>b</p>', '<p>a</p><p>b</p>'), isTrue);
      expect(looksStored('<p>a</p>', '<p>b</p>'), isFalse);
      expect(cssColorToHex('rgb(255, 0, 16)'), '#ff0010');
      expect(cssColorToHex('rgba(0, 0, 0, 0)'), isNull);
      expect(legalFontLabel('"Times New Roman", serif'), 'Times New Roman');
      expect(formatLegalHtml('<div><p>Hi <b>you</b></p><hr><ul><li>a</li></ul></div>'),
          '<div>\n  <p>Hi <b>you</b></p>\n  <hr>\n  <ul>\n    <li>a</li>\n  </ul>\n</div>');
    });
  });

  for (final dark in [false, true]) {
    testWidgets('loads the document and its chat (${dark ? 'dark' : 'light'})', (tester) async {
      final h = _Harness();
      h.client
        ..record = _record()
        ..chats = [
          {'role': 'user', 'message': 'Write a privacy policy'},
          {'role': 'ai', 'message': jsonEncode({'type': 'page_edit', 'summary': 'Added a GDPR section.'})},
          {'role': 'ai', 'message': jsonEncode({'type': 'page_request', 'questions': ['Which country?']})},
        ];
      await h.pump(tester, dark: dark);
      expect(find.text('Legal AI Assistant'), findsOneWidget);
      expect(_text('Write a privacy policy'), findsOneWidget);
      expect(_text('Added a GDPR section.'), findsOneWidget);
      expect(find.text('Preview updated on the right'), findsOneWidget);
      expect(find.text("Reply with your answers — I'll update the document right away!"), findsOneWidget);
      expect(find.text('DOCUMENT'), findsOneWidget);
      expect(h.drawn.html, contains('We keep your data safe.'));
      expect(h.drawn.html, contains('<title>Privacy Policy</title>'));
      expect(find.text('Loading preview'), findsNothing, reason: 'the cover lifts after 1.5 s');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a missing page says so', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    expect(find.text('Failed to load legal page'), findsOneWidget);
    expect(find.text('Legal page not found'), findsOneWidget);
    expect(find.text('Back to Legal Pages'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no document yet: the greeting and the empty preview', (tester) async {
    final h = _Harness();
    h.client.record = _record(html: '');
    await h.pump(tester);
    expect(_text("I'm your legal document assistant"), findsOneWidget);
    expect(find.text('No content yet'), findsOneWidget);
    expect(find.text('Action'), findsNothing);
    expect(find.text('Edit Mode'), findsNothing);
  });

  testWidgets('a message updates the document', (tester) async {
    final h = _Harness();
    h.client
      ..record = _record()
      ..onPost = (path, body) => {
            'status': true,
            'reply': {
              'type': 'page_edit',
              'summary': 'Shorter now.',
              'data': {'htmlcode': '<h1>New</h1>', 'customCss': '.n{}'},
            },
          };
    await h.pump(tester);
    await _send(tester, 'Make it shorter');
    final (path, body) = h.client.posts.single;
    expect(path, '/projects/337/ai-legalpage-chat');
    expect(body['message'], 'Make it shorter');
    expect(body['legal_slug'], 'privacy-1');
    expect(body['pagename'], 'privacy-policy');
    expect(body['save_chat'], 'yes');
    expect(body['model'], isNotEmpty);
    expect(_text('Make it shorter'), findsOneWidget);
    expect(_text('Document updated!'), findsOneWidget);
    expect(_text('Shorter now.'), findsOneWidget);
    expect(h.drawn.html, contains('<h1>New</h1>'));
    expect(h.drawn.html, contains('.n{}'));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed message and an out of tokens one', (tester) async {
    final h = _Harness();
    h.client
      ..record = _record()
      ..onPost = (_, _) => throw const ApiException('Server error', statusCode: 500, body: {'message': 'Model is down'});
    await h.pump(tester);
    await _send(tester, 'One');
    expect(_text('Model is down'), findsOneWidget);
    expect(_text('Please try again.'), findsOneWidget);

    h.client.onPost = (_, _) => throw const ApiException('Failed to process AI request',
        statusCode: 403,
        body: {'message': 'Failed to process AI request', 'error': 'You have run out of AI tokens.', 'remaining': 3});
    await _send(tester, 'Two');
    expect(find.text('OUT OF AI TOKENS'), findsOneWidget);
    expect(_text('You have run out of AI tokens.'), findsOneWidget);
    expect(find.text('Remaining tokens: 3'), findsOneWidget);
    expect(find.text('Buy more Token'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a staged prompt creates the page and sends itself once', (tester) async {
    final h = _Harness();
    h.client
      ..record = _record(html: '')
      ..onPost = (path, body) => path == '/legal-pages/ai-store'
          ? {
              'legalpage': {'id': 10, 'slug': 'privacy-2', 'project_id': 400, 'name': 'Privacy', 'type': 'privacy-policy'},
            }
          : {
              'status': true,
              'reply': {'type': 'page_create', 'page': 'privacy', 'data': {'htmlcode': '<h1>Made</h1>'}},
            };
    await h.pump(tester, prompt: 'A policy for my bakery');
    await _settle(tester);
    expect(h.client.posts.map((p) => p.$1), ['/legal-pages/ai-store', '/projects/400/ai-legalpage-chat']);
    expect(h.client.posts.first.$2, {'pagename': 'privacy-policy', 'description': 'Privacy Policy'});
    expect(h.client.posts.last.$2['message'], 'A policy for my bakery');
    expect(h.client.posts.last.$2['legal_slug'], 'privacy-2');
    expect(_text('A policy for my bakery'), findsOneWidget);
    expect(_text('privacy created successfully!'), findsOneWidget);
    expect(h.drawn.html, contains('<h1>Made</h1>'));
  });

  testWidgets('from a template: one success message, saved to the project', (tester) async {
    final h = _Harness();
    h.client
      ..record = _record()
      ..onPost = (_, _) => {'status': true};
    await h.pump(tester, fromTemplate: true);
    final (path, body) = h.client.posts.single;
    expect(path, '/projects/save-template-custom-message');
    expect(body['project_id'], 337);
    expect(body['message'], contains('Privacy Policy'));
    expect(find.text('Preview updated on the right'), findsOneWidget);
  });

  group('edit mode', () {
    Future<_Harness> editing(WidgetTester tester, {bool dark = false}) async {
      final h = _Harness();
      h.client.record = _record();
      await h.pump(tester, dark: dark);
      await tester.tap(find.bySemanticsLabel('Edit Mode').last);
      await _settle(tester);
      return h;
    }

    testWidgets('the toolbar works on the selected element', (tester) async {
      final h = await editing(tester, dark: true);
      expect(h.drawn.editMode, isTrue);
      expect(find.text('Double-click any text to edit it directly. A formatting toolbar will appear.'), findsOneWidget);
      h.bridge.onSelect!(const LegalSelection(id: 'legal-el-1', rect: Rect.fromLTWH(100, 400, 300, 40), fontSize: 18, fontFamily: 'Arial'));
      await _settle(tester, 2);
      expect(find.text('Arial'), findsOneWidget);
      await tester.tap(find.byTooltip('Bold'));
      await tester.tap(find.byTooltip('Increase Font Size'));
      await tester.pump();
      await tester.tap(find.byTooltip('Text Color'));
      await _settle(tester, 2);
      await tester.tap(find.byTooltip('#dc2626'));
      await _settle(tester, 2);
      await tester.ensureVisible(find.byTooltip('Insert Element'));
      await tester.tap(find.byTooltip('Insert Element'));
      await _settle(tester, 2);
      await tester.tap(find.text('Heading'));
      await _settle(tester, 2);
      await tester.ensureVisible(find.byTooltip('Link'));
      await tester.tap(find.byTooltip('Link'));
      await _settle(tester, 3);
      await tester.enterText(find.byType(TextField).last, 'https://a.example');
      await tester.tap(find.text('OK'));
      await _settle(tester, 3);
      expect(h.editor.calls, ['bold', 'size:19', 'color:#dc2626', 'insert:heading', 'link:https://a.example']);

      await tester.ensureVisible(find.byTooltip('Insert Element'));
      await tester.tap(find.byTooltip('Insert Element'));
      await _settle(tester, 2);
      await tester.tap(find.text('Image'));
      await _settle(tester, 3);
      expect(h.editor.calls.last, 'media:legal-el-1:https://cdn.example/a.png:false');
      expect(find.byType(LegalEditToolbar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('saves and confirms against the stored record', (tester) async {
      final h = await editing(tester);
      await tester.ensureVisible(find.text('Save Changes'));
      await tester.tap(find.text('Save Changes'));
      await _settle(tester, 2);
      expect(h.editor.calls, isEmpty, reason: 'nothing to save yet');

      h.client.onPost = (path, body) {
        h.client.record = _record(html: (jsonDecode(body['pageData'] as String) as List).single['htmlcode'] as String);
        return {'success': 'Legal term pages updated successfully!'};
      };
      h.bridge.onDirty!();
      await tester.pump();
      await tester.tap(find.text('Save Changes'));
      await _settle(tester, 5);
      final (path, body) = h.client.posts.single;
      expect(path, '/legal-pages/update-page');
      expect(body['slug'], 'privacy-1');
      expect((jsonDecode(body['pageData'] as String) as List).single, {
        'pageName': 'Privacy Policy',
        'htmlcode': '<h1>Privacy</h1><p>Edited text.</p>',
        'customCss': '.x{color:red}',
        'customJs': 'var a = 1;',
      });
      expect(h.editor.calls, ['serialize:var a = 1;']);
      expect(find.text('Changes saved.'), findsOneWidget);
      expect(h.drawn.html, contains('Edited text.'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a save the server drops is reported and stays pending', (tester) async {
      final h = await editing(tester);
      h.client.onPost = (_, _) => {'success': 'Legal term pages updated successfully!'};
      h.bridge.onDirty!();
      await tester.pump();
      await tester.ensureVisible(find.text('Save Changes'));
      await tester.tap(find.text('Save Changes'));
      await _settle(tester, 5);
      expect(find.textContaining('The server accepted the save but never stored it.'), findsOneWidget);
      expect(h.drawn.html, contains('We keep your data safe.'));
      await tester.tap(find.text('Save Changes'));
      await _settle(tester, 5);
      expect(h.client.posts, hasLength(2), reason: 'still unsaved, so it can be tried again');
    });
  });

  testWidgets('preview size and the Action menu: copy, download, code', (tester) async {
    final h = _Harness();
    h.client.record = _record();
    await h.pump(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.tap(find.byTooltip('Choose the preview size'));
    await _settle(tester, 2);
    await tester.tap(find.text('Mobile'));
    await _settle(tester, 5);
    expect(tester.getSize(find.ancestor(of: find.text('DOCUMENT'), matching: find.byType(ColoredBox)).first).width,
        lessThanOrEqualTo(375));

    await tester.tap(find.text('Action'));
    await _settle(tester, 2);
    expect(find.text('Community and Support'), findsOneWidget);
    await tester.tap(find.text('Copy code'));
    await _settle(tester, 2);
    expect(copied, startsWith('<!DOCTYPE html>'));
    expect(find.text('Copied!'), findsOneWidget);
    await tester.tap(find.text('Download code'));
    await _settle(tester, 2);
    expect(h.saved.single.$1, 'privacy-1.html');
    expect(utf8.decode(h.saved.single.$2), copied);

    await tester.tap(find.text('Action'));
    await _settle(tester, 2);
    await tester.tap(find.text('Show code'));
    await _settle(tester, 2);
    expect(find.text('DOCUMENT'), findsNothing);
    expect(find.text('Edit Mode'), findsNothing);
    expect(find.textContaining('<p>We keep your data safe.</p>'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('Page Settings: every section, and a theme fills the chat (${dark ? 'dark' : 'light'})', (tester) async {
      final h = _Harness();
      h.client.record = _record();
      await h.pump(tester, dark: dark);
      await tester.tap(find.text('Page Settings'));
      await _settle(tester, 5);
      expect(find.text('Colour Theme'), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final (label, shows) in [
        ('Integrations', 'CONNECTED SERVICES'),
        ('Version History', 'No earlier versions yet'),
        ('Activity Logs', 'Page updated'),
        ('Analytics', 'Analytics'),
      ]) {
        await tester.tap(find.text(label).first);
        await _settle(tester, 5);
        expect(find.textContaining(shows), findsWidgets);
        expect(tester.takeException(), isNull, reason: label);
      }
      expect(h.activity.projectId, 337);
      await tester.tap(find.byTooltip('Close settings'));
      await _settle(tester, 5);
      expect(find.text('Activity Logs'), findsNothing);

      await tester.tap(find.text('Page Settings'));
      await _settle(tester, 5);
      await tester.tap(find.bySemanticsLabel(RegExp('Use the Ocean Blue theme')));
      await _settle(tester, 2);
      await tester.tap(find.text('OK'));
      await _settle(tester, 2);
      await tester.tap(find.text('Send to chat'));
      await _settle(tester, 5);
      expect(find.text('Colour Theme'), findsNothing, reason: 'the drawer closes');
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, startsWith('Apply this color theme'));
      expect(h.client.posts, isEmpty, reason: 'never sent by itself');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('leaving while the document is being written asks first', (tester) async {
    final h = _Harness();
    final answer = Completer<Map<String, dynamic>>();
    h.client
      ..record = _record()
      ..onPost = (_, _) => answer.future;
    await h.pump(tester, prompt: 'A policy for my bakery');
    expect(find.text('Generating Document'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await _settle(tester, 3);
    expect(find.text('Leave this page?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await _settle(tester, 3);
    expect(find.text('Legal AI Assistant'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await _settle(tester, 3);
    await tester.tap(find.text('Leave'));
    await _settle(tester, 5);
    expect(find.text('HOME'), findsOneWidget);
    // The answer arriving after the screen is gone does no harm.
    answer.complete({'legalpage': {'slug': 'x', 'project_id': 1}});
    await _settle(tester, 5);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restoring a version goes to the legal route and reloads the document', (tester) async {
    final h = _Harness();
    h.client
      ..record = _record()
      ..versions = [
        {'id': 55, 'version': 2, 'created_at': '2026-11-02 10:00:00'},
      ];
    h.client.onPost = (path, _) {
      h.client.record = _record(html: '<p>The old text.</p>');
      return {'status': true, 'message': 'Version restored.'};
    };
    await h.pump(tester);
    await tester.tap(find.text('Page Settings'));
    await _settle(tester, 5);
    await tester.tap(find.text('Version History'));
    await _settle(tester, 3);
    expect(find.text('Version 2'), findsOneWidget);
    expect(find.text('1 saved version'), findsOneWidget);
    await tester.tap(find.text('Restore'));
    await _settle(tester, 8);
    expect(h.client.posts.single.$1, '/projects-version-history/337/pages/legal/9/versions/55/restore');
    expect(h.drawn.html, contains('The old text.'));
    expect(find.text('Version restored.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick commands fill the box, the chat collapses, Back leaves', (tester) async {
    final h = _Harness();
    h.client.record = _record();
    await h.pump(tester);
    await tester.tap(find.text('Visual Edit'));
    await _settle(tester, 2);
    await tester.tap(find.text('/add section'));
    await _settle(tester, 2);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, startsWith('Please add a new section'));
    expect(h.client.posts, isEmpty);

    await tester.tap(find.byTooltip('Hide chat panel'));
    await _settle(tester, 5);
    expect(find.text('Legal AI Assistant'), findsNothing);
    await tester.tap(find.byTooltip('Show chat panel'));
    await _settle(tester, 5);
    await tester.tap(find.byTooltip('Back'));
    await _settle(tester, 5);
    expect(find.text('HOME'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
