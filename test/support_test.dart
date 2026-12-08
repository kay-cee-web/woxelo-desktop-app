import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/resell/resell_api.dart';
import 'package:woxelo_desktop/features/resell/resell_screen.dart';
import 'package:woxelo_desktop/features/shell/nav_registry.dart';
import 'package:woxelo_desktop/features/support/community_content.dart';
import 'package:woxelo_desktop/features/support/community_support_screen.dart';
import 'package:woxelo_desktop/features/support/tutorial_videos_api.dart';
import 'package:woxelo_desktop/features/support/tutorial_videos_screen.dart';

class _FakeVideos implements TutorialVideosApi {
  _FakeVideos({this.fail = false});

  final bool fail;
  final fetchedIds = <String>[];

  static final _all = [
    TutorialVideo(
      id: 1,
      title: 'Build your first site',
      description: 'Start here.\r\nThen publish.',
      videoLink: 'https://youtu.be/abc123',
      createdAt: DateTime.now().subtract(const Duration(days: 3)).toIso8601String(),
    ),
    TutorialVideo(
      id: 2,
      title: 'Connect a domain',
      description: 'DNS records explained',
      videoLink: 'https://www.youtube.com/embed/xyz789?si=q',
      createdAt: DateTime.now().subtract(const Duration(days: 40)).toIso8601String(),
    ),
  ];

  @override
  Future<List<TutorialVideo>> fetchAll() async {
    if (fail) throw const ApiException('Server is down');
    return _all;
  }

  @override
  Future<TutorialVideo> fetchById(String id) async {
    fetchedIds.add(id);
    if (fail) throw const ApiException('Tutorial video not found');
    return _all.firstWhere((v) => '${v.id}' == id);
  }
}

class _FakeResell implements ResellApi {
  _FakeResell({this.inviteError});

  final String? inviteError;
  final invited = <String>[];
  final deleted = <Object>[];
  var rows = <ResellRow>[
    {'id': 1, 'email': 'ann@acme.com', 'license_code': 'LIC-1', 'status': 1, 'created_at': '2026-11-20T10:00:00Z'},
    {'id': 2, 'email': 'bob@acme.com', 'status': '0'},
    {'id': 3, 'email': 'cy@acme.com', 'status': 2},
  ];

  @override
  Future<List<ResellRow>> fetchAll({int page = 1}) async => [...rows];

  @override
  Future<String> invite(String email) async {
    if (inviteError != null) throw ApiException(inviteError!);
    invited.add(email);
    rows = [...rows, {'id': 9, 'email': email, 'status': 2}];
    return 'Invitation sent successfully';
  }

  @override
  Future<void> delete(Object id) async {
    deleted.add(id);
  }
}

