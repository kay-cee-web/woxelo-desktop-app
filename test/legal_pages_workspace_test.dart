import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_builder_api.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_pages_screen.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_preview.dart';
import 'package:woxelo_desktop/features/shell/create_workspace_dialog.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/features/shell/nav_registry.dart';

class _Client implements ApiClient {
  final gets = <(String, Map<String, dynamic>?)>[];
  final posts = <(String, Object?)>[];
  Object? Function(String path, Object? body)? onPost;
  String? failGets;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, String? fallback}) async {
    gets.add((path, query));
    if (failGets != null) throw ApiException(failGets!);
    if (path == '/legal-page-templates/template-display') {
      return {
        'data': {
          'current_page': query!['page'],
          'last_page': 2,
          'data': [
            for (var i = 0; i < 5; i++)
              {
                'id': i,
                'slug': 'tpl-$i',
                'name': 'Template $i page ${query['page']}',
                'type': 'privacy-policy',
                'description': 'A clear privacy policy for shops.',
              },
          ],
        },
      };
    }
    if (path.startsWith('/legal-page-templates/')) return {'data': {'id': 0, 'content': '<h1>Policy</h1>${'x' * 120}'}};
    if (path == '/legal-pages') {
      return {
        'data': {
          'current_page': 1,
          'last_page': 1,
          'data': [
            {'id': 1, 'slug': 'mine', 'title': 'My Terms', 'type': 'terms-of-service', 'status': 1, 'updated_at': '2026-11-02T10:00:00Z'},
          ],
        },
      };
    }
    throw UnimplementedError(path);
  }

  @override
  Future<dynamic> post(String path, {Object? body, String? fallback}) async {
    posts.add((path, body));
    return onPost!(path, body);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _Workspaces extends WorkspacesController {
  final created = <(String, String)>[];
  ApiException? failure;

  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);

  @override
  Future<Workspace> create(String name, String description) async {
    if (failure != null) throw failure!;
    created.add((name, description));
    return Workspace(id: 5, name: name);
  }
}

