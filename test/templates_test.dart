import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/home/catalog/catalog_section.dart';
import 'package:woxelo_desktop/features/projects/widgets/react_project_card.dart';
import 'package:woxelo_desktop/features/shell/nav_registry.dart';
import 'package:woxelo_desktop/features/templates/template_dialogs.dart';
import 'package:woxelo_desktop/features/templates/template_manager_screen.dart';
import 'package:woxelo_desktop/features/templates/templates_api.dart';
import 'package:woxelo_desktop/features/templates/templates_screen.dart';

final _siteTemplates = ReactTemplateList(categories: const ['restaurant', 'real-estate'], templates: [
  ReactTemplate(
    slug: 'harbor',
    name: 'Harbor Realty',
    category: 'real-estate',
    uses: 4,
    description: 'Listings and agents',
    previewUrl: 'https://p/h',
    createdAt: DateTime.utc(2026, 11, 1),
  ),
  ReactTemplate(slug: 'trattoria', name: 'Trattoria', category: 'restaurant', createdAt: DateTime.utc(2026, 11, 20)),
]);

const _appTemplates = ReactTemplateList(categories: ['food'], templates: [
  ReactTemplate(slug: 'bakery', name: 'Bakery Rewards', category: 'food', uses: 1, previewUrl: 'https://p/b'),
]);

/// Serves each product's list, counting loads; [failFor] answers with an error.
class _Gallery {
  _Gallery({this.failFor = const {}});

  final Set<String> failFor;
  final loads = <String>[];

  Future<ReactTemplateList> load(String type) async {
    loads.add(type);
    if (failFor.contains(type)) throw const ApiException('Templates are resting');
    return switch (type) {
      reactSiteType => _siteTemplates,
      reactAppType => _appTemplates,
      _ => const ReactTemplateList(categories: [], templates: []),
    };
  }
}

class _FakeTemplatesApi implements TemplatesApi {
  final saved = <Map<String, Object?>>[];
  final removed = <String>[];
  bool failRemove = false;

  @override
  Future<String?> saveDetails(TemplateProduct product, String slug,
      {required bool editing, required String name, required String category, required String description}) async {
    saved.add({'slug': slug, 'editing': editing, 'name': name, 'category': category, 'description': description});
    return null;
  }

  @override
  Future<String?> remove(TemplateProduct product, String slug) async {
    if (failRemove) throw const ApiException('Template is in use');
    removed.add(slug);
    return 'Website deleted';
  }
}

