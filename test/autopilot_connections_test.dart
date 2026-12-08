import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_api.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_chat_screen.dart';
import 'package:woxelo_desktop/features/autopilot/settings/hover_flyout.dart';
import 'package:woxelo_desktop/features/autopilot/settings/panels/app_connections_panel.dart';
import 'package:woxelo_desktop/features/autopilot/settings/panels/communication_channels_panel.dart';
import 'package:woxelo_desktop/features/autopilot/settings/settings_panel.dart';
import 'package:woxelo_desktop/features/autopilot/sidebar_autopilot.dart';
import 'package:woxelo_desktop/features/chat/chat_kit.dart';
import 'package:woxelo_desktop/features/projects/widgets/react_project_card.dart' show SpinIcon;
import 'package:woxelo_desktop/features/settings/billing/plans_api.dart' show openExternalUrlProvider;
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';

// ── Fakes ────────────────────────────────────────────────────────────────────

class _FakeConnectors implements ConnectorsApi {
  final calls = <String>[];
  Map<String, ConnectStatus> statuses = {};
  Completer<void>? statusGate;
  Completer<void>? whatsappGate;
  Completer<void>? disconnectGate;
  ApiException? connectError;
  ApiException? disconnectError;
  ApiException? whatsappError;

  @override
  Future<String> connectUrl(String provider, {required Object autopilotId, String service = '', String? name}) async {
    calls.add('connect|$provider|$autopilotId|$service');
    if (connectError != null) throw connectError!;
    return 'https://consent.example/$provider/$service';
  }

  @override
  Future<ConnectStatus> connectStatus(String provider, {required Object autopilotId}) async {
    calls.add('status|$provider|$autopilotId');
    await statusGate?.future;
    return statuses[provider] ?? ConnectStatus.nothing;
  }

  @override
  Future<void> disconnect(String provider, {required Object autopilotId, String? name}) async {
    calls.add('disconnect|$provider|$autopilotId');
    await disconnectGate?.future;
    if (disconnectError != null) throw disconnectError!;
  }

  @override
  Future<WhatsappPairing> whatsappPairing(Object autopilotId) async {
    calls.add('whatsapp|$autopilotId');
    await whatsappGate?.future;
    if (whatsappError != null) throw whatsappError!;
    return readWhatsappPairing({
      'success': true,
      'connector': {'link_code': 'ABC123', 'send_to': '+15554502120'},
    });
  }
}

/// Answers Dio requests from a script and records them.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.reply);

  final (int, Object?, Map<String, List<String>>) Function(RequestOptions o) reply;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final (status, body, headers) = reply(options);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...headers,
    });
  }

  @override
  void close({bool force = false}) {}
}

class _FakeClient implements ApiClient {
  _FakeClient(_Adapter adapter) : dio = Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = adapter;

  @override
  final Dio dio;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

String _line(RequestOptions o) => '${o.method} ${o.path} q=${jsonEncode(o.queryParameters)} b=${jsonEncode(o.data)}';

// ── Panel harness ────────────────────────────────────────────────────────────

class _Args {
  int closes = 0;
  int pins = 0;
  final prompts = <String>[];

  SettingsPanelArgs build(Object? autopilotId) => SettingsPanelArgs(
        onClose: () => closes++,
        onPin: () => pins++,
        chatSlug: 'superly-7',
        autopilotId: autopilotId,
        sendToChat: (text) {
          prompts.add(text);
          return true;
        },
      );
}

Future<ProviderContainer> _pumpPanel(
  WidgetTester tester, {
  required bool dark,
  required Widget Function(SettingsPanelArgs args) panel,
  required _FakeConnectors fake,
  required _Args args,
  List<String>? opened,
  Object? autopilotId = 7,
  double width = 980,
  Size view = const Size(1400, 900),
  ProviderContainer? container,
  bool wait = true,
}) async {
  tester.view.physicalSize = view;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = container ??
      ProviderContainer(overrides: [
        connectorsApiProvider.overrideWithValue(fake),
        openExternalUrlProvider.overrideWithValue((url) async {
          opened?.add(url);
          return true;
        }),
      ]);
  if (container == null) addTearDown(c.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, height: 800, child: Material(child: panel(args.build(autopilotId)))),
        ),
      ),
    ),
  ));
  if (wait) await _wait(tester);
  return c;
}

