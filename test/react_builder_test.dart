import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/home/catalog/continue_prompt.dart';
import 'package:woxelo_desktop/features/react_builder/builder_preview.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_api.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_screen.dart';
import 'package:woxelo_desktop/features/react_builder/react_site_session.dart';
import 'package:woxelo_desktop/features/react_builder/visual_edit_view.dart';
import 'package:woxelo_desktop/features/shell/nav_registry.dart';

import 'support/fake_react_builder_api.dart';

Future<GoRouter> _pump(WidgetTester tester, FakeReactBuilderApi api, {bool dark = false, String slug = 'acme', String? continuePrompt, VisualEditBuilder? editor}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(initialLocation: '/', routes: [
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('HOME'))),
    GoRoute(path: '/react-projects', builder: (_, _) => const Scaffold(body: Text('PROJECTS'))),
    GoRoute(
      path: '${api.product.builderPath}/:slug',
      builder: (_, s) => ReactBuilderScreen(product: api.product, slug: s.pathParameters['slug']!),
    ),
  ]);
  addTearDown(router.dispose);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      reactBuilderApiProvider(api.product).overrideWithValue(api),
      previewSurfaceProvider.overrideWithValue(fakePreviewSurface),
      if (editor != null) visualEditProvider.overrideWithValue(editor),
    ],
    child: MaterialApp.router(theme: dark ? AppTheme.dark() : AppTheme.light(), routerConfig: router),
  ));
  if (continuePrompt != null) {
    ProviderScope.containerOf(tester.element(find.text('HOME')))
        .read(continuePromptProvider.notifier)
        .stage('acme', continuePrompt);
  }
  router.push('${api.product.builderPath}/$slug');
  await _settle(tester);
  return router;
}