Future<void> _pump(WidgetTester tester, Widget screen,
    {required bool dark, required _Gallery gallery, _FakeTemplatesApi? api}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      reactTemplatesProvider.overrideWith((ref, type) => gallery.load(type)),
      templatesApiProvider.overrideWithValue(api ?? _FakeTemplatesApi()),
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

List<String> _cardOrder(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => t.data)
    .whereType<String>()
    .where((s) => s == 'Harbor Realty' || s == 'Trattoria')
    .toList();

TemplateManagerScreen _manager() {
  final (type, title, crumb) = TemplateManagerScreen.routes['/website-template']!;
  return TemplateManagerScreen(type: type, title: title, crumb: crumb);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('helpers and registry', () {
    expect(managerDate(DateTime.utc(2026, 11, 20, 10)), 'Nov 20, 2026');
    expect(managerDate(null), '—');
    for (final p in ['/templates', ...TemplateManagerScreen.routes.keys]) {
      expect(pendingScreens.containsKey(p), isFalse, reason: p);
      expect(nativeScreens.containsKey(p), isTrue, reason: p);
    }
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('templates page: search, sort, products ($mode)', (tester) async {
      final gallery = _Gallery();
      await _pump(tester, const TemplatesScreen(), dark: dark, gallery: gallery);
      expect(find.text('Templates'), findsOneWidget);
      expect(find.text('Harbor Realty'), findsOneWidget);
      expect(find.text('Used 4 times'), findsOneWidget);
      expect(find.text('Restaurant'), findsWidgets, reason: 'the response sends categories');
      expect(find.text('Beauty'), findsNothing);
      expect(_cardOrder(tester), ['Trattoria', 'Harbor Realty'], reason: 'newest first');
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Newest first'));
      await _tap(tester, find.text('Name A–Z').last);
      expect(_cardOrder(tester), ['Harbor Realty', 'Trattoria']);

      // Search reads descriptions too.
      await tester.enterText(find.byType(TextField).first, 'agents');
      await _wait(tester);
      expect(find.text('Trattoria'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'zzz');
      await _wait(tester);
      expect(find.text('No templates match'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '');
      await _wait(tester);

      // Funnels: empty, and no second build button in the empty state.
      await _tap(tester, find.text('Sales funnels'));
      expect(find.text('No sales funnel templates yet'), findsOneWidget);
      expect(find.text('Build a sales funnel template'), findsOneWidget);
      expect(find.text('Lead magnet'), findsOneWidget, reason: 'built-in categories when the response has none');
      await _tap(tester, find.text('Websites'));
      await _tap(tester, find.text('Sales funnels'));
      expect(gallery.loads, [reactSiteType, reactFunnelType], reason: 'each product loads once');

      await _tap(tester, find.text('Build a sales funnel template'));
      expect(find.text('New sales funnel template'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('templates page opens on ?type ($mode)', (tester) async {
      await _pump(tester, const TemplatesScreen(initialType: reactAppType), dark: dark, gallery: _Gallery());
      expect(find.text('Bakery Rewards'), findsOneWidget);
      expect(find.text('Used once'), findsOneWidget);
      expect(find.text('Build a mobile app template'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('template builder: list, details, delete ($mode)', (tester) async {
      final gallery = _Gallery();
      final api = _FakeTemplatesApi();
      await _pump(tester, _manager(), dark: dark, gallery: gallery, api: api);
      expect(find.text('Website Template Management'), findsOneWidget);
      expect(find.text('Website Template'), findsOneWidget, reason: 'breadcrumb');
      expect(find.text('Harbor Realty'), findsOneWidget);
      expect(find.text('Nov 20, 2026'), findsOneWidget);
      expect(find.text('No preview yet'), findsOneWidget, reason: 'Trattoria has no preview');
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byType(TextField), 'zzz');
      await _wait(tester);
      expect(find.text('Try another search.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await _wait(tester);
      final before = gallery.loads.length;

      // Details: saves and reloads.
      await _tap(tester, find.text('Details').last);
      expect(find.text('Template details'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), 'Harbor Homes');
      await _tap(tester, find.text('Save details'));
      expect(api.saved.single, {
        'slug': 'harbor',
        'editing': true,
        'name': 'Harbor Homes',
        'category': 'real-estate',
        'description': 'Listings and agents',
      });
      expect(find.text('Template details saved.'), findsOneWidget);
      expect(find.text('Template details'), findsNothing);
      expect(gallery.loads.length, before + 1);

      // Delete: a failure keeps the card; success hides it.
      api.failRemove = true;
      await _tap(tester, find.byTooltip('Delete template').first);
      expect(find.text('Are you sure you want to delete'), findsOneWidget);
      await _tap(tester, find.text('Delete'));
      expect(find.text('Template is in use'), findsOneWidget);
      expect(find.text('Trattoria'), findsOneWidget);

      api.failRemove = false;
      await _tap(tester, find.byTooltip('Delete template').first);
      await _tap(tester, find.text('Delete'));
      expect(api.removed, ['trattoria']);
      expect(find.text('Website deleted'), findsOneWidget);
      expect(find.text('Trattoria'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('template builder: load error and retry ($mode)', (tester) async {
      final gallery = _Gallery(failFor: {reactSiteType});
      await _pump(tester, _manager(), dark: dark, gallery: gallery);
      expect(find.text('Templates are resting'), findsOneWidget);
      final before = gallery.loads.length;
      await _tap(tester, find.text('Try again'));
      expect(gallery.loads.length, before + 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('save as template dialog ($mode)', (tester) async {
      final api = _FakeTemplatesApi();
      await _pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showTemplateDetailsDialog(context,
                product: templateProduct(reactAppType), slug: 'gym', name: 'Gym Buddy', editing: false),
            child: const Text('open'),
          ),
        ),
        dark: dark,
        gallery: _Gallery(),
        api: api,
      );
      await _tap(tester, find.text('open'));
      expect(find.text('Save as a template'), findsOneWidget);
      expect(find.text('Gym Buddy template'), findsOneWidget);
      expect(find.textContaining("aren't copied"), findsOneWidget);
      expect(find.text('Store'), findsOneWidget, reason: "an app's first category");

      await tester.enterText(find.byType(TextField).first, '3 Gyms');
      await _tap(tester, find.text('Create template'));
      expect(find.text("The name can't start with a number."), findsOneWidget);
      expect(api.saved, isEmpty);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Save as a template'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
