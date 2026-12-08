import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/auth_controller.dart';
import '../../shell/data/shell_data.dart';

/// The product and product-category calls the web pages make through
/// useAuth() (contexts/AuthContext.js), with the same endpoints, bodies and
/// response unwrapping.

typedef Json = Map<String, dynamic>;

Json _json(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

/// `result.<key> || result.data?.data || result.data || []`.
List<Json> _rowsOf(dynamic result, List<String> keys) {
  if (result is! Map) return const [];
  for (final k in keys) {
    final v = result[k];
    if (v is List) return v.whereType<Map>().map(_json).toList();
  }
  final data = result['data'];
  if (data is Map && data['data'] is List) return (data['data'] as List).whereType<Map>().map(_json).toList();
  if (data is List) return data.whereType<Map>().map(_json).toList();
  return const [];
}

/// JS truthiness for the `a || b` chains the web uses.
bool truthy(Object? v) => !(v == null || v == false || v == 0 || v == '' || (v is double && v.isNaN));

class ProductsApi {
  ProductsApi(this._api);

  final ApiClient _api;

  // ── Products ───────────────────────────────────────────────────────────────

  /// fetchProducts(page): GET /products?page&per_page=15.
  Future<({List<Json> rows, int total})> fetchProducts({int page = 1}) async {
    final result =
        await _api.get('/products', query: {'page': '$page', 'per_page': '15'}, fallback: 'Failed to fetch products'.tr);
    final rows = _rowsOf(result, const ['products']);
    final data = result is Map ? result['data'] : null;
    final meta = result is Map ? result['meta'] : null;
    final total = [if (data is Map) data['total'], if (meta is Map) meta['total']]
            .map((v) => int.tryParse('$v') ?? 0)
            .firstWhere((v) => v != 0, orElse: () => 0);
    return (rows: rows, total: total == 0 ? rows.length : total);
  }

  /// createProduct(): POST /products as multipart, the FormData built in
  /// AuthContext.createProduct.
  /// The server refuses a product with no other images, which the form says
  /// are optional: then the main image stands in for them.
  static String _otherImages(ProductForm f) {
    final others = f.otherImages.where((s) => s.isNotEmpty).join(',');
    return others.isEmpty ? f.productImage ?? '' : others;
  }

  Future<Json> createProduct(ProductForm f) async {
    final currencyCode = RegExp(r'\(([^)]+)\)').firstMatch(f.currency)?.group(1) ?? f.currency;
    final form = FormData()
      ..fields.addAll([
        MapEntry('project_id', f.projectId),
        MapEntry('category_id', f.category),
        MapEntry('currrency', currencyCode),
        MapEntry('base_price', f.actualPrice),
        MapEntry('discount_price', f.discountPrice),
        MapEntry('productlabel', f.label.isEmpty ? 'featured' : f.label),
        MapEntry('sku', f.sku),
        MapEntry('scheduledatetime', '${f.scheduledatetime.replaceFirst('T', ' ')}:00'),
        MapEntry('sizes', f.productSizes),
        MapEntry('product_sizes', f.productSizes),
        MapEntry('status', f.publishStatus.isEmpty ? 'Published' : f.publishStatus),
        MapEntry('name', f.productName.trim()),
        MapEntry('tags', f.productTags),
        MapEntry('description', f.productDescription.trim()),
        if (f.productImage != null && f.productImage!.isNotEmpty) MapEntry('feature_image', f.productImage!),
        MapEntry('other_images', _otherImages(f)),
      ]);
    final result = await _multipart('/products', form, 'Failed to create product'.tr);
    final r = _json(result);
    return _json(r['product'] ?? r['data']);
  }

  /// updateProduct(id): POST /products/{id} with `_method=PUT`, only the
  /// fields AuthContext.updateProduct sends.
  Future<Json> updateProduct(Object id, ProductForm f) async {
    final fields = <MapEntry<String, String>>[const MapEntry('_method', 'PUT')];
    if (f.projectType == 'mobile_app') {
      fields.add(MapEntry('mobileapp_id', f.projectId));
    } else if (f.projectId.isNotEmpty) {
      fields.add(MapEntry('websitebuilder_id', f.projectId));
    }
    if (f.category.isNotEmpty) fields.add(MapEntry('category_id', f.category));
    if (f.currency.isNotEmpty) {
      fields.add(MapEntry('currrency', RegExp(r'\(([^)]+)\)').firstMatch(f.currency)?.group(1) ?? f.currency));
    }
    fields.add(MapEntry('base_price', f.actualPrice));
    fields.add(MapEntry('discount_price', f.discountPrice));
    if (f.label.isNotEmpty) fields.add(MapEntry('productlabel', f.label));
    if (f.sku.isNotEmpty) fields.add(MapEntry('sku', f.sku));
    if (f.scheduledatetime.isNotEmpty) {
      fields.add(MapEntry('scheduledatetime', '${f.scheduledatetime.replaceFirst('T', ' ')}:00'));
    }
    if (f.productSizes.isNotEmpty) fields.add(MapEntry('sizes', f.productSizes));
    if (f.publishStatus.isNotEmpty) fields.add(MapEntry('publish_status', f.publishStatus));
    if (f.productName.isNotEmpty) fields.add(MapEntry('name', f.productName.trim()));
    if (f.productTags.isNotEmpty) fields.add(MapEntry('tags', f.productTags));
    if (f.productDescription.isNotEmpty) fields.add(MapEntry('description', f.productDescription.trim()));
    if (f.productImage != null && f.productImage!.isNotEmpty) fields.add(MapEntry('feature_image', f.productImage!));
    fields.add(MapEntry('other_images', _otherImages(f)));

    final result = await _multipart('/products/$id', FormData()..fields.addAll(fields), 'Failed to update product'.tr);
    final r = _json(result);
    return r['product'] is Map ? _json(r['product']) : (r['data'] is Map ? _json(r['data']) : r);
  }

  /// deleteProduct(id): DELETE /products/{id}.
  Future<void> deleteProduct(Object id) =>
      _api.delete('/products/$id', fallback: 'Failed to delete product'.tr);

  // ── Product categories ─────────────────────────────────────────────────────

  /// fetchProductCategories(page): GET /product-categories?page&per_page=15.
  Future<List<Json>> fetchCategories({int page = 1}) async {
    final result = await _api.get('/product-categories',
        query: {'page': '$page', 'per_page': '15'}, fallback: 'Failed to fetch product categories'.tr);
    return _rowsOf(result, const ['productcategories', 'categories']);
  }

  /// createProductCategory(): POST /product-categories (JSON).
  Future<Json> createCategory(CategoryForm f) async {
    final result = await _api.post('/product-categories',
        body: {
          'name': f.categoryName.trim(),
          'description': f.categoryDescription.trim(),
          'project_id': f.projectId,
          'status': f.status,
        },
        fallback: 'Failed to create category'.tr);
    final r = _json(result);
    return _json(r['productcategory'] ?? r['category'] ?? r['data']);
  }

  /// updateProductCategory(id): PUT /product-categories/{id}. The web sends
  /// name, description and project_id only — status is not part of the body.
  Future<Json> updateCategory(Object id, CategoryForm f) async {
    final result = await _api.put('/product-categories/$id',
        body: {
          'name': f.categoryName.trim(),
          'description': f.categoryDescription.trim(),
          if (f.projectId.isNotEmpty) 'project_id': f.projectId,
          // Required by the server, though the web leaves it out (and so can't save).
          'status': f.status,
        },
        fallback: 'Failed to update product category'.tr);
    final r = _json(result);
    for (final k in const ['productcategory', 'category', 'data']) {
      if (r[k] is Map) return _json(r[k]);
    }
    return r;
  }

  /// deleteProductCategory(id): DELETE /product-categories/{id}.
  Future<void> deleteCategory(Object id) =>
      _api.delete('/product-categories/$id', fallback: 'Failed to delete product category'.tr);

  // ── Projects (fetchProjects(1, {})) ────────────────────────────────────────

  Future<List<Json>> fetchProjects() async {
    final result = await _api.get('/projects',
        query: {'page': '1', '_t': '${DateTime.now().millisecondsSinceEpoch}'}, fallback: 'Failed to fetch projects'.tr);
    return _rowsOf(result, const ['projects']);
  }

  Future<dynamic> _multipart(String path, FormData form, String fallback) async {
    try {
      final response = await _api.dio.post(path, data: form);
      final data = response.data;
      if (data is Map && data['status'] == false && data['message'] is String) {
        throw ApiException(data['message'] as String, statusCode: response.statusCode);
      }
      return data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: fallback);
    }
  }
}

