import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/storage/session_store.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/content/real_estate/real_estate_api.dart';
import 'package:woxelo_desktop/features/content/real_estate/real_estate_categories_screen.dart';
import 'package:woxelo_desktop/features/content/real_estate/real_estate_listings_screen.dart';

final _listings = [
  {
    'id': 1,
    'title': 'Sunny Villa',
    'price': '250000',
    'price_currency': r'$',
    'property_type': 'villa',
    'property_status': 'for_sale',
    'city': 'Lagos',
    'country': 'Nigeria',
    'bedrooms': 4,
    'bathrooms': 3,
    'label': 'featured',
    'status': 'Published',
    'created_at': '2026-11-20T10:00:00Z',
  },
  {
    'id': 2,
    'title': 'City Loft',
    'property_status': 'for_rent',
    'label': 'luxury_homes',
    'status': 'pending',
  },
];

final _categories = [
  {'id': 7, 'name': 'Apartments', 'description': 'Flats in town', 'project_id': 3, 'status': 'Published'},
  {'id': 8, 'name': 'Villas', 'status': 'Pending'},
];

class _FakeApi extends RealEstateApi {
  _FakeApi() : super(ApiClient(SessionStore()));

  final created = <ListingSubmit>[];

  @override
  Future<({List<Map<String, dynamic>> rows, int total})> fetchProperties({int page = 1, String? search, String? status}) async =>
      (rows: _listings.map(Map<String, dynamic>.from).toList(), total: 2);

  @override
  Future<List<Map<String, dynamic>>> fetchCategories({int page = 1, String? search}) async =>
      _categories.map(Map<String, dynamic>.from).toList();

  @override
  Future<List<Map<String, dynamic>>> fetchProjects() async => [
        {'id': 3, 'name': 'Harbor Realty', 'type': 'website'},
        {'id': 4, 'name': 'Legal', 'type': 'legal_page'},
      ];

  @override
  Future<Map<String, dynamic>> createProperty(ListingSubmit d) async {
    created.add(d);
    return {'id': 9};
  }
}

class _Listings extends RealEstateListingsController {
  @override
  Future<RealEstateList> build() async =>
      RealEstateList(rows: _listings.map(Map<String, dynamic>.from).toList(), total: 2);
}

class _Categories extends RealEstateCategoriesController {
  @override
  Future<RealEstateList> build() async =>
      RealEstateList(rows: _categories.map(Map<String, dynamic>.from).toList(), total: 2);
}

Future<Widget> _app(Widget screen, {required bool dark, required _FakeApi api}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      realEstateApiProvider.overrideWithValue(api),
      realEstateListingsProvider.overrideWith(_Listings.new),
      realEstateCategoriesProvider.overrideWith(_Categories.new),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(body: screen),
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

  test('normalizeListing follows the page', () {
    final l = normalizeListing(Map<String, dynamic>.from(_listings[0]));
    expect(l['price'], r'$ 250,000');
    expect(l['dateCreated'], 'Nov 20, 2026');
    expect(l['status'], 'Published');
    final empty = normalizeListing({'id': 3, 'bedrooms': 0});
    expect(empty['price'], '—');
    expect(empty['bedrooms'], '—');
    expect(empty['status'], 'Pending');
  });

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';

    testWidgets('listings page, filters and create drawer ($theme)', (tester) async {
      await setSize(tester);
      final api = _FakeApi();
      await tester.pumpWidget(await _app(const RealEstateListingsScreen(), dark: dark, api: api));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Real Estate Listing Management'), findsOneWidget);
      expect(find.text('Sunny Villa'), findsOneWidget);
      expect(find.text('City Loft'), findsOneWidget);
      expect(find.text(r'$ 250,000'), findsOneWidget);
      expect(find.text('4 bd'), findsOneWidget);
      expect(find.text('Featured'), findsOneWidget);
      expect(find.text('Listings'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Property-status filter.
      await tester.tap(find.text('For Rent'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Sunny Villa'), findsNothing);
      expect(find.text('City Loft'), findsOneWidget);

      // Create drawer: validation toast, then Esc closes it.
      await tester.tap(find.text('Create Real Estate Listing'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Create a New Real Estate Listing'), findsOneWidget);
      expect(find.text('Auto-saves as you type'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(find.text('Harbor Realty (Website)'), findsNothing); // not open yet
      await tester.tap(find.text('Finish'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Please enter a title'), findsOneWidget);

      await tester.tap(find.text('Next Step'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Price Currency'), findsOneWidget);
      expect(find.text('Select a country first'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Create a New Real Estate Listing'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('categories page and drawer ($theme)', (tester) async {
      await setSize(tester);
      final api = _FakeApi();
      await tester.pumpWidget(await _app(const RealEstateCategoriesScreen(), dark: dark, api: api));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Real Estate Categories'), findsWidgets);
      expect(find.text('Apartments'), findsOneWidget);
      expect(find.text('Project 3'), findsOneWidget);
      expect(find.text('Total Categories'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Create Category').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Create a New Real Estate Category'), findsOneWidget);
      await tester.tap(find.text('Create'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Please select a Category'), findsOneWidget);

      // Open the project select and pick the website project.
      await tester.tap(find.text('Select Project'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Harbor Realty (Website)'), findsOneWidget);
      expect(find.text('Legal (Mobile App)'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 4));
    });
  }
}
