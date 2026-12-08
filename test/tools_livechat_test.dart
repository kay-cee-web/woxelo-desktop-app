import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/tools/livechat/chat_widgets_screen.dart';
import 'package:woxelo_desktop/features/tools/livechat/livechat_api.dart';
import 'package:woxelo_desktop/features/tools/livechat/livechat_code_screen.dart';
import 'package:woxelo_desktop/features/tools/livechat/livechat_help_vault_screen.dart';
import 'package:woxelo_desktop/features/tools/livechat/livechat_html.dart';
import 'package:woxelo_desktop/features/tools/livechat/livechat_messages_screen.dart';
import 'package:woxelo_desktop/features/tools/livechat/livechat_screen.dart';
import 'package:woxelo_desktop/features/tools/livechat/livechat_settings_screen.dart';
import 'package:woxelo_desktop/features/tools/livechat/livechat_widget_preview.dart';

class _Unsorted extends _FakeApi {
  @override
  Future<List<HelpFaq>> fetchHelpCollections(Object? livechatId) async => [
        for (final (id, title, order) in [(3, 'Question C', 3), (1, 'Question A', 1), (2, 'Question B', 2)])
          HelpFaq.fromJson({'id': id, 'title': title, 'description': 'x', 'category': 'General', 'order_id': order}),
      ];
}

class _FakeApi implements LiveChatApi {
  final deleted = <Object?>[];
  final created = <Map<String, Object?>>[];
  final updated = <(Object?, Map<String, Object?>)>[];
  final stored = <Map<String, String>>[];
  final sentInstructions = <String>[];
  final helpDeleted = <Object?>[];
  final swaps = <(Object?, Object?)>[];
  final closed = <Map<String, Object?>>[];

  static final _now = DateTime.now().toUtc().toIso8601String();

  @override
  Future<LiveChatList> fetchLiveChats() async => LiveChatList(
        widgets: [
          LiveChatWidget.fromJson(const {
            'id': 1,
            'name': 'Acme Support',
            'email': 'help@acme.com',
            'website_url': 'https://acme.com',
            'api_key': 'abc123',
            'status': 1,
            'created_at': '2026-11-20T10:00:00Z',
          }),
          LiveChatWidget.fromJson(const {
            'id': 2,
            'name': 'Beta Desk',
            'email': 'beta@desk.io',
            'website_url': 'https://desk.io',
            'api_key': 'def456',
            'status': 0,
            'created_at': '2026-10-02T10:00:00Z',
          }),
        ],
        websites: const [],
      );

  @override
  Future<Map<String, dynamic>> messageCount({Object? livechatId}) async => livechatId == null
      ? {
          'status': true,
          'data': {
            'by_livechat': [
              {'livechat_id': 1, 'unread_messages': 3, 'total_messages': 10, 'open_chats': 1},
            ],
          },
        }
      : {
          'status': true,
          'data': {'unread_messages': 2, 'total_messages': 7, 'open_chats': 1},
        };

  @override
  Future<void> deleteLiveChat(Object? id) async => deleted.add(id);

  @override
  Future<void> createLiveChat(Map<String, Object?> payload) async => created.add(payload);

  @override
  Future<void> updateLiveChat(Object? id, Map<String, Object?> payload) async => updated.add((id, payload));

  @override
  Future<Map<String, dynamic>?> fetchLiveChat(Object? id) async => {
        'id': 1,
        'name': 'Acme Support',
        'email': 'help@acme.com',
        'api_key': 'abc123',
        'data_settings': jsonEncode([
          {'name': 'color', 'value': '#ff0000'},
          {'name': 'horizontal_offset', 'value': '0'},
          {'name': 'Enable-Quick-Responses', 'value': 'on'},
          {'name': 'quickresponse-mainMessage', 'value': 'Welcome!'},
          {'name': 'quick_response_data', 'value': '{"message":"Welcome!","replies":["Yes","Book a call"]}'},
          {'name': 'Show-widget-Domain', 'value': 'on'},
          {'name': 'url_include_list', 'value': 'acme.com,shop.acme.com'},
        ]),
      };

