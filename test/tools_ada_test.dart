import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/features/tools/ada/ada_api.dart';
import 'package:woxelo_desktop/features/tools/ada/ada_code_screen.dart';
import 'package:woxelo_desktop/features/tools/ada/ada_compliance_screen.dart';
import 'package:woxelo_desktop/features/tools/ada/ada_settings_screen.dart';

class _FakeWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);
}

class _FakeAdaApi implements AdaApi {
  final created = <Map<String, Object?>>[];
  final updated = <(Object, Map<String, Object?>)>[];
  final deleted = <Object>[];
  final sent = <(String, String)>[];

  List<Map<String, dynamic>> rows = [
    {
      'id': 1,
      'ada_name': 'Acme Store',
      'ada_website': 'acme.com',
      'ada_email': 'ops@acme.com',
      'ada_status': 1,
      'created_at': '2026-11-20T10:00:00Z',
    },
    {
      'id': 2,
      'ada_name': 'Beta Blog',
      'ada_website': 'beta.io',
      'ada_email': 'hi@beta.io',
      'ada_status': '0',
      'created_at': '2026-11-21T10:00:00Z',
    },
  ];

  @override
  Future<AdaListResult> fetchAll() async =>
      AdaListResult(widgets: [for (final r in rows) AdaWidget.fromJson(r)], projects: const []);

  @override
  Future<Map<String, dynamic>?> fetchOne(Object id) async => {
        'id': id,
        'ada_name': 'Acme Store',
        'ada_email': 'ops@acme.com',
        'ada_status': 1,
        'ada_api_key': 'KEY123',
        'ada_data_settings': jsonEncode({
          'color': '#3669ec',
          'horizontal_position': 'left',
          'vertical_offset': '0',
          'hide_mobileWidget': 'true',
          'url_include_list': 'acme.com,shop.acme.com',
        }),
      };

  @override
  Future<void> create(Map<String, Object?> payload) async => created.add(payload);

  @override
  Future<void> update(Object id, Map<String, Object?> payload) async => updated.add((id, payload));

  @override
  Future<void> delete(Object id) async {
    deleted.add(id);
    rows = rows.where((r) => r['id'] != id).toList();
  }

  @override
  Future<void> sendInstructions({required String email, required String installationCode}) async =>
      sent.add((email, installationCode));
}

