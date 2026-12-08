import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/app.dart';
import 'package:woxelo_desktop/core/router/app_router.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_api.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/home/catalog/recent_projects.dart';
import 'package:woxelo_desktop/features/projects/react_projects_controller.dart';
import 'package:woxelo_desktop/features/projects/widgets/react_project_card.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/features/shell/package_flags.dart';

/// No autopilots, and nothing ever sent.
class _FakeAutopilots implements AutopilotApi {
  @override
  Future<List<Autopilot>> fetchAll() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// Signed out until [signIn]; then a user, as a real login would leave it.
class _SignsInLater extends AuthController {
  @override
  Future<AppUser?> build() async => null;

  void signIn() => state = const AsyncData(AppUser(id: 1, name: 'Ada Lovelace', email: 'ada@example.com'));
}

class _SignedOut extends AuthController {
  @override
  Future<AppUser?> build() async => null;
}

class _SignedIn extends AuthController {
  @override
  Future<AppUser?> build() async =>
      const AppUser(id: 1, name: 'Ada Lovelace', email: 'ada@example.com', packageName: 'Pro', numTokens: 9400);
}

class _FakeReactProjects extends ReactProjectsController {
  @override
  Future<ReactProjectsLoad> build() async => ReactProjectsLoad(cards: [
        CardProject.reactWeb(reactSiteType,
            {'slug': 'acme', 'name': 'Acme Bakery', 'published': true, 'address': 'acme.woxelo.site'}),
        CardProject.reactWeb(reactFunnelType, {'slug': 'launch', 'name': 'Launch Funnel', 'status': 'building'}),
        CardProject.reactApp({'slug': 'app', 'name': 'Shop App'}),
      ], errors: [
        'Could not load your converted apps.',
      ]);
}

class _FakeWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async {
    const w = Workspace(id: 7, name: "Macrid's Workspace");
    return const WorkspacesState(list: [w], active: w);
  }
}

class _FakeLiveChat extends LiveChatPeekController {
  @override
  LiveChatStats build() => const LiveChatStats(total: 140, unread: 120, open: 3);

  @override
  Future<void> poll() async {}
}

/// pumpAndSettle never settles here: the focused field's cursor blinks and
/// the "Building" pill spins for as long as they are on screen.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpApp(WidgetTester tester, AuthController Function() auth, {Size size = const Size(1360, 860)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      authControllerProvider.overrideWith(auth),
      reactProjectsProvider.overrideWith(_FakeReactProjects.new),
      funnelRevenueProvider.overrideWith((ref, slugs) async => r'$1,250'),
      packageFlagsProvider.overrideWith((ref) async => const PackageFlags(canCreateTemplate: true)),
      workspacesProvider.overrideWith(_FakeWorkspaces.new),
      tokenBalanceProvider.overrideWith((ref) async => 9400),
      liveChatPeekProvider.overrideWith(_FakeLiveChat.new),
      announcementsProvider.overrideWith((ref) async => const []),
      integrationsCountProvider.overrideWith((ref) async => 0),
      recentProjectsProvider.overrideWith((ref, limit) async => const []),
      autopilotApiProvider.overrideWithValue(_FakeAutopilots()),
      modeHistoryProvider.overrideWith((ref, mode) async => const []),
      recentDesignsProvider.overrideWith((ref) async => const [
            RecentDesign(name: 'VoltEdge Tech Store', type: 'react_app', webPath: '/react-app-builder/volt'),
          ]),
    ],
    child: const WoxeloApp(),
  ));
  await _settle(tester);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  testWidgets('a signed-out deep link returns there after signing in', (tester) async {
    late _SignsInLater auth;
    await _pumpApp(tester, () => auth = _SignsInLater());
    final router = ProviderScope.containerOf(tester.element(find.byType(WoxeloApp))).read(routerProvider);
    router.go('/templates?type=react_app');
    await _settle(tester);
    expect(router.state.uri.path, '/login');
    expect(router.state.uri.queryParameters['redirect'], '/templates?type=react_app');
    auth.signIn();
    await _settle(tester);
    expect(router.state.uri.toString(), '/templates?type=react_app');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('signed out lands on the login screen', (tester) async {
    await _pumpApp(tester, _SignedOut.new);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);

    // Empty submit shows the field errors from the web form.
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
  });

  testWidgets('login screen fits a narrow window', (tester) async {
    await _pumpApp(tester, _SignedOut.new, size: const Size(960, 640));
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('signed in shows the shell, home and projects', (tester) async {
    await _pumpApp(tester, _SignedIn.new);

    // Frame: sidebar, plan card, recent designs, header, banner.
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('Pro plan'), findsOneWidget);
    expect(find.text('Manage plan and billing'), findsOneWidget);
    expect(find.text('9,400'), findsOneWidget);
    expect(find.text('AI tokens left'), findsOneWidget);
    expect(find.text('Template Builder'), findsOneWidget, reason: 'plan allows templates');
    expect(find.text('RECENT DESIGNS'), findsOneWidget);
    expect(find.text('VoltEdge Tech Store'), findsOneWidget);
    expect(find.text("Macrid's Workspace"), findsOneWidget);
    expect(find.text('99+'), findsOneWidget, reason: 'live chat badge caps at 99+');
    expect(find.textContaining('Skip the manual work'), findsOneWidget, reason: 'no AI integration yet');
    expect(find.text('Where ideas become reality'), findsOneWidget, reason: 'website builder hero');

    // Workspace dropdown opens and lists the workspace.
    await tester.tap(find.text("Macrid's Workspace"));
    await _settle(tester);
    expect(find.text('WORKSPACES'), findsOneWidget);
    await tester.tapAt(const Offset(900, 600));
    await _settle(tester);
    expect(find.text('WORKSPACES'), findsNothing, reason: 'click outside closes it');

    // Banner dismisses.
    await tester.tap(find.byTooltip('Dismiss'));
    await _settle(tester);
    expect(find.textContaining('Skip the manual work'), findsNothing);


    // Navigate to Projects via the sidebar.
    await tester.tap(find.text('Projects').first);
    await _settle(tester);
    expect(find.text('Your projects'), findsOneWidget);
    expect(find.text('Launch Funnel'), findsWidgets);
    expect(find.text('Could not load your converted apps.'), findsOneWidget, reason: 'partial failures surface');
    expect(find.text(r'$1,250'), findsOneWidget, reason: 'funnel revenue stat');

    // Filter by tab.
    await tester.tap(find.text('Sales funnels'));
    await tester.pump();
    expect(find.text('Acme Bakery'), findsNothing);
    expect(find.text('Launch Funnel'), findsWidgets);

    // List view renders too.
    await tester.tap(find.byTooltip('List view'));
    await tester.pump();
    expect(find.byType(ReactProjectsTable), findsOneWidget);

    // A sidebar group expands to show its children.
    await tester.tap(find.text('Tools'));
    await _settle(tester);
    expect(find.text('Live Chat'), findsOneWidget);

    // Autopilot opens natively and flips the rail into its own view; Back returns.
    await tester.tap(find.text('Autopilot'));
    await _settle(tester);
    expect(find.text('Pick up where you left off'), findsOneWidget);
    expect(find.text('All Autopilots'), findsOneWidget);
    await tester.tap(find.byTooltip('Back to menu'));
    await _settle(tester);
    expect(find.text('All Autopilots'), findsNothing);
    expect(find.text('Templates'), findsWidgets);

    // Leave no poll timer running.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shell survives the minimum window size', (tester) async {
    await _pumpApp(tester, _SignedIn.new, size: const Size(960, 640));
    expect(find.text('Ada Lovelace'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
