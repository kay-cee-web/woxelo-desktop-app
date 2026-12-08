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
import 'package:woxelo_desktop/features/legal_builder/legal_builder_api.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_edit_toolbar.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_page_builder_screen.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_preview.dart';

/// The legal page builder's in-page editing in the real WebView2, on a made-up
/// document and a fake API: nothing reaches the network or an account.
///
///   flutter test integration_test/legal_editing_test.dart -d windows
class _FakeClient implements ApiClient {
  final posts = <(String, Map)>[];
  String html = '<h1>Privacy</h1><p>We keep your data safe.</p>';

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, String? fallback}) async {
    if (!path.startsWith('/projects/legal_page/')) throw const ApiException('Not found', statusCode: 404);
    return {
      'status': true,
      'project': {
        'id': 337,
        'type': 'legal_page',
        'name': 'Privacy',
        'item': {
          'id': 9,
          'project_id': 337,
          'name': 'Privacy Policy',
          'type': 'privacy-policy',
          'slug': 'privacy-1',
          'htmlcode': html,
          'customCss': '',
          'customJs': '',
        },
        'chats': <Object>[],
      },
    };
  }

  @override
  Future<dynamic> post(String path, {Object? body, String? fallback}) async {
    final map = body! as Map;
    posts.add((path, map));
    html = ((jsonDecode(map['pageData'] as String) as List).single as Map)['htmlcode'] as String;
    return {'success': 'Legal term pages updated successfully!'};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw const ApiException('Not faked');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('double-click, format, save', (tester) async {
    Future<void> settle([int seconds = 2]) async {
      for (var i = 0; i < seconds * 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }
    }

    SharedPreferences.setMockInitialValues({});
    final client = _FakeClient();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(await SharedPreferences.getInstance()),
        legalBuilderApiProvider.overrideWithValue(LegalBuilderApi(client)),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const LegalPageBuilderScreen(slug: 'privacy-1', type: 'legal_page'),
      ),
    ));
    await settle(5);
    expect(find.byType(LegalWebPreview), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Edit Mode').last);
    await settle(3);

    // Real double-clicks down the page until one lands on the heading.
    final box = tester.getRect(find.byType(LegalWebPreview));
    final editor = tester.state(find.byType(LegalWebPreview)) as LegalPreviewEditor;
    for (var y = 20.0; y < 260 && find.byType(LegalEditToolbar).evaluate().isEmpty; y += 24) {
      final at = box.topLeft + Offset(box.width * .3, y);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: at);
      await mouse.moveTo(at);
      for (var i = 0; i < 2; i++) {
        await mouse.down(at);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await mouse.up();
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
      await mouse.removePointer();
      await settle(1);
    }
    expect(find.byType(LegalEditToolbar), findsOneWidget, reason: 'a double-click in the page selects the text');

    await editor.modify('bold');
    await settle(1);
    final body = await editor.serialize('');
    // ignore: avoid_print
    print('LEGAL page body: $body');
    expect(body, contains('We keep your data safe.'));
    expect(body, contains('bold'));
    // data-editable and data-id stay, as the web stores them.
    for (final leak in ['contenteditable', 'data-weviy', 'outline']) {
      expect(body, isNot(contains(leak)), reason: 'the editor must not leak into what is saved');
    }

    await tester.tap(find.text('Save Changes'));
    await settle(3);
    expect(client.posts.single.$1, '/legal-pages/update-page');
    expect(client.html, contains('bold'));

    // Close the page first: a late focus event from it would reach a harness
    // that is already shut down.
    await tester.pumpWidget(const SizedBox());
    await settle();
  });
}