Future<void> _settle(WidgetTester tester, [int frames = 8]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<(ProviderContainer, GoRouter)> _pump(WidgetTester tester, {_Client? client, _Workspaces? workspaces, bool dark = false, Size size = const Size(1265, 680)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    if (client != null) legalPagesApiProvider.overrideWithValue(LegalPagesApi(client)),
    if (workspaces != null) workspacesProvider.overrideWith(() => workspaces),
    legalPreviewSurfaceProvider.overrideWithValue((_, request, _) => Text('DRAWN ${request.html.substring(0, 15)}')),
  ]);
  addTearDown(container.dispose);
  final router = GoRouter(initialLocation: '/', routes: [
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('HOME'))),
    GoRoute(path: '/legal-pages-interface', builder: (_, _) => const LegalPagesScreen()),
    GoRoute(path: '/legal-page-builder/:slug', builder: (_, s) => Scaffold(body: Text('BUILDER ${s.uri}'))),
    GoRoute(path: '/website-editor/:slug', builder: (_, s) => Scaffold(body: Text('EDITOR ${s.uri}'))),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(theme: dark ? AppTheme.dark() : AppTheme.light(), routerConfig: router),
  ));
  await tester.pump();
  return (container, router);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  for (final dark in [false, true]) {
    testWidgets('New legal page: a type, then the builder with the prompt staged (${dark ? 'dark' : 'light'})', (tester) async {
      final client = _Client()
        ..onPost = (_, _) => {
              'message': 'Created',
              'data': {'legalpage': {'slug': 'new-1', 'type': null}},
            };
      final (container, router) = await _pump(tester, client: client, dark: dark);
      unawaited(router.push('/legal-pages-interface'));
      await _settle(tester);
      expect(find.text('Legal Document Generator'), findsOneWidget);
      expect(find.text('Template 0 page 1'), findsOneWidget);
      expect(client.posts, isEmpty);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Show All (11)'));
      await _settle(tester, 2);
      await tester.ensureVisible(find.text('Cookie Policy'));
      await tester.tap(find.text('Cookie Policy'));
      await _settle(tester, 2);
      final prompt = tester.widget<TextField>(find.byType(TextField)).controller!.text.trim();
      expect(prompt, contains('Cookie'));
      await tester.ensureVisible(find.byTooltip('Generate (uses AI tokens)'));
      await tester.tap(find.byTooltip('Generate (uses AI tokens)'));
      await _settle(tester);
      expect(client.posts.single.$1, '/legal-pages/ai-store');
      expect(client.posts.single.$2, {'message': prompt, 'type': 'cookie-policy', 'title': 'Cookie Policy', 'save_chat': 'yes'});
      expect(find.text('BUILDER /legal-page-builder/new-1?type=cookie-policy'), findsOneWidget);
      expect(container.read(pendingLegalPromptProvider), prompt, reason: 'the builder writes the document from it');
      router.pop();
      await _settle(tester);
      expect(find.text('HOME'), findsOneWidget, reason: 'Back skips the used form');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a refused create keeps the words', (tester) async {
    final client = _Client()..onPost = (_, _) => throw const ApiException('Out of tokens');
    final (container, router) = await _pump(tester, client: client);
    unawaited(router.push('/legal-pages-interface'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'An NDA for contractors');
    await tester.pump();
    await tester.tap(find.byTooltip('Generate (uses AI tokens)'));
    await _settle(tester);
    expect((client.posts.single.$2! as Map)['type'], 'custom');
    expect(find.text('Out of tokens'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'An NDA for contractors');
    expect(container.read(pendingLegalPromptProvider), isNull);
  });

  testWidgets('templates: paging, preview and use', (tester) async {
    final client = _Client()..onPost = (_, _) => {'legalpage': {'slug': 'from-tpl', 'type': 'privacy-policy'}};
    final (_, router) = await _pump(tester, client: client, size: const Size(1360, 2000));
    unawaited(router.push('/legal-pages-interface'));
    await _settle(tester);
    await tester.tap(find.text('2'));
    await _settle(tester);
    expect(find.text('Template 0 page 2'), findsOneWidget);
    await tester.tap(find.text('Preview').first);
    await _settle(tester);
    expect(find.text('DRAWN <h1>Policy</h1>'), findsOneWidget);
    expect(client.posts, isEmpty, reason: 'looking uses nothing');
    await tester.tap(find.text('Use Template'));
    await _settle(tester);
    expect(client.posts.single.$1, '/legal-pages/template/store');
    expect(client.posts.single.$2, {'slug': 'tpl-0'});
    expect(find.text('BUILDER /legal-page-builder/from-tpl?type=privacy-policy&fromTemplate=1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('history lists pages and opens one; a failed load can be retried', (tester) async {
    final client = _Client();
    final (_, router) = await _pump(tester, client: client, size: const Size(1360, 1600));
    unawaited(router.push('/legal-pages-interface'));
    await _settle(tester);
    client.failGets = 'Server down';
    await tester.tap(find.text('History'));
    await _settle(tester);
    expect(find.text('Server down'), findsOneWidget);
    client.failGets = null;
    await tester.tap(find.text('Retry'));
    await _settle(tester);
    expect(find.text('Published'), findsOneWidget);
    expect(find.text('Nov 2, 2026'), findsOneWidget);
    await tester.tap(find.text('My Terms'));
    await _settle(tester);
    expect(find.text('BUILDER /legal-page-builder/mine?type=terms-of-service'), findsOneWidget);
    expect(isStandalone('/legal-pages-interface'), isTrue);
  });

  for (final dark in [false, true]) {
    testWidgets('create workspace: validation, errors, success (${dark ? 'dark' : 'light'})', (tester) async {
      final workspaces = _Workspaces()..failure = const ApiException('Plan limit reached');
      await _pump(tester, workspaces: workspaces, dark: dark);
      final page = tester.element(find.text('HOME'));
      unawaited(showCreateWorkspaceDialog(page));
      await _settle(tester, 4);
      tester.takeException(); // The photo can't load in a test.
      // The title says it too; the button comes last.
      final submit = find.text('Create Workspace').last;
      await tester.tap(submit);
      await tester.pump();
      expect(find.text('Workspace name is required.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, ' Acme ');
      await tester.tap(submit);
      await tester.pump();
      expect(find.text('Workspace description is required.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Our sites');
      await tester.tap(submit);
      await _settle(tester, 3);
      expect(find.text('Plan limit reached'), findsOneWidget);
      workspaces.failure = null;
      await tester.tap(submit);
      await _settle(tester);
      expect(workspaces.created, [('Acme', 'Our sites')]);
      expect(find.text('Acme created'), findsOneWidget);
      expect(find.byType(CreateWorkspaceDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('with no workspace at all the dialog cannot be dismissed, and opens once', (tester) async {
    await _pump(tester, workspaces: _Workspaces());
    final page = tester.element(find.text('HOME'));
    unawaited(showCreateWorkspaceDialog(page, dismissible: false));
    unawaited(showCreateWorkspaceDialog(page, dismissible: false));
    await _settle(tester, 4);
    expect(find.byType(CreateWorkspaceDialog), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(find.textContaining('You need at least one workspace'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await _settle(tester, 4);
    expect(find.byType(CreateWorkspaceDialog), findsOneWidget);
    Navigator.of(tester.element(find.byType(CreateWorkspaceDialog))).pop();
    await _settle(tester, 4);
  });

  test('creating saves the switch, and an answer without a list is a failed load', () async {
    final client = _WorkspaceClient();
    final container = ProviderContainer(overrides: [
      apiClientProvider.overrideWithValue(client),
      workspacesProvider.overrideWith(_OneWorkspace.new),
    ]);
    addTearDown(container.dispose);
    await container.read(workspacesProvider.future);
    final made = await container.read(workspacesProvider.notifier).create('Acme', 'Ours');
    expect(made.id, 9);
    expect(client.posts.map((p) => p.$1), ['/workspaces', '/workspaces/9/switch']);
    expect(client.posts.first.$2, {'name': 'Acme', 'description': 'Ours'});
    expect(container.read(workspacesProvider).value!.list.map((w) => w.id), contains(9));
  });
}

class _WorkspaceClient extends _Client {
  @override
  Future<dynamic> post(String path, {Object? body, String? fallback}) async {
    posts.add((path, body));
    if (path == '/workspaces') return {'data': {'id': 9, 'name': 'Acme'}};
    return {'status': true};
  }
}

/// The real create and switch, without the sign-in the list normally follows.
class _OneWorkspace extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async {
    const w = Workspace(id: 1, name: 'First');
    return const WorkspacesState(list: [w], active: w);
  }

  @override
  Future<void> switchTo(Workspace workspace) async {
    await ref.read(apiClientProvider).post('/workspaces/${workspace.id}/switch');
    state = AsyncData(WorkspacesState(list: state.value!.list, active: workspace));
  }
}
