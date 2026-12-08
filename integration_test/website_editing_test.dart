import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_edit_toolbar.dart';
import 'package:woxelo_desktop/features/website_builder/website_builder_api.dart';
import 'package:woxelo_desktop/features/website_builder/website_builder_screen.dart';
import 'package:woxelo_desktop/features/website_builder/website_builder_session.dart';
import 'package:woxelo_desktop/features/website_builder/website_preview.dart';

/// The website builder's in-page editing in the real WebView2, on a made-up
/// site and a fake API: nothing reaches an account.
///
/// The pages are whole documents, which the renderer adds no links to, so they
/// load offline. Once saved, the index is a fragment like every stored page and
/// its preview asks for the usual public stylesheets; the test needs none.
///
///   flutter test integration_test/website_editing_test.dart -d windows
class _FakeClient implements ApiClient {
  final posts = <(String, Map)>[];

  static String _document(String body) => '<!DOCTYPE html><html><head><title>t</title></head><body>$body</body></html>';

  final pages = {
    'index': _document('<h1>Welcome to Nexora</h1><p>We build things.</p>'
        '<a href="/about" style="display:block;height:80px">About us</a>'),
    // Over 2 MB, more than WebView2 takes as a string.
    'about': _document('<h1>About page</h1><!--${'x' * 2500000}-->'),
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, String? fallback}) async {
    if (!path.startsWith('/projects/website/')) throw const ApiException('Not found', statusCode: 404);
    final wanted = query?['pagename'];
    return {
      'status': true,
      'project': {
        'id': 337,
        'type': 'website',
        'name': 'Nexora',
        'chats': <Object>[],
        'item': {
          'id': 9,
          'name': 'Nexora',
          'slug': 'nexora-1',
          'status': 0,
          'pages': [
            for (final (i, e) in pages.entries.indexed)
              if (wanted == null)
                {'id': i + 1, 'pagename': e.key}
              else if (wanted == e.key)
                {'id': i + 1, 'pagename': e.key, 'htmlcode': e.value, 'customCss': 'h1{margin:8px}', 'customJs': ''},
          ],
        },
      },
    };
  }

  @override
  Future<dynamic> post(String path, {Object? body, String? fallback}) async {
    final map = body! as Map;
    posts.add((path, map));
    final page = (jsonDecode(map['pagesHtml'] as String) as List).single as Map;
    pages[page['pageName'] as String] = page['htmlcode'] as String;
    return {'status': true, 'message': 'Saved'};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw const ApiException('Not faked');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('double-click, format, save, follow a link to a page over 2 MB', (tester) async {
    Future<void> settle([int seconds = 2]) async {
      for (var i = 0; i < seconds * 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }
    }

    WebsiteBuilderSession.identifySite = false;
    SharedPreferences.setMockInitialValues({});
    final client = _FakeClient();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(await SharedPreferences.getInstance()),
        apiClientProvider.overrideWithValue(client),
        websiteBuilderApiProvider.overrideWithValue(
            WebsiteBuilderApi(client, aiPost: (_, _) async => throw const ApiException('Not faked'))),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const WebsiteBuilderScreen(slug: 'nexora-1', type: 'website'),
      ),
    ));
    await settle(6);
    final view = find.byType(WebsiteWebPreview);
    expect(view, findsOneWidget);
    expect(client.posts, isEmpty, reason: 'opening writes nothing');

    WebsiteWebPreview widget() => tester.widget<WebsiteWebPreview>(view);
    final editor = tester.state(view) as WebsitePreviewEditor;

    Future<void> clickAt(Offset at, int times) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: at);
      await mouse.moveTo(at);
      for (var i = 0; i < times; i++) {
        await mouse.down(at);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await mouse.up();
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
      await mouse.removePointer();
      await settle(1);
    }

    await tester.tap(find.bySemanticsLabel('Edit Mode switch').last);
    await settle(5);
    expect(widget().request.editMode, isTrue);

    // Real double-clicks down the page until one lands on the heading.
    final box = tester.getRect(view);
    for (var y = 20.0; y < 260 && find.byType(LegalEditToolbar).evaluate().isEmpty; y += 24) {
      await clickAt(box.topLeft + Offset(60, y), 2);
    }
    expect(find.byType(LegalEditToolbar), findsOneWidget, reason: 'a double-click in the page selects the text');
    await settle(17);
    expect(client.posts, isEmpty, reason: 'selecting is not an edit: an autosave tick has passed');

    await editor.modify('bold');
    await settle(1);
    final body = await editor.serialize(widget().request.revision);
    // ignore: avoid_print
    print('WEBSITE page body: $body');
    expect(body, contains('We build things.'));
    expect(body, contains('bold'));
    for (final leak in ['contenteditable', 'data-weviy', 'outline', '<base', '<script', '<style', 'data-source']) {
      expect(body, isNot(contains(leak)), reason: 'nothing of the builder may be saved');
    }
    expect(await editor.serialize(widget().request.revision - 1), isNull, reason: 'another draw is never read');

    // Another preview size keeps the page, with the edit still in it.
    for (final size in ['Tablet', 'Desktop']) {
      await tester.tap(find.byTooltip('Choose preview size'));
      await settle(1);
      await tester.tap(find.text(size));
      await settle(2);
      expect(tester.state(view), same(editor));
      expect(await editor.serialize(widget().request.revision), contains('bold'));
    }

    await tester.tap(find.text('Save Changes'));
    await settle(4);
    expect(client.posts, isNotEmpty);
    expect(client.posts.last.$1, '/websites/update-ai-website');
    expect(client.pages['index'], contains('bold'));
    expect(widget().request.editMode, isFalse);
    final saves = client.posts.length;

    // A click on the link shows that page in the same preview.
    final after = tester.getRect(view);
    for (var y = 60.0; y < 320 && widget().request.pagename == 'index'; y += 20) {
      await clickAt(after.topLeft + Offset(30, y), 1);
    }
    await settle(5);
    expect(widget().request.pagename, 'about');
    await tester.tap(find.bySemanticsLabel('Edit Mode switch').last);
    await settle(6);
    expect(await editor.serialize(widget().request.revision), contains('About page'), reason: 'too big for a string');
    expect(client.posts, hasLength(saves));

    // Close the page first: a late focus event from it would reach a harness
    // that is already shut down.
    await tester.pumpWidget(const SizedBox());
    await settle(2);
  });
}