final productsApiProvider = Provider<ProductsApi>((ref) => ProductsApi(ref.watch(apiClientProvider)));

// ── Form payloads ────────────────────────────────────────────────────────────

/// AddProductModal's `formData`.
class ProductForm {
  ProductForm({
    this.projectId = '',
    this.projectType = '',
    this.category = '',
    this.productImage,
    List<String>? otherImages,
    this.currency = 'Cuban Peso (CUP) - \$',
    this.actualPrice = '',
    this.discountPrice = '',
    this.label = 'featured',
    this.productSizes = '',
    this.publishStatus = 'Published',
    this.productName = '',
    this.productTags = '',
    this.productDescription = '',
    String? sku,
    String? scheduledatetime,
  })  : otherImages = otherImages ?? [],
        sku = sku ?? 'SKU-${DateTime.now().millisecondsSinceEpoch}',
        scheduledatetime = scheduledatetime ?? nowIsoMinutes();

  String projectId;
  String projectType;
  String category;
  String? productImage;
  List<String> otherImages;
  String currency;
  String actualPrice;
  String discountPrice;
  String label;
  String productSizes;
  String publishStatus;
  String productName;
  String productTags;
  String productDescription;
  String sku;
  String scheduledatetime;

  ProductForm copy() => ProductForm(
        projectId: projectId,
        projectType: projectType,
        category: category,
        productImage: productImage,
        otherImages: [...otherImages],
        currency: currency,
        actualPrice: actualPrice,
        discountPrice: discountPrice,
        label: label,
        productSizes: productSizes,
        publishStatus: publishStatus,
        productName: productName,
        productTags: productTags,
        productDescription: productDescription,
        sku: sku,
        scheduledatetime: scheduledatetime,
      );
}