Future<void> _wait(WidgetTester tester, [int n = 5]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _inRow(String rowKey, Finder matching) =>
    find.descendant(of: find.byKey(ValueKey(rowKey)), matching: matching);

// ── Sidebar harness (the real rail and chat) ─────────────────────────────────

class _SignedIn extends AuthController {
  @override
  Future<AppUser?> build() async => const AppUser(id: 1, name: 'Ada', email: 'ada@example.com');
}

class _NoWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);
}

class _FakeAutopilots implements AutopilotApi {
  @override
  Future<List<Autopilot>> fetchAll() async => [Autopilot.fromJson({'id': 7, 'name': 'Superly'})!];

  @override
  Future<List<AutopilotMessage>> fetchMessages(Object id) async =>
      const [AutopilotMessage(role: 'assistant', content: 'Hello')];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Future<ProviderContainer> _pumpChat(WidgetTester tester, {required bool dark, required _FakeConnectors fake, List<String>? opened}) async {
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
  final router = GoRouter(initialLocation: '/auto-pilot/superly-7', routes: [
    GoRoute(
      path: '/auto-pilot/:slug',
      builder: (_, s) => page(
        AutopilotChatScreen(key: ValueKey(s.pathParameters['slug']), slug: s.pathParameters['slug']!),
        s.uri.path,
      ),
    ),
  ]);
  addTearDown(router.dispose);
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    authControllerProvider.overrideWith(_SignedIn.new),
    workspacesProvider.overrideWith(_NoWorkspaces.new),
    autopilotApiProvider.overrideWithValue(_FakeAutopilots()),
    connectorsApiProvider.overrideWithValue(fake),
    openExternalUrlProvider.overrideWithValue((url) async {
      opened?.add(url);
      return true;
    }),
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
  await _wait(tester, 10);
  return container;
}

HoverFlyoutState _flyout(WidgetTester tester, String label) =>
    tester.state<HoverFlyoutState>(find.byWidgetPredicate((w) => w is HoverFlyout && w.label == label));

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  group('connectors api', () {
    test('connected ids: per service, account-wide, fallback, deduped providers', () async {
      final answers = {
        'google': ConnectStatus.fromPayload({
          'status': true,
          'connected': true,
          'services': {'gmail': false, 'calendar': true, 'drive': true},
        }),
        'notion': ConnectStatus.fromPayload({'status': true, 'data': {'connected': true}}),
        'outlook': ConnectStatus.fromPayload({'status': true, 'connected': false}),
        'slack': ConnectStatus.fromPayload({'status': false, 'connected': true}),
      };
      expect(connectedIdsFrom(connections, answers), {'google-calendar', 'notion'});
      // No services map: only the provider's own row takes the flag.
      expect(connectedIdsFrom(connections, {'google': const ConnectStatus(connected: true)}), {'google'});
      expect(connectedIdsFrom(channels, {'slack': const ConnectStatus(connected: true)}), {'slack'});
      expect(ConnectStatus.fromPayload({'data': {'services': {'docs': true}}}).services, {'docs': true});
      expect(ConnectStatus.fromPayload('nope').connected, isFalse);

      final fake = _FakeConnectors()..statuses = {'google': answers['google']!, 'notion': answers['notion']!};
      expect(await fetchConnectedIds(fake, autopilotId: 7, rows: connections), {'google-calendar', 'notion'});
      expect(fake.calls, ['status|google|7', 'status|outlook|7', 'status|notion|7', 'status|linear|7', 'status|slack|7']);
      fake.calls.clear();
      await fetchConnectedIds(fake, autopilotId: 7, rows: channels);
      expect(fake.calls, ['status|slack|7'], reason: 'only Slack has a status route among the channels');
      fake.calls.clear();
      expect(await fetchConnectedIds(fake, autopilotId: null, rows: connections), isEmpty);
      expect(fake.calls, isEmpty);
      expect(hasDisconnectEndpoint('google'), isFalse);
      expect(hasDisconnectEndpoint('notion'), isTrue);
      expect(hasStatusEndpoint('telegram'), isFalse);
      expect(connectionPromptFor(connections.last),
          'Connect Intercom to this autopilot — support customers and manage tickets from your app.');
    });

    test('requests: status, disconnect (405 retry, errors), whatsapp, connect', () async {
      var disconnectReply = (405, <String, Object?>{'message': 'no POST'});
      final adapter = _Adapter((o) {
        if (o.path.endsWith('/status')) {
          if (o.queryParameters['autopilot_id'] == 'boom') return (500, {'message': 'down'}, const {});
          return (200, {'status': true, 'connected': true, 'services': {'calendar': true}}, const {});
        }
        if (o.path.endsWith('/disconnect')) {
          if (o.method == 'POST') return (disconnectReply.$1, disconnectReply.$2, const {});
          return (200, {'status': true}, const {});
        }
        if (o.path == whatsappEndpoint) {
          return (200, {
            'success': true,
            'connector': {'link_code': 'VKVUKQ', 'send_to': '+15554502120', 'connect_url': 'https://wa.me/15554502120?text=LINK+VKVUKQ'},
          }, const {});
        }
        if (o.path == '/connectors/google/connect') {
          return (302, null, {'location': ['https://accounts.google.com/o/oauth2/x']});
        }
        return (200, {'status': true, 'auth_url': 'https://api.notion.com/v1/oauth?x=1&amp;y=2'}, const {});
      });
      final api = ConnectorsApi(_FakeClient(adapter));

      final status = await api.connectStatus('google', autopilotId: 7);
      expect(status.services, {'calendar': true});
      expect(_line(adapter.requests.last), 'GET /connectors/google/status q={"autopilot_id":7} b=null');
      expect((await api.connectStatus('google', autopilotId: 'boom')).connected, isFalse, reason: 'never throws');

      adapter.requests.clear();
      await api.disconnect('notion', autopilotId: 7, name: 'Notion');
      expect(adapter.requests.map(_line), [
        'POST /connectors/notion/disconnect q={} b={"autopilot_id":7}',
        'GET /connectors/notion/disconnect q={"autopilot_id":7} b=null',
      ]);

      disconnectReply = (200, {'status': false, 'message': 'Validation failed.', 'errors': {'autopilot_id': ['The autopilot id field is required.']}});
      await expectLater(api.disconnect('slack', autopilotId: 7, name: 'Slack'),
          throwsA(isA<ApiException>().having((e) => e.message, 'message', 'The autopilot id field is required.')));
      disconnectReply = (422, {'message': 'Nope', 'errors': {'a': ['First'], 'b': ['Second']}});
      await expectLater(api.disconnect('slack', autopilotId: 7, name: 'Slack'),
          throwsA(isA<ApiException>().having((e) => e.message, 'message', 'First')));
      disconnectReply = (500, <String, Object?>{});
      await expectLater(api.disconnect('slack', autopilotId: 7, name: 'Slack'),
          throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Could not disconnect Slack')));
      await expectLater(api.disconnect('google', autopilotId: 7), throwsA(isA<ApiException>()));

      adapter.requests.clear();
      final pairing = await api.whatsappPairing(7);
      expect(_line(adapter.requests.single), 'POST /connectors/whatsapp/connect q={} b={"autopilot_id":7}');
      expect(pairing.text, 'LINK VKVUKQ');
      expect(pairing.number, '+15554502120');
      expect(pairing.waLink, 'https://wa.me/15554502120?text=LINK+VKVUKQ');

      adapter.requests.clear();
      expect(await api.connectUrl('google', autopilotId: 7, service: 'calendar'), 'https://accounts.google.com/o/oauth2/x');
      expect(await api.connectUrl('notion', autopilotId: 7), 'https://api.notion.com/v1/oauth?x=1&y=2');
      expect(adapter.requests.map(_line), [
        'POST /connectors/google/connect q={} b={"autopilot_id":7,"service":"calendar"}',
        'GET /connectors/notion/connect q={"autopilot_id":7} b=null',
      ]);
    });
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    // ── App Connections ──────────────────────────────────────────────────────

    testWidgets('app connections: checking, then connected states ($mode)', (tester) async {
      final fake = _FakeConnectors()
        ..statusGate = Completer<void>()
        ..statuses = {
          'google': const ConnectStatus(connected: true, services: {'gmail': false, 'calendar': true}),
          'notion': const ConnectStatus(connected: true),
        };
      final args = _Args();
      await _pumpPanel(tester, dark: dark, panel: (a) => AppConnectionsPanel(args: a), fake: fake, args: args);

      expect(find.text('App Connections'), findsOneWidget);
      expect(find.text('Connect the apps your agent works with'), findsOneWidget);
      for (final c in connections) {
        expect(find.text(c.name), findsOneWidget);
        expect(find.text(c.detail), findsOneWidget);
      }
      // Checking: every row with a status route spins; only Intercom offers Connect.
      expect(find.text('Connect'), findsOneWidget);
      expect(_inRow('connection-intercom', find.text('Connect')), findsOneWidget);
      expect(find.byType(SpinIcon), findsNWidgets(9));
      // Two across at this viewport.
      expect(tester.getTopLeft(find.text('Google')).dy, tester.getTopLeft(find.text('Google Calendar')).dy);

      fake.statusGate!.complete();
      await _wait(tester);
      expect(find.byType(SpinIcon), findsNothing);
      expect(_inRow('connection-google-calendar', find.text('Connected')), findsOneWidget);
      expect(_inRow('connection-notion', find.text('Connected')), findsOneWidget);
      expect(_inRow('connection-google', find.text('Connect')), findsOneWidget, reason: 'gmail is not part of the grant');
      expect(find.text('Connect'), findsNWidgets(8));

      // A connected Google row is a state: no click, no hover swap.
      await tester.tap(find.text('Google Calendar'));
      await _wait(tester, 2);
      expect(fake.calls.where((c) => c.startsWith('connect')), isEmpty);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text('Google Calendar')));
      await tester.pump();
      expect(find.text('Disconnect'), findsNothing);
      // Notion's is a toggle: "Disconnect" under the pointer.
      await mouse.moveTo(tester.getCenter(find.text('Notion')));
      await tester.pump();
      expect(_inRow('connection-notion', find.text('Disconnect')), findsOneWidget);
      expect(find.bySemanticsLabel('Disconnect Notion'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('app connections: connect waits for the browser, then closes ($mode)', (tester) async {
      final fake = _FakeConnectors();
      final args = _Args();
      final opened = <String>[];
      await _pumpPanel(tester, dark: dark, panel: (a) => AppConnectionsPanel(args: a), fake: fake, args: args, opened: opened);

      await tester.tap(find.text('Google Slides'));
      await tester.pump();
      await tester.pump();
      expect(fake.calls.last, 'connect|google|7|slides');
      expect(opened, ['https://consent.example/google/slides']);
      expect(args.pins, 1, reason: 'held open while the consent screen is up');
      expect(_inRow('connection-google-slides', find.text('Connecting')), findsOneWidget);
      // A second connect while one is in flight does nothing.
      await tester.tap(find.text('Outlook'));
      await tester.pump();
      expect(fake.calls.where((c) => c.startsWith('connect')), hasLength(1));

      // Away in the browser, then back: done.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 6));
      expect(_inRow('connection-google-slides', find.text('Connecting')), findsOneWidget, reason: 'still away');
      expect(args.closes, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(args.closes, 1);
      expect(find.text('Connecting'), findsNothing);

      // The window never lost focus: the grace period ends the wait.
      await tester.tap(find.text('Linear'));
      await tester.pump();
      await tester.pump();
      expect(fake.calls.last, 'connect|linear|7|');
      expect(_inRow('connection-linear', find.text('Connecting')), findsOneWidget);
      await tester.pump(AppConnectionsPanel.browserHandoffGrace);
      await tester.pump();
      expect(args.closes, 2);
      expect(find.text('Connecting'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('app connections: failure toasts, Intercom asks the agent, no autopilot ($mode)', (tester) async {
      final fake = _FakeConnectors()..connectError = const ApiException('The autopilot id field is required.');
      final args = _Args();
      final opened = <String>[];
      await _pumpPanel(tester, dark: dark, panel: (a) => AppConnectionsPanel(args: a), fake: fake, args: args, opened: opened);

      await tester.tap(find.text('Notion'));
      await _wait(tester, 2);
      expect(fake.calls.last, 'connect|notion|7|');
      expect(find.text('The autopilot id field is required.'), findsOneWidget);
      expect(opened, isEmpty);
      expect(args.closes, 0, reason: 'a failure keeps the panel open');
      expect(_inRow('connection-notion', find.text('Connect')), findsOneWidget);

      await tester.tap(find.text('Intercom'));
      await tester.pump();
      expect(args.prompts, ['Connect Intercom to this autopilot — support customers and manage tickets from your app.']);
      expect(args.closes, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('app connections: no autopilot means no status and a guard ($mode)', (tester) async {
      final fake = _FakeConnectors();
      final args = _Args();
      await _pumpPanel(tester, dark: dark, panel: (a) => AppConnectionsPanel(args: a), fake: fake, args: args, autopilotId: null);
      expect(fake.calls, isEmpty);
      expect(find.byType(SpinIcon), findsNothing);
      expect(find.text('Connect'), findsNWidgets(10));
      await tester.tap(find.text('Google'));
      await _wait(tester, 2);
      expect(find.text('Open an autopilot first — a connection is granted to an agent.'), findsOneWidget);
      expect(fake.calls, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('app connections: disconnect, success and failure ($mode)', (tester) async {
      final fake = _FakeConnectors()
        ..disconnectGate = Completer<void>()
        ..statuses = {
          'notion': const ConnectStatus(connected: true),
          'outlook': const ConnectStatus(connected: true),
        };
      final args = _Args();
      await _pumpPanel(tester, dark: dark, panel: (a) => AppConnectionsPanel(args: a), fake: fake, args: args);
      expect(find.text('Connected'), findsNWidgets(2));

      await tester.tap(find.text('Notion'));
      await tester.pump();
      expect(fake.calls.last, 'disconnect|notion|7');
      expect(_inRow('connection-notion', find.text('Disconnecting')), findsOneWidget);
      fake.disconnectGate!.complete();
      await _wait(tester, 2);
      expect(find.text('Notion disconnected'), findsOneWidget);
      expect(_inRow('connection-notion', find.text('Connect')), findsOneWidget);
      expect(args.closes, 0, reason: 'a disconnect keeps the panel open');
      expect(fake.calls.where((c) => c.startsWith('status')), hasLength(5), reason: 'nothing re-fetched');

      fake.disconnectError = const ApiException('Could not disconnect Outlook');
      await tester.tap(find.text('Outlook'));
      await _wait(tester); // the previous toast animates out first
      expect(find.text('Could not disconnect Outlook'), findsOneWidget);
      expect(_inRow('connection-outlook', find.text('Connected')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('app connections: one column below lg ($mode)', (tester) async {
      final fake = _FakeConnectors();
      await _pumpPanel(tester,
          dark: dark,
          panel: (a) => AppConnectionsPanel(args: a),
          fake: fake,
          args: _Args(),
          width: 700,
          view: const Size(1000, 1200));
      expect(tester.getTopLeft(find.text('Google Calendar')).dy, greaterThan(tester.getTopLeft(find.text('Google')).dy));
      expect(tester.takeException(), isNull);
    });

    // ── Communication Channels ───────────────────────────────────────────────

    testWidgets('channels: rows, coming soon, slack checking then connected ($mode)', (tester) async {
      final fake = _FakeConnectors()
        ..statusGate = Completer<void>()
        ..statuses = {'slack': const ConnectStatus(connected: true)};
      final args = _Args();
      await _pumpPanel(tester,
          dark: dark, panel: (a) => CommunicationChannelsPanel(args: a), fake: fake, args: args, width: 640);
      expect(find.text('Communication Channels'), findsOneWidget);
      expect(find.text('Reach your agent from the apps you already use'), findsOneWidget);
      for (final c in channels) {
        expect(find.text(c.name), findsOneWidget);
        expect(find.text(c.detail), findsOneWidget);
      }
      expect(find.text('Coming soon'), findsOneWidget);
      expect(find.text('Install'), findsNothing);
      expect(_inRow('channel-slack', find.text('Checking')), findsOneWidget);
      expect(find.text('Connect'), findsNWidgets(2));
      expect(fake.calls, ['status|slack|7']);

      fake.statusGate!.complete();
      await _wait(tester);
      expect(_inRow('channel-slack', find.text('Connected')), findsOneWidget);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(_inRow('channel-slack', find.text('Connected'))));
      await tester.pump();
      expect(_inRow('channel-slack', find.text('Disconnect')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('channels: slack disconnect and telegram link ($mode)', (tester) async {
      final fake = _FakeConnectors()..statuses = {'slack': const ConnectStatus(connected: true)};
      final args = _Args();
      final opened = <String>[];
      await _pumpPanel(tester,
          dark: dark,
          panel: (a) => CommunicationChannelsPanel(args: a),
          fake: fake,
          args: args,
          opened: opened,
          width: 640);

      await tester.tap(_inRow('channel-slack', find.text('Connected')));
      await _wait(tester, 2);
      expect(fake.calls.last, 'disconnect|slack|7');
      expect(find.text('Slack Bot disconnected'), findsOneWidget);
      expect(_inRow('channel-slack', find.text('Connect')), findsOneWidget);
      expect(args.closes, 0);

      await tester.tap(_inRow('channel-telegram', find.text('Connect')));
      await _wait(tester, 2);
      expect(fake.calls.last, 'connect|telegram|7|');
      expect(opened, ['https://consent.example/telegram/']);
      expect(args.closes, 1);

      fake.connectError = const ApiException('Slack said no');
      await tester.tap(_inRow('channel-slack', find.text('Connect')));
      await _wait(tester); // the previous toast animates out first
      expect(fake.calls.last, 'connect|slack|7|');
      expect(find.text('Slack said no'), findsOneWidget);
      expect(args.closes, 1, reason: 'a failure keeps the panel open');
      expect(tester.takeException(), isNull);
    });

    testWidgets('channels: whatsapp pairing code, pinned ($mode)', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final fake = _FakeConnectors()..whatsappGate = Completer<void>();
      final args = _Args();
      final opened = <String>[];
      await _pumpPanel(tester,
          dark: dark,
          panel: (a) => CommunicationChannelsPanel(args: a),
          fake: fake,
          args: args,
          opened: opened,
          width: 640);

      await tester.tap(_inRow('channel-whatsapp', find.text('Connect')));
      await tester.pump();
      expect(args.pins, 1, reason: 'pinned before the request');
      expect(_inRow('channel-whatsapp', find.text('Getting code')), findsOneWidget);
      fake.whatsappGate!.complete();
      await _wait(tester, 2);
      expect(fake.calls.last, 'whatsapp|7');
      expect(find.text('LINK ABC123'), findsOneWidget);
      expect(find.text('+15554502120', findRichText: true), findsNothing);
      expect(find.textContaining('+15554502120', findRichText: true), findsOneWidget);
      expect(args.closes, 0, reason: 'the code stays on screen');

      await tester.tap(find.text('Copy'));
      await _wait(tester, 2);
      expect(copied, 'LINK ABC123');
      await tester.tap(find.text('Open WhatsApp'));
      await _wait(tester, 2);
      expect(opened, ['https://wa.me/15554502120?text=LINK%20ABC123']);
      await tester.tap(find.text('Done'));
      await _wait(tester, 2);
      expect(find.text('LINK ABC123'), findsNothing);

      fake.whatsappError = const ApiException('No code today');
      await tester.tap(_inRow('channel-whatsapp', find.text('Connect')));
      await _wait(tester, 2);
      expect(find.text('No code today'), findsOneWidget);
      expect(find.text('LINK ABC123'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('channels: whatsapp with no autopilot ($mode)', (tester) async {
      final fake = _FakeConnectors();
      final args = _Args();
      await _pumpPanel(tester,
          dark: dark,
          panel: (a) => CommunicationChannelsPanel(args: a),
          fake: fake,
          args: args,
          autopilotId: null,
          width: 640);
      expect(find.text('Checking'), findsNothing);
      await tester.tap(_inRow('channel-whatsapp', find.text('Connect')));
      await _wait(tester, 2);
      expect(find.text('Open an autopilot first — a channel is paired to an agent.'), findsOneWidget);
      expect(fake.calls, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('channels: a bus request is consumed exactly once ($mode)', (tester) async {
      final fake = _FakeConnectors();
      final args = _Args();
      final opened = <String>[];
      final container = ProviderContainer(overrides: [
        connectorsApiProvider.overrideWithValue(fake),
        openExternalUrlProvider.overrideWithValue((url) async {
          opened.add(url);
          return true;
        }),
      ]);
      addTearDown(container.dispose);
      final show = ValueNotifier(true);
      addTearDown(show.dispose);

      // Published before the panel mounts: claimed on open.
      container.read(channelConnectBusProvider.notifier).publish('whatsapp');
      await _pumpPanel(tester,
          dark: dark,
          panel: (a) => ValueListenableBuilder<bool>(
                valueListenable: show,
                builder: (_, on, _) => on ? CommunicationChannelsPanel(args: a) : const SizedBox(),
              ),
          fake: fake,
          args: args,
          width: 640,
          container: container);
      expect(fake.calls.where((c) => c.startsWith('whatsapp')), ['whatsapp|7']);
      expect(container.read(channelConnectBusProvider), isNull);
      expect(find.text('LINK ABC123'), findsOneWidget);

      // Remounting does not fire it again.
      show.value = false;
      await _wait(tester, 2);
      show.value = true;
      await _wait(tester, 2);
      expect(fake.calls.where((c) => c.startsWith('whatsapp')), hasLength(1));

      // A request arriving while open is pressed too.
      container.read(channelConnectBusProvider.notifier).publish('telegram');
      await _wait(tester, 2);
      expect(fake.calls.last, 'connect|telegram|7|');
      expect(opened, ['https://consent.example/telegram/']);
      expect(args.closes, 1);
      expect(container.read(channelConnectBusProvider), isNull);
      expect(tester.takeException(), isNull);
    });

    // ── Through the real rail ────────────────────────────────────────────────

    testWidgets('chat chip publishes; the rail pins Channels and shows the code ($mode)', (tester) async {
      final fake = _FakeConnectors();
      await _pumpChat(tester, dark: dark, fake: fake);
      await tester.tap(find.byTooltip('Connect WhatsApp'));
      await _wait(tester, 3);
      expect(_flyout(tester, 'Communication Channels').isPinned, isTrue);
      expect(find.text('LINK ABC123'), findsOneWidget);
      // Past the fallback delay: the panel had it, so nothing ran inline.
      await _wait(tester, 10);
      expect(fake.calls.where((c) => c.startsWith('whatsapp')), ['whatsapp|7']);
      expect(find.byType(ChannelPairingDialog), findsNothing);
      // Hover elsewhere does not close a pinned code.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(1300, 850));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('LINK ABC123'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('LINK ABC123'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('telegram chip connects through the panel ($mode)', (tester) async {
      final fake = _FakeConnectors();
      final opened = <String>[];
      await _pumpChat(tester, dark: dark, fake: fake, opened: opened);
      await tester.tap(find.byTooltip('Connect Telegram'));
      await _wait(tester, 10);
      expect(fake.calls.where((c) => c.startsWith('connect')), ['connect|telegram|7|']);
      expect(opened, ['https://consent.example/telegram/']);
      expect(_flyout(tester, 'Communication Channels').isOpen, isFalse, reason: 'closes once the link is open');
      expect(tester.takeException(), isNull);
    });

    testWidgets('app connections from the rail ask status for the open autopilot ($mode)', (tester) async {
      final fake = _FakeConnectors()..statuses = {'linear': const ConnectStatus(connected: true)};
      await _pumpChat(tester, dark: dark, fake: fake);
      await tester.tap(find.text('App Connections'));
      await _wait(tester, 3);
      expect(find.text('Connect the apps your agent works with'), findsOneWidget);
      expect(fake.calls.where((c) => c.startsWith('status')).toSet(),
          {'status|google|7', 'status|outlook|7', 'status|notion|7', 'status|linear|7', 'status|slack|7'});
      expect(_inRow('connection-linear', find.text('Connected')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
