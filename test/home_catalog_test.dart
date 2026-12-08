import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/storage/session_store.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/home/catalog/catalog_section.dart';
import 'package:woxelo_desktop/features/home/catalog/continue_working_card.dart';
import 'package:woxelo_desktop/features/home/catalog/recent_projects.dart';
import 'package:woxelo_desktop/features/projects/widgets/react_project_card.dart';

/// Answers GETs from a path → JSON map.
class _FakeApi extends ApiClient {
  _FakeApi(this.responses) : super(SessionStore());

  final Map<String, Object?> responses;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, String? fallback}) async {
    if (!responses.containsKey(path)) throw Exception('no fake for $path');
    return responses[path];
  }
}

final _now = DateTime.now();
String _ago(Duration d) => _now.subtract(d).toUtc().toIso8601String();

final _siteRows = [
  {
    'id': 11,
    'project_id': 101,
    'slug': 'acme-bakery',
    'name': 'Acme Bakery',
    'published': true,
    'live_url': 'https://acme-bakery.woxelosites.com',
    'address': 'acme-bakery.woxelosites.com',
    'status': 'ready',
    'preview_url': 'https://preview.example/acme',
    'created_at': _ago(const Duration(days: 3)),
    'updated_at': _ago(const Duration(hours: 2)),
  },
  {
    'id': 12,
    'project_id': 102,
    'slug': 'law-firm',
    'name': 'Harbor Law Firm',
    'published': false,
    'status': 'generating',
    'progress': [
      {'message': 'Designing the Contact page (2 of 3)…'}
    ],
    'created_at': _ago(const Duration(days: 1)),
    'updated_at': _ago(const Duration(minutes: 5)),
  },
];

final _appRows = [
  {
    'id': 21,
    'project_id': 201,
    'slug': 'gym-app',
    'name': 'Gym Buddy',
    'published': false,
    'status': 'ready',
    'preview_url': 'https://preview.example/gym',
    'created_at': _ago(const Duration(days: 10)),
    'updated_at': _ago(const Duration(days: 1)),
  },
];

List<CardProject> get _recent => [
      CardProject.recentReact(reactSiteType, _siteRows[1]),
      CardProject.recentReact(reactSiteType, _siteRows[0]),
      CardProject.recentReact(reactAppType, _appRows[0]),
    ];

const _templates = ReactTemplateList(categories: ['business', 'restaurant'], templates: [
  ReactTemplate(slug: 't-1', name: 'Harbor Realty', category: 'business', uses: 3, description: 'Listings and agents'),
  ReactTemplate(slug: 't-2', name: 'Pasta Place', category: 'restaurant', uses: 1, previewUrl: 'https://p.example'),
]);