String _two(int n) => n.toString().padLeft(2, '0');

/// `new Date().toISOString().slice(0, 16)` — UTC, like the web.
String nowIsoMinutes() {
  final d = DateTime.now().toUtc();
  return '${d.year}-${_two(d.month)}-${_two(d.day)}T${_two(d.hour)}:${_two(d.minute)}';
}

String isoMinutes(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}T${_two(d.hour)}:${_two(d.minute)}';

/// AddCategoryModal's `formData`.
class CategoryForm {
  const CategoryForm({this.projectId = '', this.categoryName = '', this.categoryDescription = '', this.status = 'Published'});

  final String projectId;
  final String categoryName;
  final String categoryDescription;
  final String status;
}

// ── Lists ────────────────────────────────────────────────────────────────────

class ListState {
  const ListState({this.rows = const [], this.total = 0, this.loading = true, this.error});

  final List<Json> rows;
  final int total;
  final bool loading;
  final String? error;

  ListState copyWith({List<Json>? rows, int? total, bool? loading, String? error, bool clearError = false}) => ListState(
        rows: rows ?? this.rows,
        total: total ?? this.total,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
      );
}

/// product-management/page.jsx's products + pagination + error state. A failed
/// reload keeps the rows already shown, as the web's state does.
class ProductsController extends Notifier<ListState> {
  @override
  ListState build() {
    ref.watch(authControllerProvider.select((s) => s.value?.email));
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    Future.microtask(load);
    return const ListState();
  }

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final res = await ref.read(productsApiProvider).fetchProducts();
      if (!ref.mounted) return;
      state = ListState(rows: res.rows, total: res.total, loading: false);
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loading: false, error: e.message);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loading: false, error: 'Something went wrong'.tr);
    }
  }

  /// Deletes and drops the row locally (setProducts(prev => prev.filter…)).
  Future<void> delete(Object id) async {
    await ref.read(productsApiProvider).deleteProduct(id);
    if (!ref.mounted) return;
    state = state.copyWith(rows: state.rows.where((r) => '${r['id']}' != '$id').toList());
  }
}

final productsProvider = NotifierProvider<ProductsController, ListState>(ProductsController.new);

/// products-categories/page.jsx's categories list.
class ProductCategoriesController extends Notifier<ListState> {
  @override
  ListState build() {
    ref.watch(authControllerProvider.select((s) => s.value?.email));
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    Future.microtask(load);
    return const ListState();
  }

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final rows = await ref.read(productsApiProvider).fetchCategories();
      if (!ref.mounted) return;
      state = ListState(rows: rows, total: rows.length, loading: false);
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loading: false, error: e.message);
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(loading: false, error: 'Failed to load categories'.tr);
    }
  }

  void prepend(Json row) => state = state.copyWith(rows: [row, ...state.rows]);

  void replace(Json row) => state = state.copyWith(
      rows: [for (final r in state.rows) '${r['id']}' == '${row['id']}' ? row : r]);

  Future<void> delete(Object id) async {
    await ref.read(productsApiProvider).deleteCategory(id);
    if (!ref.mounted) return;
    state = state.copyWith(rows: state.rows.where((r) => '${r['id']}' != '$id').toList());
  }
}

final productCategoriesProvider =
    NotifierProvider<ProductCategoriesController, ListState>(ProductCategoriesController.new);

/// The projects list the modals' Project selects read (fetchProjects(1, {})),
/// refetched every time a modal opens.
final productProjectsProvider = FutureProvider.autoDispose<List<Json>>((ref) {
  ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
  return ref.read(productsApiProvider).fetchProjects();
});

/// `projects.filter(p => p.type === 'website' || p.type === 'mobile_app')`.
List<Json> storeProjects(List<Json> projects) =>
    projects.where((p) => p['type'] == 'website' || p['type'] == 'mobile_app').toList();

String projectOptionLabel(Json p) => p['type'] == 'website'
    ? '{name} (Website)'.trf({'name': p['name']})
    : '{name} (Mobile App)'.trf({'name': p['name']});
