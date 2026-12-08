import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/features/tools/integrations/integrations_api.dart';
import 'package:woxelo_desktop/features/tools/integrations/integrations_screen.dart';

class _FakeWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);
}

class _FakeApi implements IntegrationsApi {
  final created = <Map<String, Object?>>[];
  final deleted = <Object?>[];
  bool failCreate = false;

  @override
  Future<List<Map<String, dynamic>>> fetchAll() async => [
        {'id': 7, 'service': 'stripe'},
        {'id': 8, 'service': 'stripe'},
        {'id': 9, 'service': 'unknown_service'},
      ];

  @override
  Future<dynamic> create(Map<String, Object?> payload) async {
    if (failCreate) throw const ApiException('Validation failed.');
    created.add(payload);
    return {
      'status': true,
      'data': {'id': 42, 'service': payload['service']},
    };
  }

  @override
  Future<void> delete(Object? id) async => deleted.add(id);
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester tester, {required bool dark, required _FakeApi api}) async {
  tester.view.physicalSize = const Size(1360, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      workspacesProvider.overrideWith(_FakeWorkspaces.new),
      integrationsApiProvider.overrideWithValue(api),
      integrationsCountProvider.overrideWith((ref) async => 2),
      apiClientProvider.overrideWith((ref) => throw UnimplementedError('no network in tests')),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: const Scaffold(body: IntegrationsScreen()),
    ),
  ));
  await _wait(tester);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('integrations list ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, dark: dark, api: api);

      expect(find.text('Integrations'), findsOneWidget);
      expect(find.text('Anthropic Claude'), findsOneWidget);
      expect(find.text('/google_analytics'), findsOneWidget);
      // Stripe is connected (twice); the unknown record is dropped.
      expect(find.text('Integrated'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Connect'), findsNWidgets(18));
      expect(tester.takeException(), isNull);

      // Disconnect deletes every Stripe record.
      await tester.ensureVisible(find.text('Disconnect'));
      await tester.pump();
      await tester.tap(find.text('Disconnect'));
      await _wait(tester);
      expect(find.text('Disconnect Integration'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Yes, Disconnect'));
      await _wait(tester);
      expect(api.deleted, [7, 8]);
      expect(find.text('Stripe disconnected.'), findsOneWidget);
      expect(find.text('Integrated'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('connect dialog ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, dark: dark, api: api);

      await tester.tap(find.text('Connect').first);
      await _wait(tester);
      expect(find.text('Configure Anthropic Claude'), findsOneWidget);
      expect(find.text('/anthropic · integration setup'), findsOneWidget);
      expect(find.text('console.anthropic.com'), findsOneWidget);
      expect(find.text('Used for all AI features unless overridden per task.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Required field is validated before anything is sent.
      await tester.tap(find.text('Save Integration'));
      await _wait(tester);
      expect(find.text('API Key is required'), findsOneWidget);
      expect(api.created, isEmpty);

      // The key is obscured until revealed.
      await tester.enterText(find.byType(TextField).first, 'sk-ant-secret');
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField).first).obscureText, isTrue);
      await tester.tap(find.byTooltip('Show API Key'));
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField).first).obscureText, isFalse);
      expect(find.text('API Key is required'), findsNothing);

      // Pick a model from the select.
      await tester.tap(find.text('Select a Anthropic Claude model'));
      await _wait(tester);
      await tester.tap(find.text('Claude Opus 5.5'));
      await _wait(tester);
      expect(find.text('Claude Opus 5.5'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Enter submits.
      await tester.showKeyboard(find.byType(TextField).first);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _wait(tester);
      expect(api.created, [
        {'service': 'anthropic', 'status': true, 'api_key': 'sk-ant-secret', 'model': 'claude-opus-5-5'},
      ]);
      expect(find.text('Configure Anthropic Claude'), findsNothing);
      expect(find.text('Anthropic Claude connected.'), findsOneWidget);
      expect(find.text('Integrated'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      // A failure keeps the dialog open; Esc closes it.
      api.failCreate = true;
      await tester.tap(find.text('Connect').first);
      await _wait(tester);
      expect(find.text('Configure OpenAI'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'sk-proj-x');
      await tester.tap(find.text('Save Integration'));
      await _wait(tester);
      expect(find.text('Validation failed.'), findsOneWidget);
      expect(find.text('Configure OpenAI'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Configure OpenAI'), findsNothing);

      // Date + select fields render (Discount Rules).
      await tester.ensureVisible(find.text('Discount Rules'));
      await tester.pump();
      await tester.tap(find.text('Connect').last);
      await _wait(tester);
      expect(find.text('Configure Discount Rules'), findsOneWidget);
      expect(find.text('mm/dd/yyyy'), findsOneWidget);
      expect(find.text('Select type'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