  @override
  Future<void> sendInstructions({required String email, required String installationCode}) async =>
      sentInstructions.add(email);

  @override
  Future<List<HelpFaq>> fetchHelpCollections(Object? livechatId) async => [
        HelpFaq.fromJson(const {
          'id': 11,
          'title': 'What do you offer?',
          'description': '<p>We offer <strong>live chat</strong>.</p><ul><li><p>Fast</p></li></ul>',
          'category': 'General',
          'order_id': 1,
        }),
        HelpFaq.fromJson(const {
          'id': 12,
          'title': 'How do I install it?',
          'description': '<p>Paste the code</p>',
          'category': null,
          'order_id': 2,
        }),
      ];

  @override
  Future<void> createHelpCollection(Object? livechatId, Map<String, Object?> body) async => created.add(body);

  @override
  Future<void> updateHelpCollection(Object? faqId, Map<String, Object?> body) async => updated.add((faqId, body));

  @override
  Future<void> deleteHelpCollection(Object? faqId) async => helpDeleted.add(faqId);

  @override
  Future<void> swapHelpOrder({required Object? livechatId, required Object? fromOrderId, required Object? toOrderId}) async =>
      swaps.add((fromOrderId, toOrderId));

  @override
  Future<List<LcSession>> fetchSessions(Object? livechatId) async => [
        LcSession({
          'id': 5,
          'status': 1,
          'flag': 'US',
          'country': 'United States',
          'visitor_id': 'v-1',
          'website_url': 'https://acme.com',
          'session_ref': 'ref-5',
          'last_message': {
            'session_ref': 'ref-5',
            'session_name': 'Jane',
            'message': 'Hello there',
            'sender': 'visitor',
            'is_read': 0,
            'created_at': _now,
          },
        }),
        LcSession({
          'id': 6,
          'status': 0,
          'visitor_id': 'v-2',
          'session_ref': 'ref-6',
          'created_at': '2026-11-01T10:00:00Z',
        }),
      ];

  @override
  Future<List<LcMessage>> fetchMessages(Object? livechatId, String sessionRef) async => [
        LcMessage.fromJson({
          'id': 100,
          'message': 'Hello there, see https://acme.com.',
          'sender': 'visitor',
          'session_name': 'Jane',
          'created_at': _now,
        }),
        LcMessage.fromJson({'id': 101, 'message': 'Hi Jane!', 'sender': 'user', 'is_read': 1, 'created_at': _now}),
        LcMessage.fromJson({
          'id': 102,
          'message': null,
          'file': '["https://cdn.acme.com/files/report.pdf"]',
          'sender': 'visitor',
          'created_at': _now,
        }),
      ];

  @override
  Future<void> storeMessage(Map<String, String> fields, List<String> filePaths) async => stored.add(fields);

  @override
  Future<void> editMessage(Object mid, Map<String, Object?> body) async {}

  @override
  Future<void> deleteMessage(Object mid, Map<String, Object?> body) async {}

  @override
  Future<void> closeSession(Map<String, Object?> body) async => closed.add(body);

  @override
  Future<String> aiReply(String transcript) async => 'Happy to help!';
}

Future<void> _pump(WidgetTester tester, Widget screen, {required bool dark, required _FakeApi api}) async {
  tester.view.physicalSize = const Size(1360, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      liveChatApiProvider.overrideWithValue(api),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(body: screen),
    ),
  ));
  await _wait(tester);
}

