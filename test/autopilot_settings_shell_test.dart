import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_api.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_chat_screen.dart';
import 'package:woxelo_desktop/features/autopilot/settings/app_icon.dart';
import 'package:woxelo_desktop/features/autopilot/settings/hover_flyout.dart';
import 'package:woxelo_desktop/features/autopilot/settings/settings_panel.dart';
import 'package:woxelo_desktop/features/autopilot/settings/settings_section.dart';
import 'package:woxelo_desktop/features/autopilot/sidebar_autopilot.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';

class _SignedIn extends AuthController {
  @override
  Future<AppUser?> build() async => const AppUser(id: 1, name: 'Ada', email: 'ada@example.com');
}

class _NoWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);
}

class _FakeApi implements AutopilotApi {
  @override
  Future<List<Autopilot>> fetchAll() async => [Autopilot.fromJson({'id': 7, 'name': 'Superly'})!];

  @override
  Future<List<AutopilotMessage>> fetchMessages(Object id) async =>
      const [AutopilotMessage(role: 'assistant', content: 'Hello')];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Future<(GoRouter, ProviderContainer)> _pump(WidgetTester tester, {required bool dark, String at = '/auto-pilot/superly-7'}) async {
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
    GoRoute(path: '/auto-pilot/all', builder: (_, s) => page(const Text('ALL'), s.uri.path)),
    GoRoute(
      path: '/auto-pilot/:slug',
      builder: (_, s) => page(
        AutopilotChatScreen(
          key: ValueKey(s.pathParameters['slug']),
          slug: s.pathParameters['slug']!,
          prompt: s.uri.queryParameters['prompt'],
        ),
        s.uri.path,
      ),
    ),
  ]);
  addTearDown(router.dispose);
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    authControllerProvider.overrideWith(_SignedIn.new),
    workspacesProvider.overrideWith(_NoWorkspaces.new),
    autopilotApiProvider.overrideWithValue(_FakeApi()),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      routerConfig: router,
    ),
  ));
  await _wait(tester);
  return (router, container);
}

Future<void> _wait(WidgetTester tester, [int n = 10]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _pending = 'This panel is not built yet.';

HoverFlyoutState _flyout(WidgetTester tester, String label) =>
    tester.state<HoverFlyoutState>(find.byWidgetPredicate((w) => w is HoverFlyout && w.label == label));

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('slug, id and the request bus', () {
    expect(openChatSlug('/auto-pilot/superly-7'), 'superly-7');
    expect(openChatSlug('/auto-pilot/all'), isNull);
    expect(openChatSlug('/auto-pilot'), isNull);
    expect(openChatSlug('/auto-pilot/a%20b-3'), 'a b-3');
    final agents = [Autopilot.fromJson({'id': 7, 'name': 'Superly', 'slug': 'super'})!];
    expect(openAutopilotId('super', agents), 7);
    expect(openAutopilotId('renamed-7', agents), '7');
    expect(openAutopilotId('no-digits', agents), isNull);
    expect(settingsSections.map((s) => s.label), [
      'Guidance Hub',
      'App Connections',
      'Team Space',
      'Your Preferences',
      'Communication Channels',
      'Workflow Automation',
    ]);
    expect(settingsSections.first.width(1400), 980);
    expect(settingsSections.first.width(1000), 700);

    final c = ProviderContainer();
    addTearDown(c.dispose);
    final bus = c.read(channelConnectBusProvider.notifier);
    bus.publish('whatsapp');
    final first = c.read(channelConnectBusProvider)!;
    expect(first.channelId, 'whatsapp');
    expect(bus.consume()!.id, first.id);
    expect(bus.consume(), isNull, reason: 'consumed once');
    bus.publish('telegram');
    expect(c.read(channelConnectBusProvider)!.id, greaterThan(first.id));
    expect(AppIcon.hasMark('gmail'), isTrue);
    expect(AppIcon.hasMark('github'), isTrue);
    expect(AppIcon.hasMark('nope'), isFalse);
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('settings group only on a chat ($mode)', (tester) async {
      final (router, _) = await _pump(tester, dark: dark);
      expect(find.text('SETTINGS'), findsOneWidget);
      expect(find.text('Guidance Hub'), findsOneWidget);
      router.go('/auto-pilot/all');
      await _wait(tester);
      expect(find.text('SETTINGS'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hover opens, leaving closes; click pins ($mode)', (tester) async {
      await _pump(tester, dark: dark);
      // .first: the open panel's title repeats the label; the row comes first.
      final row = find.text('Your Preferences').first;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(900, 800));
      await mouse.moveTo(tester.getCenter(row));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(_pending), findsNothing, reason: 'the 90 ms open delay');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text(_pending), findsOneWidget);
      // Leave the row and the card: closes after 180 ms.
      await mouse.moveTo(const Offset(900, 800));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(_pending), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      expect(find.text(_pending), findsNothing);

      // Click pins: leaving no longer closes; Escape does.
      await tester.tap(row);
      await tester.pump();
      expect(_flyout(tester, 'Your Preferences').isPinned, isTrue);
      await mouse.moveTo(const Offset(900, 800));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(_pending), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text(_pending), findsNothing);

      // Pinned again; a click outside closes it.
      await tester.tap(row);
      await tester.pump();
      await tester.tapAt(const Offset(1300, 450));
      await tester.pump();
      expect(find.text(_pending), findsNothing);

      // The panel's ✕ closes it; a second click on the row also does.
      await tester.tap(row);
      await tester.pump();
      await tester.tap(find.byTooltip('Close Your Preferences'));
      await tester.pump();
      expect(find.text(_pending), findsNothing);
      await tester.tap(row);
      await tester.pump();
      await tester.tap(row);
      await tester.pump();
      expect(find.text(_pending), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('one pinned at a time ($mode)', (tester) async {
      await _pump(tester, dark: dark);
      await tester.tap(find.text('Your Preferences'));
      await tester.pump();
      await tester.tap(find.text('Team Space').first);
      await tester.pump();
      expect(_flyout(tester, 'Your Preferences').isOpen, isFalse);
      expect(_flyout(tester, 'Team Space').isPinned, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a channel request pins the Channels panel ($mode)', (tester) async {
      final (_, container) = await _pump(tester, dark: dark);
      // Collapse the group first: the request reopens it.
      await tester.tap(find.text('SETTINGS'));
      await tester.pump();
      expect(find.text('Guidance Hub'), findsNothing);
      container.read(channelConnectBusProvider.notifier).publish('whatsapp');
      await _wait(tester, 3);
      expect(find.text('Guidance Hub'), findsOneWidget);
      expect(_flyout(tester, 'Communication Channels').isPinned, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('sendToChat stages text in the open chat ($mode)', (tester) async {
      final (router, _) = await _pump(tester, dark: dark);
      // What a panel's sendToChat does.
      router.go('/auto-pilot/superly-7?prompt=${Uri.encodeQueryComponent('Connect my Gmail')}');
      await _wait(tester);
      final composer = tester.widget<TextField>(find.byType(TextField).last);
      expect(composer.controller!.text, 'Connect my Gmail');
      expect(tester.takeException(), isNull);
    });
  }
}