Future<void> _pump(WidgetTester tester, Widget screen, {required bool dark, required _FakeAdaApi api}) async {
  tester.view.physicalSize = const Size(1360, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      workspacesProvider.overrideWith(_FakeWorkspaces.new),
      adaApiProvider.overrideWithValue(api),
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

/// 10 × 100ms instead of pumpAndSettle (spinners never settle).
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _wait(tester);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('widgets list: grid, table, modal, delete ($mode)', (tester) async {
      final api = _FakeAdaApi();
      await _pump(tester, const AdaComplianceScreen(), dark: dark, api: api);

      expect(find.text('ADA & WCAG Compliance'), findsOneWidget);
      expect(find.text('Acme Store'), findsOneWidget);
      expect(find.text('Beta Blog'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Inactive'), findsOneWidget);
      expect(find.text('Nov 20, 2026'), findsOneWidget);
      expect(find.text('Showing 1 to 2 of 2 entries'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Status filter.
      await _tap(tester, find.text('Widget Status'));
      // The menu sits in the filter bar's subtree, ahead of the cards.
      await _tap(tester, find.text('Inactive').first);
      expect(find.text('Status: Inactive'), findsOneWidget);
      expect(find.text('Acme Store'), findsNothing);
      await _tap(tester, find.text('Status: Inactive'));
      await _tap(tester, find.text('All'));
      expect(find.text('Acme Store'), findsOneWidget);

      // Search.
      await tester.enterText(find.byType(TextField).first, 'beta');
      await _wait(tester);
      expect(find.text('Acme Store'), findsNothing);
      await tester.enterText(find.byType(TextField).first, '');
      await _wait(tester);

      // Table view with sorting.
      await _tap(tester, find.byTooltip('List view'));
      expect(find.text('DATE CREATED'), findsOneWidget);
      expect(find.text('Code / Embed'), findsNWidgets(2));
      await _tap(tester, find.text('NAME'));
      expect(tester.takeException(), isNull);

      // Selecting shows the bulk delete button.
      await _tap(tester, find.byTooltip('Select all on this page'));
      expect(find.text('Delete 2 selected'), findsOneWidget);
      await _tap(tester, find.byTooltip('Select all on this page'));
      expect(find.text('Delete 2 selected'), findsNothing);

      // Create modal: validation, then Esc closes.
      await _tap(tester, find.text('Create Accessibility Widget'));
      expect(find.text('Create an ADA & WCAG Compliance and\nAccessibility Widget'), findsOneWidget);
      await _tap(tester, find.text('Create Widget'));
      expect(find.text('Please enter a website URL.'), findsOneWidget);
      expect(api.created, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Create Widget'), findsNothing);
      expect(tester.takeException(), isNull);

      // Row menu → Edit fills the form.
      await _tap(tester, find.byTooltip('Actions').first);
      expect(find.text('Settings'), findsOneWidget);
      await _tap(tester, find.text('Edit'));
      expect(find.text('Edit Accessibility Widget'), findsOneWidget);
      expect(find.text('acme.com'), findsWidgets);
      await _tap(tester, find.text('Save Changes'));
      expect(api.updated.single.$2, {'website': 'acme.com', 'name': 'Acme Store', 'email': 'ops@acme.com', 'status': 1});
      expect(find.text('Edit Accessibility Widget'), findsNothing);

      // Row menu → Delete.
      await _tap(tester, find.byTooltip('Actions').first);
      await _tap(tester, find.text('Delete'));
      expect(find.text('Delete Widget'), findsWidgets);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Delete Widget').last);
      expect(api.deleted, [1]);
      expect(find.text('Acme Store'), findsNothing);
      expect(tester.takeException(), isNull);

      // Grid again, empty after filtering.
      await _tap(tester, find.byTooltip('Grid view'));
      await tester.enterText(find.byType(TextField).first, 'zzz');
      await _wait(tester);
      expect(find.text('No widgets found'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('installation code + send instructions ($mode)', (tester) async {
      final api = _FakeAdaApi();
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await _pump(tester, const AdaComplianceCodeScreen(id: '7'), dark: dark, api: api);

      expect(find.text('Installation Code'), findsOneWidget);
      expect(find.text('Your widget is ready!'), findsOneWidget);
      expect(find.textContaining('data-widget="KEY123"'), findsOneWidget);
      await _tap(tester, find.text('Copy to Clipboard'));
      expect(find.text('Copied!'), findsOneWidget);

      await _tap(tester, find.text('Send Instructions'));
      expect(find.text('Send Instruction Guide'), findsOneWidget);
      expect(find.text('ops@acme.com'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '');
      await _tap(tester, find.text('Send'));
      expect(find.text('Please enter an email address.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'team@acme.com');
      await _tap(tester, find.text('Send'));
      expect(api.sent.single.$1, 'team@acme.com');
      expect(api.sent.single.$2, contains('KEY123'));
      expect(find.text('Send Instruction Guide'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('settings wizard + preview ($mode)', (tester) async {
      final api = _FakeAdaApi();
      await _pump(tester, const AdaComplianceSettingsScreen(id: '7'), dark: dark, api: api);

      expect(find.text('Accessibility Widget Settings'), findsOneWidget);
      expect(find.text('Live Preview'), findsOneWidget);
      expect(find.text('Accessibility Adjustments'), findsOneWidget);
      expect(find.text('Widget Color'), findsOneWidget);
      expect(find.text('#3669ec'), findsOneWidget);
      // Number('0') || 20 — a saved 0 comes back as 20.
      expect(find.text('20'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Middle'));
      await _tap(tester, find.byTooltip('Pick widget colour'));
      await _tap(tester, find.byTooltip('#ef4444'));
      expect(find.text('#ef4444'), findsOneWidget);

      await _tap(tester, find.text('Next ›'));
      expect(find.text('Hide Widget on Load in Mobile'), findsOneWidget);
      expect(find.text('Statement Link'), findsOneWidget);
      await _tap(tester, find.text('Inactive'));

      await _tap(tester, find.text('Last »'));
      expect(find.text('acme.com'), findsOneWidget);
      expect(find.text('shop.acme.com'), findsOneWidget);
      await _tap(tester, find.text('Hide widget in specific countries'));
      expect(find.text('Enter Country'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'France');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _wait(tester);
      expect(find.text('France'), findsOneWidget);

      await _tap(tester, find.text('Save Changes'));
      final (id, payload) = api.updated.single;
      expect(id, '7');
      expect(payload['status'], 0);
      final settings = jsonDecode(payload['data_settings']! as String) as Map<String, dynamic>;
      expect(settings['color'], '#ef4444');
      expect(settings['vertical_position'], 'middle');
      expect(settings['horizontal_position'], 'left');
      expect(settings['vertical_offset'], 20);
      expect(settings['hide_mobileWidget'], true);
      expect(settings['url_include_list'], 'acme.com,shop.acme.com');
      expect(settings['country_exclude_list'], 'France');
      expect(find.text('Widget settings saved successfully!'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('row mapping', () {
    final w = AdaWidget.fromJson({'id': 3, 'ada_status': '1', 'created_at': null});
    expect(w.status, 'Active');
    expect(w.dateCreated, isNotEmpty);
    expect(AdaWidget.fromJson({'ada_status': 0, 'created_at': 'junk'}).dateCreated, 'Invalid Date');
    expect(adaEmbedCode({'id': 1}), contains('data-widget="undefined"'));
    expect(adaEmbedCode(null), '');
  });
}
