import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/legal/legal_document_screen.dart';
import 'package:woxelo_desktop/features/shell/nav_registry.dart';

class _FakeApi implements LegalDocumentApi {
  _FakeApi(this.answer);

  Future<LegalDocument?> Function(String slug) answer;
  int calls = 0;

  @override
  Future<LegalDocument?> fetch(String slug) {
    calls++;
    return answer(slug);
  }
}

const _doc = LegalDocument(
  slug: 'privacy',
  title: 'Privacy Policy',
  htmlContent: '<style>h2{color:red}</style><h2>1. What we collect</h2><p>We collect <strong>your email</strong>.</p>'
      '<ul><li>Account data</li><li>Usage data</li></ul>',
);

Future<GoRouter> _pump(WidgetTester tester, _FakeApi api, {String slug = 'privacy'}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(initialLocation: '/', routes: [
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('HOME'))),
    GoRoute(path: '/legal/:slug', builder: (_, s) => LegalDocumentScreen(slug: s.pathParameters['slug']!)),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [legalDocumentApiProvider.overrideWithValue(api)],
    child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  ));
  router.push('/legal/$slug');
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return router;
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('flatten, markdown and routing rules', () {
    final d = LegalDocument.fromJson({
      'status': true,
      'project': {
        'name': 'Proj',
        'item': {'slug': 's', 'type': 'dpa', 'htmlcode': '<p>x</p>', 'content': 'old'},
      },
    }, 'fallback')!;
    expect(d.title, 'Proj', reason: 'title falls back to the project name');
    expect(d.htmlContent, '<p>x</p>', reason: 'htmlcode wins over content');
    expect(LegalDocument.fromJson({'status': false, 'project': {}}, 's'), isNull);
    expect(LegalDocument.fromJson({'status': true}, 's'), isNull);
    expect(LegalDocument.fromJson({'status': true, 'project': {'item': {}}}, 'given')!.slug, 'given');
    final md = legalDocumentMarkdown(_doc.htmlContent);
    expect(md, isNot(contains('color:red')), reason: 'styles are dropped');
    expect(md, contains('## 1. What we collect'));
    expect(md, contains('**your email**'));
    expect(isStandalone('/legal/privacy'), isTrue);
    expect(isStandalone('/legal/'), isFalse);
    expect(isStandalone('/legal/a/b'), isFalse);
    expect(isStandalone('/community-and-support'), isTrue);
    expect(isStandalone('/help-center'), isTrue);
    expect(isStandalone('/help-center/post/5'), isTrue);
    expect(isStandalone('/documentation/website/templates'), isTrue);
    expect(isStandalone('/documentation'), isTrue);
    expect(isStandalone('/help-centerx'), isFalse);
  });

  testWidgets('renders the document; Back returns', (tester) async {
    final router = await _pump(tester, _FakeApi((_) async => _doc));
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.textContaining('What we collect', findRichText: true), findsOneWidget);
    expect(find.textContaining('Usage data', findRichText: true), findsOneWidget);
    expect(find.text('Open in browser'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.pump();
    expect(router.state.uri.path, '/');
  });

  testWidgets('missing, empty and failed with retry', (tester) async {
    await _pump(tester, _FakeApi((_) async => null));
    expect(find.text('Document not found'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await _pump(tester, _FakeApi((_) async => const LegalDocument(slug: 'x', title: 'Empty')));
    expect(find.text('Nothing here yet'), findsOneWidget);
    expect(find.text('Open in browser'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    var fail = true;
    final api = _FakeApi((_) async {
      if (fail) throw const ApiException('down', statusCode: 500);
      return _doc;
    });
    await _pump(tester, api);
    expect(find.text("Couldn't load this document"), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Try again'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(api.calls, 2);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
