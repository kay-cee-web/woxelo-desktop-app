import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/react_builder/builder_chrome.dart';
import 'package:woxelo_desktop/features/react_builder/code/code_editor_field.dart';
import 'package:woxelo_desktop/features/react_builder/code/code_theme.dart';
import 'package:woxelo_desktop/features/react_builder/code/console_commands.dart';
import 'package:woxelo_desktop/features/react_builder/code/react_code_view.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_api.dart';
import 'package:woxelo_desktop/features/react_builder/react_site_session.dart';

import 'support/fake_react_builder_api.dart';

const _home = ReactFile(path: 'src/pages/Home.jsx', content: "export default function Home() {\n  return <h1>Hello</h1>;\n}\n");
const _css = ReactFile(path: 'src/App.css', content: 'body { margin: 0; }\n');
const _main = ReactFile(path: 'src/main.jsx', content: "import App from './App';\n", readonly: true);
const _pkg = ReactFile(path: 'package.json', content: '{"name": "acme"}\n', readonly: true);

class _CodeApi extends FakeReactBuilderApi {
  _CodeApi() : super(site: fakeSite(), files: [_home, _css, _main, _pkg]);

  final saved = <String, String>{};
  final deleted = <String>[];
  Object? saveError;

  @override
  Future<ReactReply> saveFile(String slug, String filePath, String content) async {
    calls.add('saveFile:$filePath');
    if (saveError != null) throw saveError!;
    saved[filePath] = content;
    return ReactReply({'site': site!.raw}, site);
  }

  @override
  Future<ReactReply> deleteFile(String slug, String filePath) async {
    calls.add('deleteFile:$filePath');
    deleted.add(filePath);
    return ReactReply({'site': site!.raw}, site);
  }

  @override
  Future<BuildLog> buildLog(String slug, {int? after}) async {
    calls.add('buildLog');
    return const BuildLog(
      projectStatus: 'ready',
      projectBusy: false,
      last: 3,
      lines: [
        BuildLogLine(n: 1, kind: 'info', line: '── Build started ──'),
        BuildLogLine(n: 2, kind: 'cmd', line: 'vite build'),
        BuildLogLine(n: 3, kind: 'ok', line: 'built in 1.2s'),
      ],
    );
  }

  @override
  Future<PackageList> packages(String slug) async {
    calls.add('packages');
    return const PackageList(
      packages: [PackageInfo('dayjs', '^1.11.0')],
      core: [PackageInfo('react', '^18.3.1')],
      max: 20,
    );
  }
}

/// Records what the view hands the builder (onSaved).
class _Session extends ReactSiteSession {
  _Session(FakeReactBuilderApi api) : super(api: api, slug: 'acme', handoffSite: api.site);

  final replies = <ReactReply?>[];

  @override
  void applyReply(ReactSite? next, [ReactReply? reply]) {
    replies.add(reply);
    super.applyReply(next, reply);
  }
}

class _Harness {
  _Harness(this.api, this.session);
  final _CodeApi api;
  final _Session session;
  final dirty = <bool>[];
  final active = <String>[];
  final notes = <String>[];
  var published = 0;
}

Future<_Harness> _pump(WidgetTester tester, {bool dark = false, bool readOnly = false, _CodeApi? api}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final fake = api ?? _CodeApi();
  final h = _Harness(fake, _Session(fake));
  final panel = BuilderPanelContext(
    api: fake,
    session: h.session,
    notify: h.notes.add,
    close: () {},
    sendToChat: (_) {},
    openSection: (_) {},
  );
  await tester.pumpWidget(ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Scaffold(
        body: ReactCodeView(
          panel: panel,
          readOnly: readOnly,
          onActiveFileChange: h.active.add,
          onDirtyChange: h.dirty.add,
          onPublish: () => h.published++,
        ),
      ),
    ),
  ));
  await _settle(tester);
  return h;
}

