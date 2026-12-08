import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:woxelo_desktop/core/config/app_config.dart';
import 'package:woxelo_desktop/core/storage/session_store.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/editors/hosted_editor_screen.dart';
import 'package:woxelo_desktop/features/shell/nav_registry.dart';

class _Session extends SessionStore {
  @override
  String? get token => 'tok en';
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('editor addresses and routing', () {
    expect(
      hostedEditorUrl(HostedEditor.website, slug: 'my site', type: 'legal_page', token: 'a/b'),
      '${AppConfig.webAppUrl}/website-editor/index.html?slug=my%20site&type=legal_page&token=a%2Fb',
    );
    expect(hostedEditorUrl(HostedEditor.mobile, slug: 's', token: 't'), contains('/mobileapp-builder/index.html?slug=s&type=null'));
    expect(isStandalone('/website-editor/acme'), isTrue);
    expect(isStandalone('/mobile-editor/acme'), isTrue);
  });

  for (final dark in [false, true]) {
    testWidgets('loads the editor page and leaving pops (${dark ? 'dark' : 'light'})', (tester) async {
      HostedPage? shown;
      final router = GoRouter(initialLocation: '/', routes: [
        GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('HOME'))),
        GoRoute(
          path: '/website-editor/:slug',
          builder: (_, s) => HostedEditorScreen(
            editor: HostedEditor.website,
            slug: s.pathParameters['slug']!,
            type: s.uri.queryParameters['type'],
          ),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(_Session()),
          hostedSurfaceProvider.overrideWithValue((context, page) {
            shown = page;
            return const EditorLoader();
          }),
        ],
        child: MaterialApp.router(theme: dark ? AppTheme.dark() : AppTheme.light(), routerConfig: router),
      ));
      router.push('/website-editor/acme?type=website');
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Opening editor'), findsOneWidget);
      expect(shown!.url, contains('slug=acme&type=website&token=tok%20en'));
      expect(shown!.stayPrefix, '${AppConfig.webAppUrl}/website-editor/');
      shown!.onLeave();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('HOME'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
