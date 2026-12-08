import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/storage/session_store.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/content/products/add_product_dialog.dart';
import 'package:woxelo_desktop/features/content/products/product_categories_screen.dart';
import 'package:woxelo_desktop/features/content/products/products_screen.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';

class _FakeApi extends ApiClient {
  _FakeApi(this.responses) : super(SessionStore());

  final Map<String, Object?> responses;
  final calls = <String>[];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, String? fallback}) async {
    calls.add('GET $path');
    return responses[path];
  }

  @override
  Future<dynamic> delete(String path, {Object? body, String? fallback}) async {
    calls.add('DELETE $path');
    return {'message': 'ok'};
  }

  @override
  Future<dynamic> post(String path, {Object? body, String? fallback}) async {
    calls.add('POST $path $body');
    return {'productcategory': {'id': 99, ...?(body as Map?)}};
  }
}

class _NoUser extends AuthController {
  @override
  Future<AppUser?> build() async => null;
}

class _NoWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);
}

final _responses = <String, Object?>{
  '/products': {
    'products': [
      {
        'id': 1,
        'name': 'Linen Shirt',
        'sku': 'SKU-1',
        'base_price': '2000',
        'discount_price': '1800',
        'currrency': '\$',
        'productlabel': 'featured',
        'product_sizes': 'S, M, L',
        'tags': 'summer,linen,sale',
        'status': 'Published',
        'created_at': '2026-11-20T10:00:00Z',
        'description': 'A breezy shirt',
      },
      {'id': 2, 'name': 'Cap', 'status': 'Pending', 'base_price': 15},
    ],
  },
  '/product-categories': {
    'productcategories': [
      {'id': 5, 'name': 'Electronics', 'project_id': 7, 'status': 'Published', 'platform_type': 'ecommerce'},
      {'id': 6, 'name': 'Pet Supplies', 'project': {'name': 'Pet Shop'}, 'status': 'Pending'},
    ],
  },
  '/projects': {
    'projects': [
      {'id': 7, 'name': 'My Store', 'type': 'website'},
      {'id': 8, 'name': 'Legal', 'type': 'legal_page'},
    ],
  },
};