Future<void> _pump(WidgetTester tester, String location,
    {required bool dark, TutorialVideosApi? videos, ResellApi? resell}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Widget shell(Widget child) => Scaffold(body: child);
  final router = GoRouter(initialLocation: location, routes: [
    GoRoute(path: '/', builder: (_, _) => shell(const Text('HOME'))),
    GoRoute(path: '/tutorial-videos', builder: (_, _) => shell(const TutorialVideosScreen())),
    GoRoute(path: '/tutorial-videos/:id', builder: (_, s) => shell(TutorialVideoScreen(id: s.pathParameters['id']!))),
    GoRoute(path: '/resell', builder: (_, _) => shell(const ResellScreen())),
    GoRoute(
      path: '/community-and-support',
      builder: (_, s) => CommunitySupportScreen(project: s.uri.queryParameters['project'] ?? ''),
    ),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      if (videos != null) tutorialVideosApiProvider.overrideWithValue(videos),
      if (resell != null) resellApiProvider.overrideWithValue(resell),
    ],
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

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('youtube id, time ago, registry', () {
    expect(const TutorialVideo(id: 1, title: '', videoLink: 'https://youtu.be/abc?t=3').youtubeId, 'abc');
    expect(const TutorialVideo(id: 1, title: '', videoLink: 'https://www.youtube.com/embed/xyz').watchUrl,
        'https://www.youtube.com/watch?v=xyz');
    final now = DateTime(2026, 12, 1);
    expect(tutorialTimeAgo('2026-11-30T23:00:00', now: now), 'Today');
    expect(tutorialTimeAgo('2026-11-28T00:00:00', now: now), '3d ago');
    expect(tutorialTimeAgo('2026-11-28T00:00:00', now: now, long: true), '3 days ago');
    expect(tutorialTimeAgo('2026-11-10T00:00:00', now: now, long: true), '3 weeks ago');
    expect(tutorialTimeAgo('2026-11-10T00:00:00', now: now), '3w ago');
    expect(tutorialTimeAgo('2026-08-01T00:00:00', now: now), '4mo ago');
    expect(tutorialTimeAgo('2024-01-01T00:00:00', now: now, long: true), '2 years ago');
    expect(tutorialTimeAgo('nope'), '');
    expect(resellIsActive('1'), isTrue);
    expect(resellIsInactive(0), isTrue);
    expect(resellIsActive(2) || resellIsInactive(2), isFalse);
    expect(isExternalLink('/help-center'), isFalse);
    expect(isExternalLink('https://support.woxelo.com'), isTrue);
    for (final p in ['/tutorial-videos', '/resell', '/community-and-support']) {
      expect(pendingScreens.containsKey(p), isFalse, reason: p);
      expect(nativeScreens.containsKey(p), isTrue, reason: p);
    }
    expect(nativeSubScreenTitle('/tutorial-videos/5'), 'Tutorial Videos');
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('tutorial list: count, search, open video ($mode)', (tester) async {
      final api = _FakeVideos();
      await _pump(tester, '/tutorial-videos', dark: dark, videos: api);
      expect(find.text('Tutorial Videos'), findsWidgets);
      expect(find.text('2 tutorials available'), findsOneWidget);
      expect(find.text('Build your first site'), findsOneWidget);
      expect(find.text('Start here. Then publish.'), findsOneWidget);
      expect(find.text('3d ago'), findsOneWidget);
      expect(find.text('FREE'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byType(TextField), 'dns');
      await _wait(tester);
      expect(find.text('1 result for "dns"'), findsOneWidget);
      expect(find.text('Build your first site'), findsNothing);

      await tester.enterText(find.byType(TextField), 'zzz');
      await _wait(tester);
      expect(find.text('No tutorials found'), findsOneWidget);
      await _tap(tester, find.byTooltip('Clear search'));
      expect(find.text('2 tutorials available'), findsOneWidget);

      await _tap(tester, find.text('Connect a domain'));
      expect(api.fetchedIds, ['2']);
      expect(find.text('About this tutorial'), findsOneWidget);
      expect(find.text('More Tutorials'), findsOneWidget);
      expect(find.text('Build your first site'), findsOneWidget, reason: 'related list excludes the open video');
      expect(find.text('1 month ago'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // A related video swaps the page in place.
      await _tap(tester, find.text('Build your first site'));
      expect(api.fetchedIds, ['2', '1']);
      expect(find.text('Then publish.'), findsOneWidget);

      await _tap(tester, find.text('Back to all tutorials'));
      expect(find.text('2 tutorials available'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tutorial errors ($mode)', (tester) async {
      await _pump(tester, '/tutorial-videos', dark: dark, videos: _FakeVideos(fail: true));
      expect(find.text('Server is down'), findsOneWidget);
      expect(find.text('No tutorials found'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      await _pump(tester, '/tutorial-videos/7', dark: dark, videos: _FakeVideos(fail: true));
      expect(find.text('Tutorial video not found'), findsOneWidget);
      await _tap(tester, find.text('Back to Tutorials'));
      expect(find.text('Server is down'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('resell: stats, invite, delete ($mode)', (tester) async {
      final api = _FakeResell();
      await _pump(tester, '/resell', dark: dark, resell: api);
      expect(find.text('Resell Accounts'), findsOneWidget);
      expect(find.text('TOTAL MEMBERS'), findsOneWidget);
      expect(find.text('1/5 seats used'), findsOneWidget);
      // Opens in the table view.
      expect(find.text('LICENSE CODE'), findsOneWidget);
      expect(find.text('LIC-1'), findsOneWidget);
      expect(find.text('Inactive'), findsOneWidget);
      expect(find.text('Pending'), findsWidgets);
      expect(find.text('11/20/2026'), findsOneWidget);
      expect(find.text('N/A'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      // Enter on an empty field explains; the button stays disabled.
      final field = find.widgetWithText(TextField, 'partner@example.com');
      await tester.tap(field);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _wait(tester);
      expect(find.text('Please enter a valid email address.'), findsOneWidget);
      expect(api.invited, isEmpty);

      await tester.enterText(field, '  new@acme.com ');
      await _wait(tester);
      await _tap(tester, find.text('Send Invite'));
      expect(api.invited, ['new@acme.com']);
      expect(find.text('Invitation sent successfully'), findsOneWidget);
      expect(find.text('new@acme.com'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.byTooltip('Remove').first);
      expect(find.text('Remove ann@acme.com from resell accounts?'), findsOneWidget);
      await _tap(tester, find.text('Remove').last);
      await _wait(tester);
      expect(api.deleted, [1]);
      expect(find.text('ann@acme.com'), findsNothing);
      expect(find.text('0/5 seats used'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('resell invite error from the server ($mode)', (tester) async {
      final api = _FakeResell(inviteError: 'You have reached the maximum number of resell allowed in your package');
      await _pump(tester, '/resell', dark: dark, resell: api);
      await tester.enterText(find.widgetWithText(TextField, 'partner@example.com'), 'x@acme.com');
      await _wait(tester);
      await _tap(tester, find.text('Send Invite'));
      expect(find.text('You have reached the maximum number of resell allowed in your package'), findsOneWidget);
      expect(find.text('x@acme.com'), findsOneWidget, reason: 'field keeps the email');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('community & support: cards, faq, back ($mode)', (tester) async {
      await _pump(tester, '/', dark: dark, videos: _FakeVideos());
      GoRouter.of(tester.element(find.text('HOME'))).push('/community-and-support?project=p-42');
      await _wait(tester);
      expect(find.text('Stuck on something? Curious how others built theirs?'), findsOneWidget);
      for (final c in supportCards) {
        expect(find.text(c.title), findsOneWidget);
      }
      expect(find.text('Common questions'), findsOneWidget);
      expect(find.textContaining('p-42', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Single-open accordion.
      final first = faqItems.first;
      final second = faqItems[1];
      await _tap(tester, find.text(first.question));
      expect(find.text(first.answer), findsOneWidget);
      await _tap(tester, find.text(second.question));
      expect(find.text(first.answer), findsNothing);
      expect(find.text(second.answer), findsOneWidget);
      await _tap(tester, find.text(second.question));
      expect(find.text(second.answer), findsNothing);

      // In-app card → native tutorial list.
      await _tap(tester, find.text('Video tutorial'));
      expect(find.text('Tutorial Videos'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());

      // Back pops to where the user came from.
      await _pump(tester, '/', dark: dark, videos: _FakeVideos());
      GoRouter.of(tester.element(find.text('HOME'))).push('/community-and-support');
      await _wait(tester);
      expect(find.textContaining('linked to project', findRichText: true), findsNothing);
      await _tap(tester, find.text('Back'));
      expect(find.text('HOME'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
