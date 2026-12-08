import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/autopilot/settings/settings_panel.dart' show channelConnectBusProvider;
import 'package:woxelo_desktop/features/chat/chat_kit.dart';
import 'package:woxelo_desktop/features/gallery/gallery_api.dart' show UploadSource;
import 'package:woxelo_desktop/features/settings/billing/buy_tokens_dialog.dart';
import 'package:woxelo_desktop/features/settings/billing/plans_api.dart' show openExternalUrlProvider;
import 'package:woxelo_desktop/features/settings/billing/token_purchase_api.dart';

class _FakeConnectors implements ConnectorsApi {
  final calls = <String>[];
  bool failWhatsapp = false;

  @override
  Future<String> connectUrl(String provider, {required Object autopilotId, String service = '', String? name}) async {
    calls.add('$provider|$autopilotId|$service');
    return 'https://consent.example/$provider';
  }

  @override
  Future<WhatsappPairing> whatsappPairing(Object autopilotId) async {
    calls.add('whatsapp|$autopilotId');
    if (failWhatsapp) throw const ApiException('No code today');
    return readWhatsappPairing({
      'success': true,
      'connector': {'link_code': 'ABC123', 'send_to': '+15554502120'},
    });
  }

  @override
  Future<ConnectStatus> connectStatus(String provider, {required Object autopilotId}) async => ConnectStatus.nothing;

  @override
  Future<void> disconnect(String provider, {required Object autopilotId, String? name}) async {}
}

class _FakeTokens implements TokenPurchaseApi {
  @override
  Future<Map<String, dynamic>?> fetchTokenCatalog() async => null;

  @override
  Future<Map<String, dynamic>?> createTokenCheckout(int amount) async => null;

  @override
  Future<Map<String, dynamic>?> fetchTokenPurchase(String reference) async => null;
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required bool dark,
  _FakeConnectors? connectors,
  List<String>? opened,
}) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      connectorsApiProvider.overrideWithValue(connectors ?? _FakeConnectors()),
      tokenPurchaseApiProvider.overrideWithValue(_FakeTokens()),
      openExternalUrlProvider.overrideWithValue((url) async {
        opened?.add(url);
        return true;
      }),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Align(alignment: Alignment.topLeft, child: SizedBox(width: 600, child: child)),
        ),
      ),
    ),
  ));
  await _wait(tester);
}

UploadSource _file(String name, int size) => UploadSource.bytes(Uint8List(size), name);

