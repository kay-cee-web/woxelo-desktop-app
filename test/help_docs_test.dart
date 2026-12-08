import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/support/community_support_screen.dart';
import 'package:woxelo_desktop/features/support/docs_content.dart';
import 'package:woxelo_desktop/features/support/docs_screen.dart';
import 'package:woxelo_desktop/features/support/help_center_api.dart';
import 'package:woxelo_desktop/features/support/help_center_screen.dart';
import 'package:woxelo_desktop/features/support/help_center_widgets.dart';

String _ago(int days) => DateTime.now().subtract(Duration(days: days)).toIso8601String();

class _FakeHelp implements HelpCenterApi {
  _FakeHelp({this.failPosts = false, this.failCategories = false, this.failPost = false});

  final bool failPosts;
  final bool failCategories;
  final bool failPost;
  final fetchedIds = <String>[];

  static final posts = [
    HelpPost(
      id: '1',
      title: 'Connect a custom domain',
      description: '<h2>Before you start</h2><p>You need <strong>DNS access</strong>.</p>'
          '<ul><li>Open settings</li><li>Add a record</li></ul><p><a href="/documentation">Read the docs</a></p>',
      tags: '#domains, dns ,',
      categoryId: '12',
      updatedAt: _ago(61),
    ),
    HelpPost(id: '2', title: 'Publish your website', description: '<p>Press publish.</p>', categoryId: '12', updatedAt: _ago(10)),
    HelpPost(id: '3', title: 'Change your plan', description: '<p>Billing page.</p>', tags: 'billing', categoryId: '3', updatedAt: _ago(5)),
    HelpPost(id: '4', title: 'Lonely article', description: '<p>Orphan.</p>', categoryId: '99', updatedAt: _ago(1)),
  ];

  static const categories = [
    HelpCategory(id: '12', name: 'web', icon: 'fa-solid fa-globe'),
    HelpCategory(id: '3', name: 'Billing', description: 'Plans and invoices'),
    HelpCategory(id: '4', name: 'Empty area', updatedAt: '2026-01-01T00:00:00Z'),
  ];

  @override
  Future<List<HelpPost>> fetchPosts() async {
    if (failPosts) throw const ApiException('Help center is down');
    return posts;
  }

  @override
  Future<HelpPost> fetchPostById(String id) async {
    fetchedIds.add(id);
    if (failPost) throw const ApiException('Post not found');
    return posts.firstWhere((p) => p.id == id);
  }

  @override
  Future<List<HelpCategory>> fetchCategories() async {
    if (failCategories) throw const ApiException('nope');
    return categories;
  }
}