Widget _app(Widget screen, {required bool dark, required _FakeApi api}) => ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        authControllerProvider.overrideWith(_NoUser.new),
        workspacesProvider.overrideWith(_NoWorkspaces.new),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: Scaffold(body: screen),
      ),
    );

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  Future<void> setSize(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';

    testWidgets('products page, modal and delete ($theme)', (tester) async {
      await setSize(tester);
      final api = _FakeApi(_responses);
      await tester.pumpWidget(_app(const ProductsScreen(), dark: dark, api: api));
      await settle(tester);

      expect(find.text('Product Management'), findsWidgets);
      expect(find.text('Seamlessly Add, Edit, and Showcase Products Across Your Store'), findsOneWidget);
      expect(find.text('Revenue'), findsOneWidget);
      expect(find.text('Linen Shirt'), findsOneWidget);
      expect(find.text('SKU SKU-1'), findsOneWidget);
      expect(find.text('\$ 1,800'), findsOneWidget);
      expect(find.text('\$ 2,000'), findsOneWidget);
      expect(find.text('USD 15'), findsOneWidget);
      expect(find.text('summer, linen'), findsOneWidget);
      expect(find.text('Nov 20, 2026'), findsOneWidget);

      // Status filter.
      await tester.tap(find.text('Pending').first);
      await settle(tester);
      expect(find.text('Linen Shirt'), findsNothing);
      expect(find.text('Cap'), findsOneWidget);
      await tester.tap(find.text('All').first);
      await settle(tester);

      // Add Product sheet: project validation, tab switch, Esc closes.
      await tester.tap(find.text('Add Product').first);
      await settle(tester);
      expect(find.text('Add New Product'), findsOneWidget);
      expect(find.text('Basic Information'), findsOneWidget);
      expect(find.text('Click to open Image Library'), findsOneWidget);
      await tester.tap(find.text('Next Step'));
      await settle(tester);
      expect(find.text('Please select a Project'), findsOneWidget);
      await tester.tap(find.text('Select Project'));
      await settle(tester);
      expect(find.text('My Store (Website)'), findsOneWidget);
      expect(find.textContaining('Legal'), findsNothing);
      await tester.tap(find.text('My Store (Website)'));
      await settle(tester);
      await tester.tap(find.text('Next Step'));
      await settle(tester);
      expect(find.text('Product Name *', findRichText: true), findsOneWidget);
      expect(find.text('Paragraph'), findsOneWidget);
      await tester.tap(find.text('Finish'));
      await settle(tester);
      expect(find.text('Please enter a Product Name'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.text('Add New Product'), findsNothing);

      // Edit opens prefilled.
      await tester.ensureVisible(find.byTooltip('Edit product').first);
      await tester.pump();
      await tester.tap(find.byTooltip('Edit product').first);
      await settle(tester);
      expect(find.text('Edit Product'), findsOneWidget);
      expect(find.text('Save Changes'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester);

      // Delete with confirmation.
      await tester.ensureVisible(find.byTooltip('Delete product').first);
      await tester.pump();
      await tester.tap(find.byTooltip('Delete product').first);
      await settle(tester);
      expect(find.text('Delete product'), findsWidgets);
      await tester.tap(find.widgetWithText(Row, 'Delete product').last);
      await settle(tester);
      expect(api.calls, contains('DELETE /products/1'));
      expect(find.text('Linen Shirt'), findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('categories page and modal ($theme)', (tester) async {
      await setSize(tester);
      final api = _FakeApi(_responses);
      await tester.pumpWidget(_app(const ProductCategoriesScreen(), dark: dark, api: api));
      await settle(tester);

      expect(find.text('Product Categories'), findsOneWidget);
      expect(find.text('Total Categories'), findsOneWidget);
      expect(find.text('Electronics'), findsOneWidget);
      expect(find.text('Project 7'), findsOneWidget);
      expect(find.text('Pet Shop'), findsOneWidget);
      expect(find.text('Ecommerce'), findsWidgets);

      await tester.tap(find.text('Add Category'));
      await settle(tester);
      expect(find.text('Create a New Product Category'), findsOneWidget);
      await tester.tap(find.text('Create'));
      await settle(tester);
      expect(find.text('Please select a Category'), findsOneWidget);

      await tester.tap(find.text('Select Category'));
      await settle(tester);
      await tester.tap(find.text('Toys & Games'));
      await settle(tester);
      await tester.tap(find.text('Select Project'));
      await settle(tester);
      await tester.tap(find.text('My Store (Website)'));
      await settle(tester);
      await tester.tap(find.text('Create'));
      await settle(tester);
      expect(api.calls.where((c) => c.startsWith('POST /product-categories')), hasLength(1));
      expect(find.text('Category created successfully!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(find.text('Create a New Product Category'), findsNothing);
      expect(find.text('Toys & Games'), findsOneWidget);

      // Edit: name is a text field.
      await tester.ensureVisible(find.byTooltip('Edit category').first);
      await tester.pump();
      await tester.tap(find.byTooltip('Edit category').first);
      await settle(tester);
      expect(find.text('Edit Product Category'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(find.text('Edit Product Category'), findsNothing);

      // Toasts time out.
      await tester.pump(const Duration(seconds: 4));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('other_images unwrapping', () {
    expect(parseOtherImages({'other_images': '["https://a.com/x.png","bad"]'}), ['https://a.com/x.png']);
    expect(parseOtherImages({'other_images': 'https://a.com/x.jpg, https://b.com/y.webp'}),
        ['https://a.com/x.jpg', 'https://b.com/y.webp']);
    expect(parseOtherImages({}), isEmpty);
  });
}
