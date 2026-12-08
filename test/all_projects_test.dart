import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/projects/all_projects_screen.dart';
import 'package:woxelo_desktop/features/projects/widgets/react_project_card.dart';
import 'package:woxelo_desktop/features/shell/nav_registry.dart';

class _FakeApi implements AllProjectsApi {
  _FakeApi({this.fail = false});

  final bool fail;
  final calls = <Map<String, String>>[];

  static final _rows = [
    for (var i = 1; i <= 14; i++)
      CardProject.fromProjectsRow({
        'id': i,
        'name': 'Site $i',
        'type': i == 2 ? 'mobile_app' : (i == 3 ? 'website_to_mobile' : 'website'),
        'item': {
          'slug': 'site-$i',
          'status': i == 1 ? 1 : 0,
          'website_url': i == 1 ? 'site1.example.com' : null,
          'created_at': '2026-11-${(i + 10).toString().padLeft(2, '0')}T09:05:00Z',
        },
      }),
  ];

  @override
  Future<List<CardProject>> fetch({String search = '', String status = '', String type = ''}) async {
    calls.add({'search': search, 'status': status, 'type': type});
    if (fail) throw const ApiException('Server is down');
    return _rows
        .where((p) => search.isEmpty || p.name.toLowerCase().contains(search.toLowerCase()))
        .where((p) => type.isEmpty || p.type == type)
        .toList();
  }
}

Future<void> _pump(WidgetTester tester, {required bool dark, required _FakeApi api}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [allProjectsApiProvider.overrideWithValue(api)],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: const Scaffold(body: AllProjectsScreen()),
    ),
  ));
  await _wait(tester);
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

  test('registry and date format', () {
    expect(pendingScreens.containsKey('/all-projects'), isFalse);
    expect(nativeScreens['/all-projects'], 'All Projects');
    expect(allProjectsDate(null), 'Invalid Date');
    expect(allProjectsDate(DateTime(2026, 11, 20, 9, 5)), 'Nov 20, 2026, 09:05 AM');
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('grid, filters, list ($mode)', (tester) async {
      final api = _FakeApi();
      await _pump(tester, dark: dark, api: api);
      expect(find.text('All Projects'), findsOneWidget);
      expect(find.text('Site 1'), findsOneWidget);
      expect(find.text('Site 13'), findsNothing, reason: '12 per page');
      // The page builds lazily: scroll down to the grid's footer.
      await tester.scrollUntilVisible(find.text('Showing 1 to 12 of 14 entries'), 300,
          scrollable: find.byType(Scrollable).first);
      expect(tester.takeException(), isNull);

      // Page 2 of the grid.
      await _tap(tester, find.text('2').last);
      await tester.scrollUntilVisible(find.text('Site 13'), -300, scrollable: find.byType(Scrollable).first);
      await tester.scrollUntilVisible(find.text('Showing 13 to 14 of 14 entries'), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await _wait(tester);

      // Type filter reloads from the API.
      await _tap(tester, find.text('Project Types'));
      await _tap(tester, find.text('Legal Page').last);
      expect(api.calls.last['type'], 'legal_page');
      expect(find.text('No projects found'), findsOneWidget);
      expect(find.text('Try adjusting your search criteria'), findsOneWidget);

      await _tap(tester, find.text('Legal Page').first);
      await _tap(tester, find.text('Project Types').last);
      // Status filter sends the lowercased status.
      await _tap(tester, find.text('All Status'));
      await _tap(tester, find.text('In Progress').last);
      expect(api.calls.last['status'], 'in progress');

      // Search is debounced.
      final before = api.calls.length;
      await tester.enterText(find.byType(TextField), 'Site 1');
      await tester.pump(const Duration(milliseconds: 200));
      expect(api.calls.length, before);
      await tester.pump(const Duration(milliseconds: 400));
      await _wait(tester);
      expect(api.calls.last['search'], 'Site 1');
      expect(tester.takeException(), isNull);

      // List view.
      await tester.enterText(find.byType(TextField), '');
      await tester.pump(const Duration(milliseconds: 600));
      await _wait(tester);
      await _tap(tester, find.byTooltip('List view'));
      expect(find.text('PROJECT'), findsOneWidget);
      expect(find.text('Published'), findsWidgets);
      expect(find.text('site1.example.com'), findsOneWidget);
      expect(find.text('No URL set'), findsWidgets);
      expect(find.text('Mobile App'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('row menu labels per type ($mode)', (tester) async {
      await _pump(tester, dark: dark, api: _FakeApi());
      await _tap(tester, find.byTooltip('List view'));
      final menus = find.byTooltip('Actions');
      // Row 1, a website: Custom Edit.
      await _tap(tester, menus.at(0));
      expect(find.text('Custom Edit'), findsOneWidget);
      expect(find.text('Edit with AI'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await _wait(tester);
      // Row 2, a mobile app: no Custom Edit.
      await _tap(tester, menus.at(1));
      expect(find.text('Custom Edit'), findsNothing);
      expect(find.text('Statistics'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await _wait(tester);
      // Row 3, a converted site: Settings.
      await _tap(tester, menus.at(2));
      expect(find.text('Settings'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('error and retry ($mode)', (tester) async {
      final api = _FakeApi(fail: true);
      await _pump(tester, dark: dark, api: api);
      expect(find.text('Error loading projects: Server is down'), findsOneWidget);
      expect(find.text('No projects here yet'), findsOneWidget);
      await _tap(tester, find.text('Try again'));
      expect(api.calls.length, 2);
      expect(tester.takeException(), isNull);
    });
  }
}