/// pumpAndSettle never settles (spinners, pulses, cursors): pump 10 × 100ms.
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _done(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('widget list: grid, table, modal, delete ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, const LiveChatScreen(), dark: dark, api: api);

      expect(find.text('Live Chat Widget Management'), findsOneWidget);
      expect(find.text('Acme Support'), findsOneWidget);
      expect(find.text('Beta Desk'), findsOneWidget);
      expect(find.text('3 unread'), findsOneWidget);
      expect(find.text('No messages'), findsOneWidget);
      expect(find.text('November 20, 2026'), findsOneWidget);
      expect(find.text('Showing 1 to 2 of 2 entries'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Search filters, then the status dropdown.
      await tester.enterText(find.byType(TextField).first, 'beta');
      await _wait(tester);
      expect(find.text('Acme Support'), findsNothing);
      await tester.enterText(find.byType(TextField).first, '');
      await _wait(tester);
      await tester.tap(find.text('Widget Status'));
      await _wait(tester);
      await tester.tap(find.text('Inactive').first);
      await _wait(tester);
      expect(find.text('Status: Inactive'), findsOneWidget);
      expect(find.text('Acme Support'), findsNothing);
      await tester.tap(find.text('Status: Inactive'));
      await _wait(tester);
      await tester.tap(find.text('All'));
      await _wait(tester);

      // Card menu → Delete.
      await tester.tap(find.byTooltip('Actions').first);
      await _wait(tester);
      expect(find.text('Code / Embed'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await _wait(tester);
      expect(find.text('Delete Widget'), findsWidgets);
      expect(find.textContaining('"Acme Support"', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Delete Widget').last);
      await _wait(tester);
      expect(api.deleted, [1]);
      expect(find.text('Widget deleted'), findsOneWidget);

      // Table view, select all, sort.
      await tester.tap(find.byTooltip('List view'));
      await _wait(tester);
      expect(find.text('DATE CREATED'), findsOneWidget);
      await tester.tap(find.byTooltip('Select all on this page'));
      await _wait(tester);
      expect(find.text('Delete 2 selected'), findsOneWidget);
      await tester.tap(find.text('NAME'));
      await _wait(tester);
      expect(tester.takeException(), isNull);

      // Create modal: validation, then Esc.
      await tester.tap(find.text('Create Livechat Widget'));
      await _wait(tester);
      expect(find.textContaining('Comprehensive Visitor Engagement'), findsOneWidget);
      await tester.ensureVisible(find.text('Create'));
      await tester.pump();
      await tester.tap(find.text('Create'));
      await _wait(tester);
      expect(find.text('Please enter or select a website URL.'), findsOneWidget);
      expect(api.created, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.textContaining('Comprehensive Visitor Engagement'), findsNothing);
      await _done(tester);
    });

    testWidgets('installation code + send instructions ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, const LiveChatCodeScreen(id: '1'), dark: dark, api: api);

      expect(find.text('Installation Code'), findsOneWidget);
      expect(find.text('Your widget is ready!'), findsOneWidget);
      expect(find.textContaining('data-widget="abc123"'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Copy to Clipboard'));
      await _wait(tester);
      expect(find.text('Copied!'), findsOneWidget);
      expect(find.text('Code copied to clipboard'), findsOneWidget);

      await tester.tap(find.text('Send Instructions'));
      await _wait(tester);
      expect(find.text('Send Instruction Guide'), findsOneWidget);
      expect(find.text('help@acme.com'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Send'));
      await _wait(tester);
      expect(api.sentInstructions, ['help@acme.com']);
      expect(find.text('Send Instruction Guide'), findsNothing);

      await tester.tap(find.text('Send Instructions'));
      await _wait(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Send Instruction Guide'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await _done(tester);
    });

    testWidgets('widget settings: tabs, preview, save ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, const LiveChatSettingsScreen(id: '1'), dark: dark, api: api);

      expect(find.text('Customize Your Widget'), findsOneWidget);
      expect(find.text('Choose Widget Color'), findsOneWidget);
      expect(find.text('#ff0000'), findsOneWidget);
      expect(find.text('Hi there'), findsOneWidget);
      expect(find.text('New Conversation'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Features'));
      await _wait(tester);
      expect(find.text('Hide on Desktop'), findsOneWidget);
      expect(find.text('Enabled'), findsWidgets);
      await tester.ensureVisible(find.text('Hide on Desktop'));
      await tester.pump();
      await tester.tap(find.text('Hide on Desktop'));
      await _wait(tester);
      expect(find.text('Disabled'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Next Step'));
      await tester.pump();
      await tester.tap(find.text('Next Step'));
      await _wait(tester);
      expect(find.text('Enable Quick Responses'), findsOneWidget);
      expect(find.text('Book a call'), findsOneWidget);
      expect(find.text('Immediately'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Finish'));
      await tester.pump();
      await tester.tap(find.text('Finish'));
      await _wait(tester);
      expect(find.text('shop.acme.com'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Update Settings'));
      await tester.pump();
      await tester.tap(find.text('Update Settings'));
      await _wait(tester);
      expect(api.updated, hasLength(1));
      final data = jsonDecode(api.updated.single.$2['data_settings']! as String) as List;
      final byName = {for (final e in data) e['name']: e['value']};
      expect(byName['color'], '#ff0000');
      expect(byName['hide_desktopWidget'], 'false');
      expect(byName['horizontal_offset'], '20');
      expect(byName['url_include_list'], 'acme.com,shop.acme.com');
      expect(byName['livechatwidgetId'], '1');
      expect(find.text('Widget settings updated successfully!'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('help vault: list, expand, modal, delete ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, const LiveChatHelpVaultScreen(id: '1'), dark: dark, api: api);

      expect(find.text('Help Vault'), findsWidgets);
      expect(find.text('What do you offer?'), findsOneWidget);
      expect(find.text('GENERAL'), findsOneWidget);
      expect(find.text('UNCATEGORIZED'), findsOneWidget);
      expect(find.text('Total FAQs'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('What do you offer?'));
      await _wait(tester);
      expect(find.textContaining('live chat', findRichText: true), findsWidgets);
      expect(find.text('Fast', findRichText: true), findsOneWidget);

      await tester.tap(find.text('Add Article'));
      await _wait(tester);
      expect(find.text('Add New Article'), findsOneWidget);
      await tester.tap(find.text('Add Article').last);
      await _wait(tester);
      expect(find.text('Question is required.'), findsOneWidget);
      expect(find.text('Answer is required.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Add New Article'), findsNothing);

      // Hover reveals the card actions; delete the first FAQ.
      await tester.tap(find.byTooltip('Delete').first, warnIfMissed: false);
      await _wait(tester);
      expect(find.text('Delete FAQ?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Delete').last);
      await _wait(tester);
      expect(api.helpDeleted, [11]);
      expect(find.text('FAQ deleted.'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('help vault: moving swaps with the card shown next to it ($mode)', (tester) async {
      final api = _Unsorted();
      await _pump(tester, const LiveChatHelpVaultScreen(id: '1'), dark: dark, api: api);
      // Shown A (1), B (2), C (3), though the server answers C, A, B.
      await tester.tap(find.byTooltip('Move up').last, warnIfMissed: false);
      await _wait(tester);
      await tester.tap(find.byTooltip('Move down').first, warnIfMissed: false);
      await _wait(tester);
      expect(api.swaps, [(3, 2), (1, 2)]);
      await _done(tester);
    });

    testWidgets('messages: sessions, thread, send, menus ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, const LiveChatMessagesScreen(id: '1'), dark: dark, api: api);

      expect(find.text('Live Chat Messages'), findsOneWidget);
      expect(find.text('Jane'), findsOneWidget);
      expect(find.text('v-2'), findsOneWidget);
      expect(find.text('CLOSED'), findsOneWidget);
      expect(find.text('2 unread'), findsOneWidget);
      expect(find.text('1 open · 7 total'), findsOneWidget);
      expect(find.text('Welcome to Live Chat'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Jane'));
      await _wait(tester);
      expect(find.text('Hi Jane!', findRichText: true), findsOneWidget);
      expect(find.text('report.pdf'), findsOneWidget);
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('Online'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.enterText(find.widgetWithText(TextField, 'Type a message… (Shift+Enter for new line)'), 'New reply');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _wait(tester);
      expect(api.stored, hasLength(1));
      expect(api.stored.single['content'], 'New reply');
      expect(api.stored.single['session_ref'], 'ref-5');
      expect(api.stored.single['message_type'], 'text');

      // Header menu → search, then the AI panel.
      await tester.tap(find.byTooltip('More options'));
      await _wait(tester);
      expect(find.text('Close session'), findsOneWidget);
      await tester.tap(find.text('Search in chat').last);
      await _wait(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Search in conversation…'), 'jane');
      await _wait(tester);
      expect(find.text('1/1'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('AI reply'));
      await _wait(tester);
      expect(find.text('AI Suggested Reply'), findsOneWidget);
      expect(find.text('Happy to help!'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Emoji'));
      await _wait(tester);
      expect(find.text('Gestures'), findsOneWidget);
      await tester.tap(find.text('😀'));
      await _wait(tester);
      expect(find.text('😀'), findsOneWidget);

      // The closed conversation shows the banner instead of the composer.
      await tester.tap(find.text('v-2'));
      await _wait(tester);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.textContaining('The visitor has ended the conversation.', findRichText: true), findsOneWidget);
      await _done(tester);
    });

    testWidgets('chat widgets placeholder ($mode)', (tester) async {
      await _pump(tester, const ChatWidgetsScreen(), dark: dark, api: _FakeApi());
      expect(find.text('Chat widget'), findsOneWidget);
      await _done(tester);
    });
  }

  test('settings parse / merge / payload', () {
    final parsed = parseDataSettings(jsonEncode([
      {'name': 'color', 'value': '#123456'},
      {'name': 'popoutTime', 'value': ''},
      {'name': 'Chat-Rescuer', 'value': 'on'},
      {'name': 'Quick-Responses-Delay', 'value': '60'},
    ]));
    final s = mergeLiveChatSettings(liveChatDefaultSettings(), parsed);
    expect(s['color'], '#123456');
    expect(s['color_value'], '#123456');
    expect(s['popoutTime'], 2);
    expect(s['enableChatRescuer'], true);
    final data = jsonDecode(buildLiveChatSettingsPayload(s, 9)['data_settings']! as String) as List;
    expect(data.first, {'name': 'color', 'value': '#123456'});
    expect(data.map((e) => e['name']), containsAllInOrder(['Chat-Rescuer', 'chatrescuer-message', 'Quick-Responses-Delay']));
    expect(data.last, {'name': 'livechatwidgetId', 'value': '9'});
    expect(parseDataSettings('[]'), isEmpty);
    expect(parseDataSettings('not json'), isEmpty);
  });

  test('message helpers', () {
    final now = DateTime(2026, 11, 26, 15, 30);
    expect(lcFormatTime(DateTime(2026, 11, 26, 9, 5).toIso8601String(), now: now), '09:05 AM');
    expect(lcFormatTime(DateTime(2026, 11, 25, 9, 5).toIso8601String(), now: now), 'Yesterday');
    expect(lcFormatTime(DateTime(2026, 11, 1, 9, 5).toIso8601String(), now: now), 'Nov 1');
    expect(lcFileUrls(LcMessage.fromJson(const {'id': 1, 'file': '["a.png","b.pdf"]'})), ['a.png', 'b.pdf']);
    expect(lcFileUrls(LcMessage.fromJson(const {'id': 1, 'file': 'https://x/y.jpg'})), ['https://x/y.jpg']);
    expect(lcFileUrls(LcMessage.fromJson(const {'id': 1})), isEmpty);
    expect(htmlPlainText('<p>Hi &amp; <b>bye</b></p>'), 'Hi & bye');
    expect(liveChatEmbedCode('k1'), contains('data-widget="k1"'));
    expect(parseCssColor('#f00'), const Color(0xFFFF0000));
    expect(parseCssColor('nope'), isNull);
    expect(cssHex(const Color(0xFF3669EC)), '#3669ec');
  });
}