Widget _app({
  required bool dark,
  List<CardProject>? recent,
  List<CardProject>? history,
  ReactTemplateList templates = _templates,
  String mode = 'react',
}) {
  return ProviderScope(
    overrides: [
      recentProjectsProvider(continueProjectCount).overrideWithValue(AsyncData(recent ?? _recent)),
      modeHistoryProvider(mode).overrideWithValue(AsyncData(history ??
          [for (final r in _siteRows) CardProject.reactWeb(reactSiteType, r)])),
      reactTemplatesProvider(reactSiteType).overrideWithValue(AsyncData(templates)),
      reactTemplatesProvider(reactAppType).overrideWithValue(AsyncData(templates)),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ContinueWorkingSection(),
              CatalogSection(mode: mode),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  Future<void> setSize(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';

    testWidgets('continue card and recent projects render ($theme)', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(_app(dark: dark));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('or continue where you left off'), findsOneWidget);
      expect(find.text("What's next for"), findsOneWidget);
      expect(find.text('Smart suggestions'), findsOneWidget);
      expect(find.text('No preview yet — open it to keep building.'), findsOneWidget);
      expect(find.textContaining('Website · edited'), findsOneWidget);

      // The band, the Recent Project grid and the ProjectCard parts.
      expect(find.text('Recent Project'), findsOneWidget);
      expect(find.text('Templates'), findsOneWidget);
      expect(find.text('View Projects'), findsOneWidget);
      expect(find.text('Refresh'), findsOneWidget);
      expect(find.text('Acme Bakery'), findsOneWidget);
      expect(find.text('https://acme-bakery.woxelosites.com'), findsOneWidget);
      expect(find.text('No URL set'), findsOneWidget);
      expect(find.text('published'), findsOneWidget);
      expect(find.text('draft'), findsOneWidget);
      expect(find.textContaining('Created '), findsNWidgets(2));

      // Project switcher: Harbor Law Firm is newest, so it leads.
      expect(find.text('Harbor Law Firm'), findsNWidgets(2));
      await tester.tap(find.text('Harbor Law Firm').first);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Gym Buddy'), findsOneWidget);
      await tester.tap(find.text('Gym Buddy'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Add onboarding screens').evaluate().isNotEmpty ||
          find.text('Improve the navigation').evaluate().isNotEmpty ||
          find.text('Add sign-in').evaluate().isNotEmpty, isTrue);

      // Refresh steps to the next window of suggestions.
      await tester.tap(find.byTooltip('Show other suggestions'));
      await tester.pump(const Duration(milliseconds: 200));

      // The ⋯ menu and the delete confirmation.
      await tester.ensureVisible(find.byIcon(LucideIcons.ellipsisVertical).first);
      await tester.pump();
      await tester.tap(find.byIcon(LucideIcons.ellipsisVertical).first);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Analytics'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Delete this project?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Delete this project?'), findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('templates tab and use-template dialog ($theme)', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(_app(dark: dark));
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Templates'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('View Templates'), findsOneWidget);
      expect(find.text('Refresh'), findsNothing);
      expect(find.text('Harbor Realty'), findsOneWidget);
      expect(find.text('Used 3 times'), findsOneWidget);
      expect(find.text('Used once'), findsOneWidget);
      expect(find.text('Preview'), findsOneWidget);
      expect(find.text('Real estate'), findsNothing);

      await tester.tap(find.text('Restaurant').first);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Harbor Realty'), findsNothing);
      expect(find.text('Pasta Place'), findsOneWidget);

      await tester.ensureVisible(find.text('Use template'));
      await tester.pump();
      await tester.tap(find.text('Use template'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Use this template'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '9 lives');
      await tester.tap(find.text('Create'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text("The name can't start with a number."), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Use this template'), findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('empty states ($theme)', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(_app(
        dark: dark,
        history: const [],
        templates: const ReactTemplateList(categories: [], templates: []),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('No projects yet'), findsOneWidget);
      expect(find.text('Your recently created React websites will appear here.'), findsOneWidget);

      await tester.tap(find.text('Templates'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('No website templates yet'), findsOneWidget);
      expect(find.text('Build a website template'), findsOneWidget);

      // Nothing built: no continue card, and Templates is the only tab.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(dark: dark, recent: const [], mode: 'reactMobile', history: const []));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('or continue where you left off'), findsNothing);
      expect(find.text('Recent Project'), findsNothing);
      expect(find.text('View Templates'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('React project card, table, tile and menu ($theme)', (tester) async {
      await setSize(tester);
      final projects = [
        CardProject.reactWeb(reactSiteType, _siteRows[0]),
        CardProject.reactWeb(reactSiteType, _siteRows[1]),
        CardProject.reactApp(_appRows[0]),
        CardProject.reactConverter(const {'slug': 'conv', 'name': 'Shop App', 'icon': '', 'color': '#22aa66'}),
      ];
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: NewProjectMenu(label: 'New project', onStart: (_) {}, onBrowseTemplates: () {}),
                ),
                const SizedBox(height: 16),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: StartNewTile(onStart: (_) {}, onRefresh: () {})),
                  const SizedBox(width: 20),
                  for (final p in projects.take(3)) ...[
                    Expanded(child: ReactProjectCard(project: p)),
                    const SizedBox(width: 20),
                  ],
                ]),
                const SizedBox(height: 24),
                ReactProjectsTable(projects: projects),
              ]),
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Start something new'), findsOneWidget);
      expect(find.text('Live'), findsNWidgets(2));
      expect(find.text('Building'), findsNWidgets(2));
      expect(find.text('Building your website'), findsOneWidget);
      expect(find.text('Not published'), findsWidgets);
      expect(find.text('Shop App'), findsOneWidget);

      await tester.tap(find.text('New project'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Start from a template'), findsOneWidget);
      expect(find.text('Build a sales funnel template'), findsOneWidget);
      await tester.tap(find.text('Build a website template'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('New website template'), findsOneWidget);
      expect(find.text('What makes a good template'), findsOneWidget);
      await tester.tap(find.text('Build template'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Enter a name.'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('New website template'), findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('recent projects merge, rank and slice', () async {
    final api = _FakeApi({
      '/projects': {
        'projects': [
          {
            'id': 101,
            'name': 'Acme (as /projects lists it)',
            'type': 'website',
            'item': {'updated_at': _ago(const Duration(days: 30))},
          },
          {
            'id': 900,
            'name': 'Legal Page',
            'type': 'legal_page',
            'item': {'title': 'Privacy Policy for Acme', 'slug': 'pp', 'type': 'Privacy Policy', 'updated_at': _ago(const Duration(minutes: 1))},
          },
        ],
      },
      '/react-sites': {'sites': _siteRows},
      '/react-apps': {'sites': _appRows},
      '/react-funnels': {'funnels': []},
      // /app-converters missing: that list failing leaves the others.
    });
    final rows = await fetchRecentProjects(api, 3);
    expect(rows.map((r) => r.name), ['Privacy Policy for Acme', 'Harbor Law Firm', 'Acme Bakery']);
    expect(rows.first.category?.label, 'Privacy Policy');
    expect(aiEditUrl(rows[1]), '/react-site-builder/law-firm');

    final history = await fetchModeHistory(api, 'reactMobile');
    expect(history.single.thumbnailPhone, isTrue);
    expect(cardStatusOf(history.single), CardStatus.draft);
    await expectLater(fetchModeHistory(api, 'reactConverter'), throwsA(isA<HistoryLoadError>()));
  });

  test('suggestions, relative time and helpers', () {
    final p = CardProject.recentReact(reactSiteType, _siteRows[0]);
    expect(suggestionsFor(p), hasLength(3));
    expect(suggestionsFor(p, 1).first.title, isNot(suggestionsFor(p).first.title));
    expect(formatRelativeTime(_now.subtract(const Duration(seconds: 10))), 'just now');
    expect(formatRelativeTime(_now.subtract(const Duration(hours: 3))), '3 hours ago');
    expect(formatRelativeTime(_now.subtract(const Duration(hours: 25))), 'yesterday');
    expect(formatRelativeTime(_now.subtract(const Duration(days: 8))), 'last week');
    expect(timeAgo(_now.subtract(const Duration(minutes: 5))), '5m ago');
    expect(categoryLabel('product-launch'), 'Product launch');
    expect(categoryLabel('real-estate'), 'Real estate');
    expect(templateNameProblem('  '), 'Enter a name.');
    expect(canCarryPrompt(p), isTrue);
  });
}