Future<void> _pump(WidgetTester tester, String location,
    {required bool dark, HelpCenterApi? help, Size size = const Size(1360, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Widget docs(GoRouterState s) => DocumentationScreen(slug: DocumentationScreen.slugFromPath(s.uri.path));
  final router = GoRouter(initialLocation: location, routes: [
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('HOME'))),
    GoRoute(path: '/help-center', builder: (_, s) => HelpCenterScreen(query: s.uri.queryParameters['q'])),
    GoRoute(path: '/help-center/category/:id', builder: (_, s) => HelpCenterCategoryScreen(id: s.pathParameters['id']!)),
    GoRoute(path: '/help-center/post/:id', builder: (_, s) => HelpCenterPostScreen(id: s.pathParameters['id']!)),
    GoRoute(path: '/community-and-support', builder: (_, _) => const CommunitySupportScreen()),
    GoRoute(path: '/documentation', builder: (_, s) => docs(s), routes: [
      GoRoute(path: ':a', builder: (_, s) => docs(s)),
      GoRoute(path: ':a/:b', builder: (_, s) => docs(s)),
      GoRoute(path: ':a/:b/:c', builder: (_, s) => docs(s)),
    ]),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [helpCenterApiProvider.overrideWithValue(help ?? _FakeHelp())],
    child: MaterialApp.router(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      routerConfig: router,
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

Future<void> _push(WidgetTester tester, String path) async {
  GoRouter.of(tester.element(find.text('HOME'))).push(path);
  await _wait(tester);
}

Future<void> _done(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  group('help center data', () {
    test('months ago, labels, tags, icons', () {
      final now = DateTime(2026, 12, 1);
      expect(helpMonthsAgo('', now: now), '');
      expect(helpMonthsAgo('garbage', now: now), '');
      expect(helpMonthsAgo('2026-09-01T00:00:00', now: now), '3.0 months ago');
      expect(helpCategoryLabel(null), 'Category');
      expect(helpCategoryLabel(const HelpCategory(id: '7', name: 'aicg')), 'AI Content Generator');
      expect(helpCategoryLabel(const HelpCategory(id: '5', name: 'Domains')), 'Domains');
      expect(_FakeHelp.posts.first.tagList, ['domains', 'dns']);
      expect(_FakeHelp.posts.first.matches('DNS'), isTrue);
      expect(_FakeHelp.posts.first.matches('nothing'), isFalse);
      expect(helpCategoryIcon('fa-solid fa-mobile-screen'), LucideIcons.smartphone);
      expect(helpCategoryIcon('fa-solid fa-unknown-thing'), isNull);
      final md = helpArticleMarkdown('<p>&nbsp;</p><h2>Title</h2><p>Hi <strong>there</strong></p>');
      expect(md, contains('## Title'));
      expect(md, contains('**there**'));
    });

    test('merge: named list, orphans, derived fallback', () {
      final posts = _FakeHelp.posts;
      final merged = mergeHelpCenterCategories(posts, _FakeHelp.categories);
      expect(merged.map((c) => c.id), ['12', '3', '4', '99']);
      expect(merged.first.posts.map((p) => p.id), ['1', '2']);
      expect(merged.first.latestUpdatedAt, isNotEmpty);
      // An empty category keeps its own updated_at.
      expect(merged[2].latestUpdatedAt, '2026-01-01T00:00:00Z');
      expect(merged.last.name, 'Category 99');

      final derived = mergeHelpCenterCategories(posts, const []);
      expect(derived.map((c) => c.id), ['12', '3', '99']);
      expect(derived.first.name, 'Category 12');
    });

    test('loadHelpCenter survives a failed category call', () async {
      final r = await loadHelpCenter(_FakeHelp(failCategories: true));
      expect(r.posts, hasLength(4));
      expect(r.categories.map((c) => c.name), ['Category 12', 'Category 3', 'Category 99']);
      expect(() => loadHelpCenter(_FakeHelp(failPosts: true)), throwsA(isA<ApiException>()));
    });
  });

  group('docs data', () {
    test('nav covers every article, in order', () {
      expect(docArticles, hasLength(19));
      final navSlugs = [for (final s in docSections) ...s.flat.map((e) => e.slug)];
      expect(navSlugs.toSet(), docArticles.map((a) => a.slug).toSet());
      expect(firstDocArticle.slug, 'getting-started/welcome-to-woxelo');
      expect(docSections.map((s) => s.label), ['Documentation', 'Account & Billing']);
      expect(docSections[1].href, '/documentation/account/plans-and-limits');
    });

    test('adjacent crosses groups but not sections', () {
      final a = docAdjacent('getting-started/dashboard-tour');
      expect(a.previous?.slug, 'getting-started/choosing-a-builder');
      expect(a.next?.slug, 'website/ai-website-generator');
      expect(docAdjacent('getting-started/welcome-to-woxelo').previous, isNull);
      expect(docAdjacent('content/growth-tools').next, isNull);
      expect(docAdjacent('account/plans-and-limits').previous, isNull);
      expect(docAdjacent('nope').next, isNull);
      expect(docSectionForSlug('account/reselling').key, 'account');
      expect(docSectionForSlug('nope').key, 'guides');
    });

    test('inline, headings, search, slug parsing', () {
      final parts = parseDocInline('A **b** and `c` then [d](/x) end');
      expect(parts.map((p) => p.runtimeType.toString()), ['DocPlain', 'DocBold', 'DocPlain', 'DocCode', 'DocPlain', 'DocLink', 'DocPlain']);
      expect((parts[5] as DocLink).href, '/x');
      expect(docPlainText('**Bold** `x` [y](/z)'), 'Bold x y');
      expect(slugifyDocHeading('Publishing & **domains**!'), 'publishing-domains');
      final headings = collectDocHeadings(getDocArticle('getting-started/welcome-to-woxelo')!.blocks);
      expect(headings.first.text, 'The four builders');
      expect(headings.first.level, 2);

      expect(searchDocs('  '), isEmpty);
      final domain = searchDocs('domain');
      expect(domain, isNotEmpty);
      expect(domain.first.title.toLowerCase(), contains('domain'));
      expect(searchDocs('zzqqxx'), isEmpty);
      expect(searchDocs('reselling').first.sectionLabel, 'Account & Billing');

      expect(DocumentationScreen.slugFromPath('/documentation'), isEmpty);
      expect(DocumentationScreen.slugFromPath('/documentation/website/templates'), ['website', 'templates']);
    });
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('help center: categories, search, post, related, back ($mode)', (tester) async {
      final api = _FakeHelp();
      await _pump(tester, '/', dark: dark, help: api);
      await _push(tester, '/help-center');
      expect(find.text('Good day. How can we help?'), findsOneWidget);
      expect(find.text('Browse by area'), findsOneWidget);
      // Named, overridden (12 → Websites), empty and orphan categories.
      expect(find.text('Websites'), findsOneWidget);
      expect(find.text('Billing'), findsOneWidget);
      expect(find.text('Plans and invoices'), findsOneWidget);
      expect(find.text('Empty area'), findsOneWidget);
      expect(find.text('Category 99'), findsOneWidget);
      expect(find.textContaining('2 articles · last update'), findsOneWidget);
      expect(find.textContaining('0 articles'), findsOneWidget);
      expect(find.byIcon(LucideIcons.globe), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Search across every category.
      await tester.enterText(find.byType(TextField), 'publish');
      await _wait(tester);
      expect(find.text('1 result for “publish”'), findsOneWidget);
      expect(find.text('Browse by area'), findsNothing);
      await tester.enterText(find.byType(TextField), 'dns');
      await _wait(tester);
      expect(find.text('1 result for “dns”'), findsOneWidget);
      await _tap(tester, find.text('Connect a custom domain'));

      // The article.
      expect(api.fetchedIds, ['1']);
      expect(find.text('Connect a custom domain'), findsOneWidget);
      expect(find.textContaining('Last updated'), findsOneWidget);
      expect(find.text('domains'), findsOneWidget);
      expect(find.text('#dns'), findsOneWidget);
      expect(find.text('TAGS'), findsOneWidget);
      expect(find.textContaining('Before you start', findRichText: true), findsOneWidget);
      expect(find.textContaining('DNS access', findRichText: true), findsOneWidget);
      expect(find.textContaining('Add a record', findRichText: true), findsOneWidget);
      expect(find.text('Related articles'), findsOneWidget);
      expect(find.text('Publish your website'), findsOneWidget);
      expect(find.text('Change your plan'), findsNothing, reason: 'other category');
      expect(tester.takeException(), isNull);

      // Related → another article; Back returns to the first.
      await _tap(tester, find.text('Publish your website'));
      expect(api.fetchedIds, ['1', '2']);
      expect(find.textContaining('Press publish.', findRichText: true), findsOneWidget);
      expect(find.text('TAGS'), findsNothing);
      await _tap(tester, find.text('Back'));
      expect(find.textContaining('DNS access', findRichText: true), findsOneWidget);

      // "All articles" → the index; Back twice → the search, then home.
      await _tap(tester, find.text('All articles'));
      expect(find.text('Browse by area'), findsOneWidget);
      await _tap(tester, find.text('Back'));
      await _tap(tester, find.text('Back'));
      expect(find.text('1 result for “dns”'), findsOneWidget, reason: 'the index kept its search');
      await _tap(tester, find.text('Back'));
      expect(find.text('HOME'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('help center: ?q= seeds the search, empty results ($mode)', (tester) async {
      await _pump(tester, '/help-center?q=domain', dark: dark);
      expect(find.text('1 result for “domain”'), findsOneWidget);
      expect(find.text('Connect a custom domain'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'zzz');
      await _wait(tester);
      expect(find.text('0 results for “zzz”'), findsOneWidget);
      expect(find.text('No articles match that search yet.'), findsOneWidget);
      // No history: Back falls back to Community & Support.
      await _tap(tester, find.text('Back'));
      expect(find.text('Stuck on something? Curious how others built theirs?'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('help center: category page ($mode)', (tester) async {
      await _pump(tester, '/', dark: dark);
      await _push(tester, '/help-center');
      await _tap(tester, find.text('Websites'));
      expect(find.text('Websites'), findsNWidgets(2), reason: 'title and aside');
      expect(find.textContaining('2 articles'), findsOneWidget);
      expect(find.text(helpCategoryFallbackDescription), findsOneWidget);
      expect(find.text('Connect a custom domain'), findsOneWidget);
      expect(find.text('Publish your website'), findsOneWidget);
      expect(find.text('Change your plan'), findsNothing);
      expect(find.byIcon(LucideIcons.chevronRight), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      // Search stays in the category.
      await tester.enterText(find.byType(TextField), 'plan');
      await _wait(tester);
      expect(find.text('No articles match that search.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'publish');
      await _wait(tester);
      expect(find.text('Connect a custom domain'), findsNothing);
      await _tap(tester, find.text('Publish your website'));
      expect(find.textContaining('Press publish.', findRichText: true), findsOneWidget);
      await _tap(tester, find.text('Back'));

      // The pill goes to the index.
      await _tap(tester, find.text('Help Center'));
      expect(find.text('Browse by area'), findsOneWidget);
      await _done(tester);

      // A category with nothing in it, and its description.
      await _pump(tester, '/help-center/category/4', dark: dark);
      expect(find.text('No articles in this area yet.'), findsOneWidget);
      await _pump(tester, '/help-center/category/3', dark: dark);
      expect(find.text('Plans and invoices'), findsOneWidget);
      await _tap(tester, find.text('Back'));
      expect(find.text('Browse by area'), findsOneWidget, reason: 'falls back to the index');
      await _done(tester);
    });

    testWidgets('help center: errors ($mode)', (tester) async {
      await _pump(tester, '/help-center', dark: dark, help: _FakeHelp(failPosts: true));
      expect(find.text('Help center is down'), findsOneWidget);
      expect(find.text('No help areas published yet.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      await _pump(tester, '/help-center/post/9', dark: dark, help: _FakeHelp(failPost: true));
      expect(find.text('Post not found'), findsOneWidget);
      await _tap(tester, find.text('Back to Help Center'));
      expect(find.text('Good day. How can we help?'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('docs: home, sidebar, article, toc, pager, feedback ($mode)', (tester) async {
      await _pump(tester, '/documentation', dark: dark);
      expect(find.text('Everything Woxelo can build, and how to build it'), findsOneWidget);
      expect(find.text('Browse the guides'), findsOneWidget);
      expect(find.text('Not finding it here?'), findsOneWidget);
      expect(find.text('Getting started'), findsNWidgets(2), reason: 'sidebar and map');
      expect(find.text('Ctrl K'), findsOneWidget);
      expect(find.text('ON THIS PAGE'), findsNothing);
      expect(tester.takeException(), isNull);

      // Quick start button → the article.
      await _tap(tester, find.text('Quick start').first);
      expect(find.text('From an empty prompt box to a published site, in five steps.'), findsOneWidget);
      expect(find.text('DOCUMENTATION'), findsOneWidget, reason: 'section eyebrow');
      expect(tester.takeException(), isNull);

      // Sidebar → the welcome article: cards, TOC, pager.
      await _tap(tester, find.text('Welcome to Woxelo').first);
      expect(find.text('What Woxelo builds for you, and which builder to open first.'), findsOneWidget);
      expect(find.text('ON THIS PAGE'), findsOneWidget);
      expect(find.text('The four builders'), findsNWidgets(2), reason: 'heading and TOC');
      expect(find.text('NEXT'), findsOneWidget);
      expect(find.text('PREVIOUS'), findsNothing);
      await _tap(tester, find.text('Where to go next').last);
      expect(tester.takeException(), isNull);

      // Feedback: No offers a real person.
      await _tap(tester, find.text('No'));
      expect(find.textContaining('ask a real person', findRichText: true), findsOneWidget);

      // Next → Quick start, Previous → back.
      await _tap(tester, find.text('NEXT'));
      expect(find.text('From an empty prompt box to a published site, in five steps.'), findsOneWidget);
      expect(find.text('Was this page helpful?'), findsOneWidget, reason: 'feedback resets per article');
      await _tap(tester, find.text('PREVIOUS'));
      expect(find.text('What Woxelo builds for you, and which builder to open first.'), findsOneWidget);

      // A card link inside the copy.
      await _tap(tester, find.text('Mobile App'));
      expect(find.text(getDocArticle('mobile-app/ai-mobile-app-builder')!.description), findsOneWidget);

      // The second tab.
      await _tap(tester, find.text('Account & Billing'));
      expect(find.text(getDocArticle('account/plans-and-limits')!.title), findsWidgets);
      expect(find.text('Your account'), findsOneWidget);
      expect(find.text('ACCOUNT & BILLING'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Logo → docs home.
      await _tap(tester, find.byTooltip('Woxelo documentation home'));
      expect(find.text('Browse the guides'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('docs: deep slug, code copy, tables, 404, support links ($mode)', (tester) async {
      // Every article renders.
      for (final a in docArticles) {
        await _pump(tester, docPath(a.slug), dark: dark);
        expect(find.text(a.description), findsOneWidget, reason: a.slug);
        expect(tester.takeException(), isNull, reason: a.slug);
        await tester.pumpWidget(const SizedBox());
      }

      final withCode = docArticles.firstWhere((a) => a.blocks.any((b) => b.type == 'code'));
      await _pump(tester, docPath(withCode.slug), dark: dark);
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await _tap(tester, find.text('Copy').first);
      expect(copied, [withCode.blocks.firstWhere((b) => b.type == 'code').code]);
      expect(find.text('Copied'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Copied'), findsNothing);
      await tester.pumpWidget(const SizedBox());

      await _pump(tester, '/documentation/website/nope', dark: dark);
      expect(find.text('Page not found'), findsOneWidget);
      expect(find.text('This documentation page does not exist.'), findsOneWidget);
      await _tap(tester, find.text('Back to the documentation'));
      expect(find.text('Browse the guides'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      await _pump(tester, '/documentation/a/b/c', dark: dark);
      expect(find.text('Page not found'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      // Support / escape hatch → Community & Support; Open Woxelo → home.
      await _pump(tester, '/documentation', dark: dark);
      await _tap(tester, find.text('Community & support'));
      expect(find.text('Stuck on something? Curious how others built theirs?'), findsOneWidget);
      await _tap(tester, find.text('Back'));
      expect(find.text('Browse the guides'), findsOneWidget);
      await _tap(tester, find.text('Support'));
      expect(find.text('Stuck on something? Curious how others built theirs?'), findsOneWidget);
      await _tap(tester, find.text('Back'));
      await _tap(tester, find.text('Open Woxelo'));
      expect(find.text('HOME'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('docs: search palette by click and Ctrl K ($mode)', (tester) async {
      await _pump(tester, '/documentation', dark: dark);
      await _tap(tester, find.text('Search…'));
      expect(find.textContaining('Start typing'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'zzqqxx');
      await _wait(tester);
      expect(find.text('Nothing matched "zzqqxx". Try a shorter phrase.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'domain');
      await _wait(tester);
      final results = searchDocs('domain').take(8).toList();
      expect(find.byIcon(LucideIcons.cornerDownLeft), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Arrow down then Enter opens the second result.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _wait(tester);
      expect(find.text(results[1].description), findsOneWidget);
      expect(find.textContaining('Start typing'), findsNothing);

      // Ctrl K opens a fresh palette; Escape closes it.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await _wait(tester);
      expect(find.textContaining('Start typing'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.textContaining('Start typing'), findsNothing);

      // Clicking a result.
      await _tap(tester, find.text('Search…'));
      await tester.enterText(find.byType(TextField), 'reselling');
      await _wait(tester);
      await _tap(tester, find.text(searchDocs('reselling').first.title).last);
      expect(find.text('ACCOUNT & BILLING'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('docs: drawer below lg ($mode)', (tester) async {
      await _pump(tester, '/documentation/website/templates', dark: dark, size: const Size(900, 900));
      expect(find.text('ON THIS PAGE'), findsNothing);
      expect(find.text('Building a website'), findsNothing, reason: 'no sidebar below lg');
      await _tap(tester, find.byTooltip('Open the documentation menu'));
      expect(find.text('Building a website'), findsOneWidget);
      await _tap(tester, find.byTooltip('Close the documentation menu'));
      expect(find.text('Building a website'), findsNothing);
      await _tap(tester, find.byTooltip('Open the documentation menu'));
      await _tap(tester, find.text(getDocArticle('website/seo-and-audit')!.title).last);
      expect(find.text(getDocArticle('website/seo-and-audit')!.description), findsOneWidget);
      expect(find.text('Building a website'), findsNothing, reason: 'drawer closes on navigate');
      await _done(tester);
    });
  }
}
