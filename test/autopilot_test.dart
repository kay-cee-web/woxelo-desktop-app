import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/autopilot/all_autopilots_screen.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_api.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_chat_screen.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_home_screen.dart';
import 'package:woxelo_desktop/features/autopilot/instructions_catalog.dart';
import 'package:woxelo_desktop/features/autopilot/sidebar_autopilot.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/features/shell/nav_registry.dart';

class _SignedIn extends AuthController {
  @override
  Future<AppUser?> build() async => const AppUser(id: 1, name: 'Ada Lovelace', email: 'ada@example.com');
}

class _NoWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);
}

/// Records every call; replies come from [reply], which may throw.
class _FakeApi implements AutopilotApi {
  _FakeApi({List<Autopilot>? agents, this.history = const []}) : agents = agents ?? _agents();

  List<Autopilot> agents;
  List<AutopilotMessage> history;
  final created = <Autopilot>[];
  final deleted = <Object>[];
  final renamed = <(Object, String)>[];
  final stored = <(Object, String, String)>[];
  final sent = <(Object, String, String?)>[];
  final models = <String>[];
  Future<AutopilotReply> Function(String message) reply =
      (m) async => const AutopilotReply(reply: 'On it — **done**.');

  static List<Autopilot> _agents() => [
        Autopilot.fromJson({'id': 7, 'name': 'Superly', 'last_message': 'Here is your weekly brief'})!,
        Autopilot.fromJson({'id': 8, 'name': 'Sales Bot'})!,
        Autopilot.fromJson({'id': 9, 'name': 'Atlas'})!,
        Autopilot.fromJson({'id': 10, 'name': 'Zed'})!,
      ];

  @override
  Future<List<Autopilot>> fetchAll() async => [...agents];

  @override
  Future<Autopilot?> create() async {
    final a = Autopilot.fromJson({'id': 42, 'name': 'Nexus'})!;
    created.add(a);
    agents = [a, ...agents];
    return a;
  }

  @override
  Future<Autopilot?> rename(Object id, String name) async {
    renamed.add((id, name));
    return Autopilot.fromJson({'id': id, 'name': name});
  }

  @override
  Future<String?> delete(Object id) async {
    deleted.add(id);
    return null;
  }

  @override
  Future<bool> updateModel(Object id, String model) async {
    models.add(model);
    return true;
  }

  @override
  Future<List<AutopilotMessage>> fetchMessages(Object id) async => history;

  @override
  Future<bool> storeMessage(Object id, String role, String content) async {
    stored.add((id, role, content));
    return true;
  }

  @override
  Future<AutopilotReply> send(Object id, String message, {String? model}) async {
    sent.add((id, message, model));
    return reply(message);
  }
}