const _markdown = '''
# Title

Some **bold** and *it* and `code`
second line

- one
- two
  - nested

1. first
2. second

```js
const a = 1;
```

> quoted

| A | B |
|---|:-:|
| 1 | 2 |

---

:lucide-rocket: Launch''';

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  group('markdown', () {
    test('blocks', () {
      final blocks = parseMarkdown(_markdown);
      expect(blocks.map((b) => b.runtimeType.toString()).toList(), [
        'MdHeading', 'MdParagraph', 'MdList', 'MdList', 'MdCodeBlock', 'MdQuote', 'MdTable', 'MdRule', 'MdParagraph',
      ]);
      expect((blocks[0] as MdHeading).level, 1);
      expect((blocks[1] as MdParagraph).text, 'Some **bold** and *it* and `code`\nsecond line');
      final bullets = blocks[2] as MdList;
      expect(bullets.ordered, isFalse);
      expect(bullets.items, hasLength(2));
      expect(bullets.items[1].last, isA<MdList>());
      final ordered = blocks[3] as MdList;
      expect(ordered.ordered, isTrue);
      expect(ordered.items, hasLength(2));
      final code = blocks[4] as MdCodeBlock;
      expect(code.language, 'js');
      expect(code.code, 'const a = 1;');
      final table = blocks[6] as MdTable;
      expect(table.header, ['A', 'B']);
      expect(table.rows, [
        ['1', '2'],
      ]);
      expect(table.aligns, [MdAlign.none, MdAlign.center]);

      final setext = parseMarkdown('Big\n===\n\nSmall\n---');
      expect([for (final b in setext) (b as MdHeading).level], [1, 2]);
      expect(parseMarkdown('    indented()').single, isA<MdCodeBlock>());
      expect(parseMarkdown('#hashtag').single, isA<MdParagraph>());
      expect(parseMarkdown('text\n- item').length, 2);
      final loose = parseMarkdown('1. a\n\n2. b').single as MdList;
      expect(loose.items, hasLength(2));
      expect((parseMarkdown('3. three').single as MdList).start, 3);
    });

    test('inline', () {
      final nodes = parseInline('a **b** *c* ***d*** ~~e~~ `f` [g](https://g.com) <https://h.com> https://i.com/x. '
          r'\*j\* snake_case_word :lucide-rocket: :lucide-nope: &amp;');
      expect(mdPlainText(nodes), 'a b c d e f g https://h.com https://i.com/x. *j* snake_case_word   &');
      expect(nodes.whereType<MdStyled>().map((s) => s.style), [MdStyle.strong, MdStyle.em, MdStyle.strong, MdStyle.strike]);
      expect(nodes.whereType<MdCode>().single.code, 'f');
      expect(nodes.whereType<MdLink>().map((l) => l.href), ['https://g.com', 'https://h.com', 'https://i.com/x']);
      expect(nodes.whereType<MdIcon>().map((i) => i.name), ['rocket', 'nope']);
      expect(parseInline('a\nb').whereType<MdBreak>(), hasLength(1));
      expect(parseInline('2 * 3 * 4').single, isA<MdText>());
      expect(parseInline('[label **bold**](/path "t")').single, isA<MdLink>());
      expect((parseInline('www.example.com').single as MdLink).href, 'http://www.example.com');
    });
  });

  group('action links', () {
    const connect = 'https://api.woxelo.com/api/woxelo-userend/connectors/google/connect?autopilot_id=11';

    test('withActionLinks', () {
      expect(withActionLinks('Connect it here: $connect.'), 'Connect it here: [Connect Google]($connect).');
      expect(withActionLinks('See https://www.docs.example.com/a'), 'See [Open docs.example.com](https://www.docs.example.com/a)');
      expect(withActionLinks('[Mine]($connect)'), '[Mine]($connect)');
      expect(withActionLinks('```\n$connect\n```'), '```\n$connect\n```');
      expect(withActionLinks('    $connect'), '    $connect');
      expect(withActionLinks('no links'), 'no links');
      expect(actionLabelFor('https://x.io/connectors/notion/disconnect'), 'Disconnect Notion');
    });

    test('classification', () {
      final c = classifyChatLink('$connect&service=calendar');
      expect(c.kind, ChatLinkKind.connect);
      expect(c.connection!.provider, 'google');
      expect(c.connection!.service, 'calendar');
      expect(c.connection!.name, 'Google Calendar');
      expect(connectionFromHref(connect)!.service, 'gmail');
      expect(autopilotIdFromHref(connect), '11');
      // A provider without a link flow is left alone.
      expect(classifyChatLink('https://api.woxelo.com/connectors/whatsapp/connect').kind, ChatLinkKind.external);
      expect(classifyChatLink('/templates?type=react_app').kind, ChatLinkKind.app);
      final web = classifyChatLink('https://app.woxelo.com/auto-pilot/5?x=1');
      expect(web.kind, ChatLinkKind.app);
      expect(web.target, '/auto-pilot/5?x=1');
      expect(classifyChatLink('https://google.com').kind, ChatLinkKind.external);
      expect(classifyChatLink('#top').kind, ChatLinkKind.none);
    });

    test('connector payloads', () {
      expect(findAuthUrl({'status': true, 'data': {'auth_url': 'https://a.com/o?x=1&amp;y=2'}}), 'https://a.com/o?x=1&y=2');
      expect(findAuthUrl({'docs': 'nope'}), '');
      final p = readWhatsappPairing({
        'connector': {'link_code': 'VKVUKQ', 'send_to': '+1 555 450-2120'},
      });
      expect(p.text, 'LINK VKVUKQ');
      expect(p.waLink, 'https://wa.me/15554502120?text=LINK%20VKVUKQ');
      expect(() => readWhatsappPairing({'code': 'X'}), throwsA(isA<ApiException>()));
      expect(findChannel('telegram')!.provider, 'telegram');
      expect(isCodeFlow(findChannel('whatsapp')), isTrue);
    });
  });

  test('attachment note round-trip', () {
    const urls = ['https://assets.woxelo.com/a.webp', 'https://assets.woxelo.com/b.png'];
    final sent = withAttachmentNote('Add this image to home', urls);
    expect(sent, 'Add this image to home\n\nAttached images:\n${urls.join('\n')}');
    final back = splitAttachmentNote('$sent \n');
    expect(back.text, 'Add this image to home');
    expect(back.images, urls);
    expect(withAttachmentNote('hi', const []), 'hi');
    final one = splitAttachmentNote(withAttachmentNote('x', [urls.first]));
    expect(one.images, [urls.first]);
    final mid = splitAttachmentNote('See https://a.com here');
    expect(mid.text, 'See https://a.com here');
    expect(mid.images, isEmpty);
  });

  group('ChatAttachmentsController', () {
    test('uploads, limits, errors, remove, clear', () async {
      final notes = <String>[];
      final pending = <String, Completer<String>>{};
      final c = ChatAttachmentsController(
        upload: (file, onProgress) {
          onProgress(40);
          if (file.name == 'bad.png') return Future.error(const ApiException('Server said no'));
          return (pending[file.name] = Completer<String>()).future;
        },
        pick: () async => [_file('a.png', 10), _file('big.png', maxAttachmentBytes + 1)],
        onNotify: notes.add,
        maxFiles: 3,
      );
      var changes = 0;
      c.addListener(() => changes++);

      final picking = c.openFilePicker();
      await Future<void>.delayed(Duration.zero);
      expect(notes, ['"big.png" is larger than 5MB and was skipped.']);
      expect(c.attachments.single.name, 'a.png');
      expect(c.attachments.single.progress, 40);
      expect(c.isUploading, isTrue);
      expect(c.uploadedUrls, isEmpty);

      pending['a.png']!.complete('https://cdn/a.png');
      await picking;
      expect(c.isUploading, isFalse);
      expect(c.uploadedUrls, ['https://cdn/a.png']);
      expect(c.attachments.single.status, AttachmentStatus.done);

      final adding = c.addFiles([_file('bad.png', 5), _file('c.png', 5), _file('d.png', 5)]);
      await Future<void>.delayed(Duration.zero);
      expect(notes.last, 'Couldn\'t upload "bad.png": Server said no');
      expect(notes, contains('Only the first 2 file(s) were added — the limit is 3.'));
      expect(c.attachments.map((a) => a.name), ['a.png', 'bad.png', 'c.png']);
      expect(c.attachments[1].status, AttachmentStatus.error);
      expect(c.attachments[1].error, 'Server said no');

      await c.addFiles([_file('e.png', 5)]);
      expect(notes.last, 'You can attach up to 3 files at a time.');

      c.remove(c.attachments[1].id);
      expect(c.attachments.map((a) => a.name), ['a.png', 'c.png']);
      expect(c.isUploading, isTrue);
      pending['c.png']!.complete('https://cdn/c.png');
      await adding;
      expect(c.uploadedUrls, ['https://cdn/a.png', 'https://cdn/c.png']);
      c.clear();
      expect(c.attachments, isEmpty);
      expect(changes, greaterThan(5));
      c.dispose();
    });
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('markdown renders natively ($mode)', (tester) async {
      await _pump(tester, const AiMessageText(text: _markdown), dark: dark);
      expect(find.text('Title'), findsOneWidget);
      expect(find.text('Some bold and it and code\nsecond line'), findsOneWidget);
      expect(find.text('•'), findsNWidgets(3));
      expect(find.text('1.'), findsOneWidget);
      expect(find.text('2.'), findsOneWidget);
      expect(find.text('nested'), findsOneWidget);
      expect(find.text('const a = 1;'), findsOneWidget);
      expect(find.text('js'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('quoted'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.byIcon(LucideIcons.rocket), findsOneWidget);
      expect(find.byType(SelectionArea), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('collapse and expand ($mode)', (tester) async {
      final long = List.generate(40, (i) => 'Line $i').join('\n');
      await _pump(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              key: const Key('user'),
              color: Colors.grey,
              child: CollapsibleMessage(text: long, isUser: true),
            ),
            const CollapsibleMessage(text: 'Short reply'),
          ],
        ),
        dark: dark,
      );
      expect(find.text('See more'), findsOneWidget);
      final clamped = tester.getSize(find.byKey(const Key('user'))).height;
      expect(clamped, lessThan(200));

      await tester.tap(find.text('See more'));
      await _wait(tester);
      expect(find.text('See less'), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('user'))).height, greaterThan(800));

      await tester.ensureVisible(find.text('See less'));
      await tester.pump();
      await tester.tap(find.text('See less'));
      await _wait(tester);
      expect(find.text('See more'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('copy button confirms ($mode)', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await _pump(tester, const MessageCopyButton(text: '**source** text'), dark: dark);
      expect(find.text('Copy'), findsOneWidget);
      await tester.tap(find.text('Copy'));
      await _wait(tester);
      expect(copied, '**source** text');
      expect(find.text('Copied'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('Copy'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('quota card opens the token sheet ($mode)', (tester) async {
      await _pump(tester, const QuotaErrorMessage(message: 'Out of tokens', remaining: 0), dark: dark);
      expect(find.text('Usage Limit Reached'), findsOneWidget);
      expect(find.text('Out of tokens'), findsOneWidget);
      expect(find.text('Remaining tokens: 0'), findsOneWidget);
      expect(find.text('Please upgrade your plan or wait for your quota to reset to continue.'), findsOneWidget);
      await tester.tap(find.text('Buy more Token'));
      await _wait(tester);
      expect(find.byType(BuyTokensSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reply links are buttons: connect and external ($mode)', (tester) async {
      final connectors = _FakeConnectors();
      final opened = <String>[];
      const connect = 'https://api.woxelo.com/api/woxelo-userend/connectors/google/connect?autopilot_id=11&service=calendar';
      await _pump(
        tester,
        CollapsibleMessage(
          text: withActionLinks('Connect here: $connect\n\nRead [the docs](https://docs.example.com).'),
          linkButtons: true,
          autopilotId: 99,
        ),
        dark: dark,
        connectors: connectors,
        opened: opened,
      );
      expect(find.byType(ChatLinkButton), findsNWidgets(2));
      await tester.tap(find.text('Connect Google'));
      await _wait(tester);
      expect(connectors.calls, ['google|11|calendar']);
      expect(opened, ['https://consent.example/google']);

      await tester.tap(find.text('the docs'));
      await _wait(tester);
      expect(opened.last, 'https://docs.example.com');
      expect(tester.takeException(), isNull);
    });

    testWidgets('channel connect with no rail listening: whatsapp code, telegram link ($mode)', (tester) async {
      final connectors = _FakeConnectors();
      final opened = <String>[];
      final results = <bool>[];
      await _pump(
        tester,
        Consumer(
          builder: (context, ref, _) => Column(
            children: [
              for (final id in ['whatsapp', 'telegram', 'nope'])
                TextButton(
                  onPressed: () async => results.add(await requestChannelConnect(context, ref, id, autopilotId: 7)),
                  child: Text('chip-$id'),
                ),
              TextButton(
                onPressed: () async => results.add(await requestChannelConnect(context, ref, 'telegram')),
                child: const Text('chip-no-autopilot'),
              ),
            ],
          ),
        ),
        dark: dark,
        connectors: connectors,
        opened: opened,
      );

      // Published first, for the rail's Channels panel to claim…
      await tester.tap(find.text('chip-whatsapp'));
      await tester.pump(const Duration(milliseconds: 100));
      final bus = ProviderScope.containerOf(tester.element(find.text('chip-whatsapp')));
      expect(bus.read(channelConnectBusProvider)?.channelId, 'whatsapp');
      expect(connectors.calls, isEmpty);
      // …and with nobody to claim it, withdrawn and run inline.
      await _wait(tester);
      expect(bus.read(channelConnectBusProvider), isNull);
      expect(connectors.calls, ['whatsapp|7']);
      expect(find.text('LINK ABC123'), findsOneWidget);
      expect(find.text('Open WhatsApp'), findsOneWidget);
      await tester.tap(find.text('Open WhatsApp'));
      await _wait(tester);
      expect(opened, ['https://wa.me/15554502120?text=LINK%20ABC123']);
      await tester.tap(find.text('Done'));
      await _wait(tester);
      expect(find.text('LINK ABC123'), findsNothing);
      expect(results, [true]);

      await tester.tap(find.text('chip-telegram'));
      await _wait(tester);
      expect(connectors.calls.last, 'telegram|7|');
      expect(opened.last, 'https://consent.example/telegram');

      await tester.tap(find.text('chip-nope'));
      await _wait(tester);
      await tester.tap(find.text('chip-no-autopilot'));
      await _wait(tester);
      expect(find.text('Open an autopilot first — a connection is granted to an agent.'), findsOneWidget);
      expect(results, [true, true, false, false]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('attachment chips, thumbnails and lightbox ($mode)', (tester) async {
      final removed = <String>[];
      final previewed = <String>[];
      await _pump(
        tester,
        Builder(
          builder: (context) => Column(
            children: [
              ChatAttachmentChips(
                attachments: const [
                  ChatAttachment(id: '1', name: 'uploading.png', size: 1, progress: 30),
                  ChatAttachment(id: '2', name: 'failed.png', size: 1, status: AttachmentStatus.error, error: 'Too big'),
                  ChatAttachment(id: '3', name: 'done.png', size: 1, status: AttachmentStatus.done, url: 'https://cdn/x.png'),
                ],
                onRemove: removed.add,
                onPreview: previewed.add,
              ),
              MessageAttachments(images: const ['https://cdn/y.png'], onPreview: (url) => showImageLightbox(context, url)),
            ],
          ),
        ),
        dark: dark,
      );
      expect(find.text('uploading.png'), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.x).at(1));
      await _wait(tester);
      expect(removed, ['2']);

      await tester.tap(find.descendant(of: find.byType(MessageAttachments), matching: find.byType(Image)));
      await _wait(tester);
      expect(find.byType(ImageLightbox), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.byType(ImageLightbox), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