Future<void> _settle(WidgetTester tester, [int frames = 5]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder get _editor => find.descendant(of: find.byType(CodeEditorField), matching: find.byType(TextField));

Future<void> _runCommand(WidgetTester tester, String line) async {
  final input = find.byKey(const ValueKey('react-console-input'));
  await tester.enterText(input, line);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await _settle(tester, 3);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  for (final dark in [false, true]) {
    testWidgets('tree renders and Home opens (${dark ? 'dark' : 'light'})', (tester) async {
      final h = await _pump(tester, dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('EXPLORER'), findsOneWidget);
      expect(find.text('PACKAGES'), findsOneWidget);
      expect(find.text('src'), findsOneWidget);
      expect(find.text('pages'), findsOneWidget);
      expect(find.text('package.json'), findsOneWidget);
      // The home page opens first: a tree row and a tab.
      expect(find.text('Home.jsx'), findsNWidgets(2));
      expect(find.text('src › pages › Home.jsx'), findsOneWidget);
      expect(find.text('All changes saved'), findsOneWidget);
      expect(find.text('JavaScript JSX'), findsOneWidget);
      expect(find.text('Ln 1, Col 1'), findsOneWidget);
      expect(tester.widget<TextField>(_editor).controller!.text, _home.content);
      expect(h.active, ['src/pages/Home.jsx']);

      // Folders collapse.
      await tester.tap(find.text('pages'));
      await _settle(tester, 2);
      expect(find.text('Home.jsx'), findsOneWidget, reason: 'only the tab is left');
      await tester.tap(find.text('pages'));
      await _settle(tester, 2);
      expect(find.text('Home.jsx'), findsNWidgets(2));

      // Packages.
      await tester.tap(find.text('PACKAGES'));
      await _settle(tester, 3);
      expect(find.text('dayjs'), findsOneWidget);
      expect(find.text('react'), findsOneWidget);
      expect(find.text('ADDED (1 OF 20)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('opening a file adds a tab and shows its content', (tester) async {
    final h = await _pump(tester);
    await tester.tap(find.text('App.css'));
    await _settle(tester, 2);
    expect(find.text('src › App.css'), findsOneWidget);
    expect(find.text('CSS'), findsOneWidget);
    expect(tester.widget<TextField>(_editor).controller!.text, _css.content);
    expect(h.active.last, 'src/App.css');
    expect(find.text('App.css'), findsNWidgets(2), reason: 'tree row and tab');

    // Closing it goes back to the tab before.
    await tester.tap(find.bySemanticsLabel('Close App.css'));
    await _settle(tester, 2);
    expect(find.text('src › pages › Home.jsx'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing marks dirty; Save and Ctrl+S save and report', (tester) async {
    final h = await _pump(tester);
    await tester.enterText(_editor, 'export default () => null;\n');
    await _settle(tester, 2);
    expect(find.text('Unsaved changes'), findsOneWidget);
    expect(h.dirty, [true]);

    await tester.tap(find.text('Save'));
    await _settle(tester, 3);
    expect(h.api.saved['src/pages/Home.jsx'], 'export default () => null;\n');
    expect(h.session.replies, hasLength(1), reason: 'onSaved got the reply');
    expect(h.dirty, [true, false]);
    expect(find.text('All changes saved'), findsOneWidget);

    // Ctrl+S from the editor.
    await tester.enterText(_editor, 'export default () => 1;\n');
    await _settle(tester, 2);
    expect(h.dirty.last, isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await _settle(tester, 3);
    expect(h.api.saved['src/pages/Home.jsx'], 'export default () => 1;\n');
    expect(h.dirty.last, isFalse);

    // Editing back to the saved text is not a change.
    await tester.enterText(_editor, 'export default () => 2;\n');
    await _settle(tester, 1);
    await tester.enterText(_editor, 'export default () => 1;\n');
    await _settle(tester, 1);
    expect(find.text('All changes saved'), findsOneWidget);

    // A refused save shows the backend's words and keeps the draft.
    h.api.saveError = const ApiException('The file has a syntax error.', statusCode: 422);
    await tester.enterText(_editor, 'oops');
    await _settle(tester, 1);
    await tester.tap(find.text('Save'));
    await _settle(tester, 3);
    expect(h.notes, ['The file has a syntax error.']);
    expect(find.text('Unsaved changes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('read-only files and the AI working can not be edited', (tester) async {
    final h = await _pump(tester);
    await tester.tap(find.text('main.jsx'));
    await _settle(tester, 2);
    expect(tester.widget<TextField>(_editor).readOnly, isTrue);
    expect(find.text(lockedFileNote), findsNWidgets(2), reason: 'breadcrumb badge and status bar');
    await tester.tap(find.text('Save'));
    await _settle(tester, 2);
    expect(h.api.calls.where((c) => c.startsWith('saveFile')), isEmpty);
    // Locked files offer no delete.
    expect(find.byTooltip('Delete main.jsx'), findsNothing);
    expect(find.byTooltip('Delete App.css'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _pump(tester, readOnly: true);
    expect(tester.widget<TextField>(_editor).readOnly, isTrue);
    expect(find.text('Building… read-only until it finishes'), findsOneWidget);
    expect(find.byTooltip('Delete App.css'), findsNothing, reason: 'no deleting while the AI works');
    expect(tester.takeException(), isNull);
  });

  testWidgets('delete asks in the row, then deletes', (tester) async {
    final h = await _pump(tester);
    await tester.tap(find.byTooltip('Delete App.css'));
    await _settle(tester, 2);
    expect(find.text('Delete App.css?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await _settle(tester, 2);
    expect(find.text('Delete App.css?'), findsNothing);

    await tester.tap(find.byTooltip('Delete App.css'));
    await _settle(tester, 2);
    await tester.tap(find.text('Delete'));
    await _settle(tester, 3);
    expect(h.api.deleted, ['src/App.css']);
    expect(find.text('App.css'), findsNothing);
    expect(h.session.replies, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('console opens and prints lines (${dark ? 'dark' : 'light'})', (tester) async {
      final h = await _pump(tester, dark: dark);
      await tester.tap(find.text('Terminal'));
      await _settle(tester, 2);
      expect(find.text('TERMINAL'), findsOneWidget);
      expect(find.text("Type help to see the commands. They work on this project's files, and use no AI tokens."), findsOneWidget);

      await _runCommand(tester, 'logs');
      expect(find.text('── Build started ──'), findsOneWidget);
      expect(find.text('vite build'), findsOneWidget);
      expect(find.text('built in 1.2s'), findsOneWidget);
      expect(h.api.calls, contains('buildLog'));

      await _runCommand(tester, 'ls src');
      expect(find.text('pages/'), findsOneWidget);
      await _runCommand(tester, 'mv a b');
      expect(find.textContaining("mv isn't available"), findsOneWidget);
      await _runCommand(tester, 'open App.css && publish');
      expect(find.text('src › App.css'), findsOneWidget);
      expect(h.published, 1);
      await _runCommand(tester, 'npm ls');
      expect(find.text('  dayjs@^1.11.0'), findsOneWidget);

      // Closing keeps it mounted; the output stays.
      await tester.tap(find.bySemanticsLabel('Close the terminal'));
      await _settle(tester, 2);
      expect(find.text('TERMINAL'), findsNothing);
      await tester.tap(find.text('Terminal'));
      await _settle(tester, 2);
      expect(find.text('  dayjs@^1.11.0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('console lines parse, complete and highlight', () {
    final steps = parseConsoleLine(r'grep -i "hello world" src && echo a\ b ; ls');
    expect(steps.map((s) => s.words).toList(), [
      ['grep', '-i', 'hello world', 'src'],
      ['echo', 'a b'],
      ['ls'],
    ]);
    expect(steps.map((s) => s.joiner).toList(), [null, '&&', ';']);
    expect(() => parseConsoleLine('ls | wc'), throwsA(isA<ConsoleParseError>()));
    expect(() => parseConsoleLine('echo "open'), throwsA(isA<ConsoleParseError>()));
    expect(() => parseConsoleLine('&& ls'), throwsA(isA<ConsoleParseError>()));

    final paths = ['src/App.css', 'src/pages/Home.jsx', 'src/pages/About.jsx'];
    expect(completeConsoleLine('tou', paths).line, 'touch ');
    expect(completeConsoleLine('cat Ho', paths).line, 'cat Home.jsx ');
    expect(completeConsoleLine('ls src/p', paths).line, 'ls src/pages/');
    expect(completeConsoleLine('cat src/pages/', paths).options, ['src/pages/', 'src/pages/About.jsx', 'src/pages/Home.jsx']);

    expect(newFileContent('src/a.css'), '/* a.css */\n');
    expect(newFileContent('src/notes.md'), '# notes\n');
    expect(newFileContent('src/c.jsx'), '// c.jsx\n');

    const source = "import x from 'y'; // hi\nconst n = 42;";
    final spans = highlightCode(source, 'javascript', false);
    expect(spans.map((s) => s.text).join(), source, reason: 'colouring keeps every character');
    expect(highlightCode('{"a": 1}', 'json', true).map((s) => s.text).join(), '{"a": 1}');
  });
}