Future<GoRouter> _pump(WidgetTester tester, {required bool dark, required _FakeApi api, String at = '/auto-pilot'}) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  Widget page(Widget body, String location) => Scaffold(
        body: Row(children: [
          SizedBox(width: 256, child: SidebarAutopilot(location: location, onBack: () {})),
          Expanded(child: body),
        ]),
      );
  final router = GoRouter(initialLocation: at, routes: [
    GoRoute(path: '/auto-pilot', builder: (_, s) => page(const AutopilotHomeScreen(), s.uri.path)),
    GoRoute(path: '/auto-pilot/all', builder: (_, s) => page(const AllAutopilotsScreen(), s.uri.path)),
    GoRoute(
      path: '/auto-pilot/:slug',
      builder: (_, s) {
        final q = s.uri.queryParameters;
        return page(
          AutopilotChatScreen(
            key: ValueKey(s.pathParameters['slug']),
            slug: s.pathParameters['slug']!,
            isNew: q['new'] == '1',
            seedId: q['id'],
            seedName: q['name'],
            seedColorIdx: int.tryParse(q['colorIdx'] ?? ''),
            prompt: q['prompt'],
          ),
          s.uri.path,
        );
      },
    ),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      authControllerProvider.overrideWith(_SignedIn.new),
      workspacesProvider.overrideWith(_NoWorkspaces.new),
      autopilotApiProvider.overrideWithValue(api),
    ],
    child: MaterialApp.router(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      routerConfig: router,
    ),
  ));
  await _wait(tester);
  return router;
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

  test('records, helpers and catalog', () {
    final now = DateTime.utc(2026, 12, 1, 12);
    final a = Autopilot.fromJson({
      'id': 5,
      'title': 'Sales Bot',
      'last_message': {'content': 'Hi'},
      'updated_at': '2026-12-01T09:00:00Z',
      'workspace_id': 3,
    }, now: now)!;
    expect(a.name, 'Sales Bot');
    expect(a.slug, 'sales-bot-5');
    expect(a.initials, 'SB');
    expect(a.lastMsg, 'Hi');
    expect(a.lastActive, 'Active 3 hours ago');
    expect(Autopilot.fromJson({'name': 'no id'}), isNull);
    expect(Autopilot.fromJson({'id': 1})!.name, 'Autopilot');
    expect(initialsFor('Superly'), 'SU');
    expect(initialsFor(''), '??');
    expect(idFromSlug('sales-bot-5'), '5');
    expect(colorIndexFor(5), colorIndexFor('5'), reason: 'the hash reads the text');
    expect(activeLabel('2026-12-01T11:59:40Z', now: now), 'Active just now');
    expect(activeLabel('2026-11-29T12:00:00Z', now: now), 'Active 2 days ago');
    expect(AutopilotMessage.fromJson({'sender': 'human', 'text': 'yo'})!.isUser, isTrue);
    expect(AutopilotMessage.fromJson({'role': 'bot', 'content': ' '}), isNull);
    expect(AutopilotMessage.fromJson('plain reply')!.role, 'assistant');

    expect(builderTemplates.where((i) => i.category == 'builder-legal').length, 11);
    expect(activeCategories.first.id, 'builder-website');
    expect(filterInstructions('finance').length, 3);
    expect(filterInstructions(allCategories, 'invoices').map((i) => i.id), contains('chase-invoices'));
    expect(filterInstructions(allCategories, 'zzzz'), isEmpty);
    expect(openingMessage(isNew: true, agentName: 'Nova', userName: 'Ada Lovelace', random: Random(1)),
        contains('Ada'));
    expect(openingMessage(agentName: 'Nova', random: Random(0)), isNotEmpty);

    expect(pendingScreens, isEmpty, reason: 'every screen is native now');
    expect(nativeScreens['/auto-pilot'], 'Autopilot');
    expect(nativeSubScreenTitle('/auto-pilot/superly-7'), 'Autopilot');
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('home: recent card, templates, recents ($mode)', (tester) async {
      final api = _FakeApi();
      final router = await _pump(tester, dark: dark, api: api);
      expect(find.text('Pick up where you left off'), findsOneWidget);
      expect(find.text('Continue with Superly'), findsOneWidget);
      expect(find.text('Here is your weekly brief'), findsOneWidget);
      expect(find.text('Templates'), findsOneWidget);
      // Sidebar recents: three, then "View all 4".
      expect(find.text('View all 4'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Templates tab: filter by a chip, search, then use one.
      await _tap(tester, find.text('Finance').first);
      expect(find.text('Chase unpaid invoices'), findsOneWidget);
      expect(find.text('Plan my day each morning'), findsNothing);
      await _tap(tester, find.text('Use Template').first);
      expect(api.created, hasLength(1));
      expect(router.state.uri.path, '/auto-pilot/nexus-42');
      expect(router.state.uri.queryParameters['new'], '1');
      expect(router.state.uri.queryParameters['prompt'], contains('Every week'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('home: recent autopilots tab and delete ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, dark: dark, api: api);
      await _tap(tester, find.text('Recent Autopilots'));
      expect(find.text('Sales Bot'), findsWidgets);
      expect(find.text('View all'), findsOneWidget);
      await _tap(tester, find.byTooltip('Delete autopilot').first);
      expect(find.text('Delete this autopilot?'), findsOneWidget);
      await _tap(tester, find.text('Delete').last);
      expect(api.deleted, [8]);
      expect(find.text('Sales Bot'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('all autopilots: sort and search ($mode)', (tester) async {
      await _pump(tester, dark: dark, api: _FakeApi(), at: '/auto-pilot/all');
      expect(find.text('All Autopilots'), findsWidgets);
      await _tap(tester, find.text('A–Z'));
      final names = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .where((d) => const ['Atlas', 'Sales Bot', 'Superly', 'Zed'].contains(d))
          .toList();
      expect(names.indexOf('Atlas'), lessThan(names.lastIndexOf('Zed')));
      await tester.enterText(find.byType(TextField).first, 'zed');
      await _wait(tester);
      expect(find.text('Superly'), findsNWidgets(1), reason: 'only the sidebar recents still show it');
      expect(tester.takeException(), isNull);
    });

    testWidgets('chat: history, send, quota card ($mode)', (tester) async {
      final api = _FakeApi(history: const [
        AutopilotMessage(role: 'user', content: 'Plan my week'),
        AutopilotMessage(role: 'assistant', content: 'Here is a **plan**.'),
      ]);
      await _pump(tester, dark: dark, api: api, at: '/auto-pilot/superly-7');
      expect(find.text('Chat With Superly'), findsOneWidget);
      expect(find.text('Plan my week'), findsWidgets);
      expect(find.textContaining('plan', findRichText: true), findsWidgets);
      expect(tester.takeException(), isNull);

      // A suggestion fills the box; Enter sends.
      await _tap(tester, find.text('Draft an email for my boss'));
      await tester.testTextInput.receiveAction(TextInputAction.newline);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _wait(tester);
      expect(api.sent.single.$2, 'Draft an email for my boss');
      expect(find.textContaining('On it', findRichText: true), findsOneWidget);

      // Out of tokens becomes the top-up card, not a toast.
      api.reply = (m) async => throw const ApiException('You are out of AI tokens.', statusCode: 429);
      await tester.enterText(find.byType(TextField).last, 'again');
      await _tap(tester, find.byIcon(LucideIcons.arrowRight));
      expect(find.textContaining('out of AI tokens', findRichText: true), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('chat: a new autopilot welcomes and stores it ($mode)', (tester) async {
      final api = _FakeApi(agents: const []);
      // A fresh id per run: a welcome is stored once per autopilot per session.
      final id = dark ? 52 : 51;
      await _pump(tester, dark: dark, api: api, at: '/auto-pilot/nexus-$id?new=1&id=$id&name=Nexus&colorIdx=2');
      expect(find.text('Chat With Nexus'), findsOneWidget);
      expect(find.textContaining('Hey there', findRichText: true), findsOneWidget);
      expect(api.stored.single.$2, 'assistant');
      expect(tester.takeException(), isNull);
    });

    testWidgets('sidebar: double-click renames ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, dark: dark, api: api);
      final row = find.text('Atlas').first;
      await tester.tap(row);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(row);
      await _wait(tester);
      final field = find.descendant(of: find.byType(SidebarAutopilot), matching: find.byType(TextField));
      expect(field, findsOneWidget);
      await tester.enterText(field, 'Atlas Prime');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _wait(tester);
      expect(api.renamed.single, (9, 'Atlas Prime'));
      expect(find.text('Atlas Prime'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}