Future<void> _settle(WidgetTester tester, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _routes = ReactFile(
  path: 'src/routes.jsx',
  content: "export default [{ path: '/' }, { path: '/about' }, { path: '/products/:slug' }, { path: '*' }];",
);

class _Counted extends StatefulWidget {
  const _Counted({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('records, routes and message text', () {
    final site = fakeSite(extra: {
      'status': 'generating',
      'progress': [
        {'message': 'Reading your request…'},
        {'message': 'Planning pages'},
      ],
    });
    expect(site.isBusy, isTrue);
    expect(site.isBuilding, isTrue, reason: 'progress past the first step is a build');
    expect(fakeSite(extra: {'status': 'queued'}).isBuilding, isFalse);
    expect(fakeSite(published: true, extra: {'address': 'acme.woxelosites.com'}).liveAddress, 'https://acme.woxelosites.com');
    expect(reactSiteRoutesFrom([_routes]), ['/', '/about']);
    expect(reactSiteMessageText('Our conversation so far:\nMe: hi\n\nMy new message: a bakery'), 'a bakery');
    expect(PreviewRequest.src('https://p.example/x/', '/about', 'v 1'), 'https://p.example/x/about?v=v%201');
    expect(isStandalone('/react-site-builder/acme'), isTrue);
    expect(isStandalone('/react-funnel-builder/acme'), isTrue);
    expect(isStandalone('/react-site-builder/new'), isFalse, reason: 'the pre-project chat stays on the web');
    expect(isStandalone('/react-app-builder/a/b'), isFalse);
    expect(isStandalone('/react-app-converter/acme'), isTrue);
    expect(isStandalone('/react-app-converter/new'), isFalse);
    expect(isStandalone('/legal-page-builder/privacy'), isTrue);
    expect(isStandalone('/website-builder-mode'), isTrue);
  });

  for (final dark in [false, true]) {
    testWidgets('website builder renders (${dark ? 'dark' : 'light'})', (tester) async {
      final api = FakeReactBuilderApi(
        site: fakeSite(),
        chats: [
          const ReactChat(id: '1', role: 'user', message: 'Build a bakery site'),
          const ReactChat(id: '2', role: 'ai', message: 'Done! I built your **bakery** site.'),
        ],
        files: [_routes],
      );
      await _pump(tester, api, dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('Acme Bakery'), findsOneWidget);
      expect(find.text('Build a bakery site', findRichText: true), findsOneWidget);
      expect(find.textContaining('PREVIEW https://preview.example/acme/?v='), findsOneWidget);
      expect(find.text('Publish'), findsOneWidget);
      expect(find.text('Quick Actions'), findsOneWidget);
      expect(api.calls, containsAll(['get', 'files']));
    });
  }

  testWidgets('page picker, reload and Quick Actions drawer', (tester) async {
    final api = FakeReactBuilderApi(site: fakeSite(), files: [_routes]);
    await _pump(tester, api);
    // The page picker lists the openable routes.
    await tester.tap(find.text('/'));
    await _settle(tester, 3);
    await tester.tap(find.text('/about').last);
    await _settle(tester, 3);
    expect(find.textContaining('PREVIEW https://preview.example/acme/about?v='), findsOneWidget);

    // The test font is wide: the header scrolls it into view.
    await tester.ensureVisible(find.byTooltip('Reload the preview'));
    await tester.pump();
    await tester.tap(find.byTooltip('Reload the preview'));
    await _settle(tester, 2);
    expect(find.textContaining('#1'), findsOneWidget);

    await tester.tap(find.text('Quick Actions'));
    await _settle(tester, 5);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Colour theme'), findsWidgets);
    expect(find.text('Version history'), findsOneWidget);
    expect(find.text('Download ZIP'), findsOneWidget);
    expect(find.text('Delete website'), findsOneWidget);
    expect(find.text('Community and Support'), findsOneWidget);
    await tester.tap(find.text('Version history'));
    await _settle(tester, 3);
    expect(find.text('Version history'), findsNWidgets(2), reason: 'nav row and panel title');
    await tester.tap(find.byTooltip('Close'));
    await _settle(tester, 5);
    expect(find.text('Download ZIP'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sending a message shows it, polls, and a 409 puts it back', (tester) async {
    final api = FakeReactBuilderApi(site: fakeSite(), files: [_routes]);
    await _pump(tester, api);
    await tester.enterText(find.byType(TextField), 'Make the header blue');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send message'));
    await _settle(tester, 3);
    expect(api.calls, contains('chat:Make the header blue'));
    expect(find.text('Make the header blue', findRichText: true), findsOneWidget);
    expect(find.text('Building your website'), findsOneWidget, reason: 'the AI is working');

    // The poll sees it finish.
    api.site = fakeSite(extra: {'updated_at': '2026-11-30T11:00:00Z'});
    api.chats = [
      const ReactChat(id: '1', role: 'user', message: 'Make the header blue'),
      const ReactChat(id: '2', role: 'ai', message: 'The header is blue now.'),
    ];
    await tester.pump(const Duration(seconds: 3));
    await _settle(tester, 3);
    expect(find.text('Building your website'), findsNothing);
    expect(find.textContaining('The header is blue now.', findRichText: true), findsOneWidget);

    // A refused message returns to the box.
    api.onChat = (_) => throw const ApiException("I'm still working on the last change — give me a moment.", statusCode: 409);
    await tester.enterText(find.byType(TextField), 'Another change');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send message'));
    await _settle(tester, 3);
    expect(find.textContaining('still working on the last change'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Another change');
    expect(tester.takeException(), isNull);
  });

  testWidgets('never built: nothing yet, then a failed build offers Try again and Fix with AI', (tester) async {
    final api = FakeReactBuilderApi(site: fakeSite(previewUrl: ''));
    await _pump(tester, api);
    expect(find.text('Nothing built yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    final failed = FakeReactBuilderApi(site: fakeSite(previewUrl: '', status: 'failed', extra: {'build_error': 'Unexpected token in App.jsx'}));
    await _pump(tester, failed);
    expect(find.text("The website couldn't be built"), findsOneWidget);
    expect(find.text('Unexpected token in App.jsx'), findsOneWidget);
    failed.onChat = (_) => null;
    await tester.tap(find.text('Fix with AI'));
    await _settle(tester, 2);
    expect(failed.calls.where((c) => c.startsWith('chat:The website has this error')), hasLength(1));
    await tester.tap(find.text('Try again'));
    await _settle(tester, 2);
    expect(failed.calls, contains('rebuild'));
    // Polling would continue: stop it.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a message from Home's continue card is sent once, to its own project only", (tester) async {
    final api = FakeReactBuilderApi(site: fakeSite(), files: [_routes]);
    final router = await _pump(tester, api, continuePrompt: 'Add testimonials');
    expect(api.calls.where((c) => c == 'chat:Add testimonials'), hasLength(1));
    expect(find.text('Add testimonials', findRichText: true), findsOneWidget);
    api.site = fakeSite();
    router.pop();
    await _settle(tester);
    router.push('/react-site-builder/acme');
    await _settle(tester);
    expect(api.calls.where((c) => c.startsWith('chat:')), hasLength(1), reason: 'reopening does not send it again');
    await tester.pumpWidget(const SizedBox());

    final other = FakeReactBuilderApi(site: fakeSite(slug: 'other'), files: [_routes]);
    await _pump(tester, other, slug: 'other', continuePrompt: 'Add testimonials');
    expect(other.calls.where((c) => c.startsWith('chat:')), isEmpty);
  });

  testWidgets('changing the preview size keeps the same page alive', (tester) async {
    var made = 0;
    Widget frame(String preset) => MaterialApp(
          home: ViewportFrame(preset: preset, child: _Counted(onInit: () => made++)),
        );
    for (final preset in ['desktop', 'tablet', 'mobile', 'desktop']) {
      await tester.pumpWidget(frame(preset));
      await _settle(tester, 5);
      final width = viewportPresets.firstWhere((p) => p.id == preset).width;
      expect(tester.getSize(find.byType(_Counted)).width, width ?? 800);
    }
    expect(made, 1, reason: 'a new WebView would drop unsaved edits');
  });

  testWidgets('click-to-edit: opens in place, saves before anything else happens, and stays open on a refusal', (tester) async {
    final api = FakeReactBuilderApi(site: fakeSite(), files: [_routes]);
    VisualEditRequest? edit;
    Future<({bool ok, String message})> Function() flush = () async => (ok: true, message: '');
    await _pump(tester, api, editor: (context, request) {
      edit = request;
      request.controller.flushForTest = () => flush();
      return const Center(child: Text('EDITOR'));
    });
    await tester.ensureVisible(find.byTooltip('Click anything on the page to change it'));
    await tester.tap(find.byTooltip('Click anything on the page to change it'));
    await _settle(tester, 2);
    expect(find.text('EDITOR'), findsOneWidget);
    expect(edit!.route, '/');

    // A pending edit: Publish waits for it.
    edit!.onPending(true);
    await tester.pump();
    await tester.tap(find.text('Publish changes').evaluate().isEmpty ? find.text('Publish') : find.text('Publish changes'));
    await _settle(tester, 2);
    expect(find.text('Wait for your edits to save, then publish.'), findsOneWidget);

    // Refused by the backend: neither the chat nor Code goes ahead.
    flush = () async => (ok: false, message: 'src/App.jsx is read-only.');
    await tester.enterText(find.byType(TextField), 'Make it blue');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send message'));
    await _settle(tester, 2);
    expect(api.calls.where((c) => c.startsWith('chat:')), isEmpty);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Make it blue');
    expect(find.text('EDITOR'), findsOneWidget);

    // Saved: the message goes and the preview is back.
    flush = () async => (ok: true, message: '');
    api.onChat = (_) => null;
    await tester.tap(find.bySemanticsLabel('Send message'));
    await _settle(tester, 3);
    expect(api.calls, contains('chat:Make it blue'));
    expect(find.text('EDITOR'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('not found, and Back leaves', (tester) async {
    final api = FakeReactBuilderApi();
    final router = await _pump(tester, api);
    expect(find.text('Website not found'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await _settle(tester, 2);
    expect(router.state.uri.path, '/');
  });

  testWidgets('mobile app: phone frame, screen picker, app sections', (tester) async {
    final api = FakeReactBuilderApi(
      product: ReactProduct.app,
      site: fakeSite(name: 'Gym Buddy'),
      screenList: [
        {'path': '/', 'title': 'Home'},
        {'path': '/workouts', 'title': 'Workouts'},
      ],
    );
    await _pump(tester, api);
    expect(find.byType(PhoneFrame), findsOneWidget);
    expect(find.text('Home'), findsOneWidget, reason: 'screens are listed by title');
    expect(find.text('View Live'), findsNothing);
    await tester.tap(find.text('Quick Actions'));
    await _settle(tester, 5);
    expect(find.text('App Info'), findsWidgets);
    expect(find.text('Build & Download'), findsOneWidget);
    expect(find.text('Code'), findsWidgets);
    expect(find.text('Delete app'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('session: 409 keeps the working record; aiBusy covers the first build', () async {
    final api = FakeReactBuilderApi(site: fakeSite(previewUrl: '', status: 'building'));
    final session = ReactSiteSession(api: api, slug: 'acme', pollInterval: const Duration(hours: 1));
    addTearDown(session.dispose);
    await session.load();
    expect(session.busy, isTrue);
    expect(session.aiBusy, isTrue, reason: "a project's first build counts as the AI's");

    final failures = <String>[];
    session.onBuildFailed = failures.add;
    session.setSite(fakeSite(status: 'failed', extra: {'build_error': 'boom'}));
    session.setSite(fakeSite(status: 'failed', extra: {'build_error': 'boom'}));
    expect(failures, ['Build failed (status "failed"): boom'], reason: 'once per distinct error');

    api.onChat = (_) => throw ApiException('busy', statusCode: 409, body: {'site': fakeSite(status: 'building').raw});
    final result = await session.sendMessage('hi');
    expect(result.ok, isFalse);
    expect(session.site!.status, 'building');
    expect(session.chats, isEmpty, reason: 'the pending message is removed');
  });
}
