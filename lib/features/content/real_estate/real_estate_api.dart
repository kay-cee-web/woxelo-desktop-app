import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/auth_controller.dart';
import '../../shell/data/shell_data.dart';

/// The real-estate calls of the web AuthContext (fetch/create/update/delete
/// RealEstateProperty and RealEstateCategory, fetchProjects) plus the AI
/// writer's `/project/generate-content`, with the same endpoints, bodies and
/// response unwrapping.

// ── JS truthiness helpers ───────────────────────────────────────────────────

/// `!!v` in JavaScript.
bool truthy(Object? v) =>
    !(v == null || v == false || v == '' || (v is num && (v == 0 || v.isNaN)));

/// `a || b || c`: the first truthy value, else the last one.
Object? jsOr(List<Object?> values) => values.firstWhere(truthy, orElse: () => values.last);

/// `v || ''` as a string.
String jsStr(Object? v) => truthy(v) ? '$v' : '';

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _rows(Object? v) =>
    v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];

class RealEstateApi {
  RealEstateApi(this._api);

  final ApiClient _api;

  // ── Properties ────────────────────────────────────────────────────────────

  /// fetchRealEstateProperties(page, filters): GET /realestate-properties.
  Future<({List<Map<String, dynamic>> rows, int total})> fetchProperties({int page = 1, String? search, String? status}) async {
    final result = _map(await _api.get('/realestate-properties',
        query: {
          'page': '$page',
          'per_page': '15',
          if (truthy(search)) 'search': search,
          if (truthy(status)) 'status': status,
        },
        fallback: 'Failed to fetch real estate properties'.tr));
    final data = result['data'];
    final raw = jsOr([
      result['realestateproperties'],
      result['properties'],
      data is Map ? data['data'] : null,
      data,
      const <Object?>[],
    ]);
    final rows = _rows(raw);
    final total = jsOr([data is Map ? data['total'] : null, _map(result['meta'])['total'], rows.length]);
    return (rows: rows, total: int.tryParse('$total') ?? rows.length);
  }

  /// createRealEstateProperty: multipart POST /realestate-properties.
  /// The server refuses a listing with no other images, which the form says
  /// are optional: then the main image stands in for them.
  static String _otherImages(ListingSubmit d) {
    final others = d.otherImages.where((s) => s.isNotEmpty).join(',');
    return others.isEmpty ? d.featureImage ?? '' : others;
  }

  Future<Map<String, dynamic>> createProperty(ListingSubmit d) async {
    final fields = <MapEntry<String, String>>[
      MapEntry('project_id', d.projectId),
      MapEntry('title', d.title.trim()),
      MapEntry('description', d.description.trim()),
      MapEntry('category_id', d.category),
      MapEntry('status', d.publishStatus.isEmpty ? 'Publish' : d.publishStatus),
      MapEntry('label', d.label.isEmpty ? 'Featured' : d.label),
      MapEntry('video_url', d.videoUrl.trim()),
      MapEntry('tags', d.hashTags.trim()),
      MapEntry('price', d.price),
      MapEntry('price_currency', d.priceCurrency.isEmpty ? 'USD' : d.priceCurrency),
      MapEntry('property_type', d.propertyType),
      MapEntry('property_status', d.propertyStatus),
      MapEntry('bedrooms', d.bedrooms),
      MapEntry('bathrooms', d.bathrooms),
      MapEntry('living_area', d.squareFeet),
      MapEntry('country', d.country.trim()),
      MapEntry('city', d.city.trim()),
      MapEntry('address', d.address.trim()),
      MapEntry('features', d.features.trim()),
      MapEntry('contact_name', d.contactName.trim()),
      MapEntry('contact_email', d.contactEmail.trim()),
      MapEntry('contact_phone', d.contactPhone.trim()),
      if (d.featureImage != null && d.featureImage!.isNotEmpty) MapEntry('image', d.featureImage!),
      MapEntry('other_images', _otherImages(d)),
    ];
    final result = _map(await _multipart('/realestate-properties', fields, 'Failed to create property'.tr));
    return _map(jsOr([result['realestateproperty'], result['property'], result['data'], <String, dynamic>{}]));
  }

  /// updateRealEstateProperty: multipart POST /realestate-properties/{id}
  /// with `_method=PUT`; empty fields are left out, as on the web.
  Future<Map<String, dynamic>> updateProperty(Object id, ListingSubmit d) async {
    void add(List<MapEntry<String, String>> f, String key, String value, {bool trim = false}) {
      if (value.isNotEmpty) f.add(MapEntry(key, trim ? value.trim() : value));
    }

    final fields = <MapEntry<String, String>>[const MapEntry('_method', 'PUT')];
    add(fields, 'project_id', d.projectId);
    add(fields, 'title', d.title, trim: true);
    add(fields, 'description', d.description, trim: true);
    add(fields, 'category_id', d.category);
    add(fields, 'publish_status', d.publishStatus);
    add(fields, 'label', d.label);
    add(fields, 'video_url', d.videoUrl, trim: true);
    add(fields, 'tags', d.hashTags, trim: true);
    add(fields, 'price', d.price);
    add(fields, 'price_currency', d.priceCurrency);
    add(fields, 'property_type', d.propertyType);
    add(fields, 'property_status', d.propertyStatus);
    add(fields, 'bedrooms', d.bedrooms);
    add(fields, 'bathrooms', d.bathrooms);
    add(fields, 'living_area', d.squareFeet);
    add(fields, 'country', d.country, trim: true);
    add(fields, 'city', d.city, trim: true);
    add(fields, 'address', d.address, trim: true);
    add(fields, 'features', d.features, trim: true);
    add(fields, 'contact_name', d.contactName, trim: true);
    add(fields, 'contact_email', d.contactEmail, trim: true);
    add(fields, 'contact_phone', d.contactPhone, trim: true);
    if (d.featureImage != null && d.featureImage!.isNotEmpty) fields.add(MapEntry('image', d.featureImage!));
    fields.add(MapEntry('other_images', _otherImages(d)));
    final result = _map(await _multipart('/realestate-properties/$id', fields, 'Failed to update property'.tr));
    return _map(jsOr([result['realestateproperty'], result['property'], result['data'], result]));
  }

  /// deleteRealEstateProperty: DELETE /realestate-properties/{id}.
  Future<void> deleteProperty(Object id) =>
      _api.delete('/realestate-properties/$id', fallback: 'Failed to delete property'.tr);

  // ── Categories ────────────────────────────────────────────────────────────

  /// fetchRealEstateCategories(page): GET /realestate-categories.
  Future<List<Map<String, dynamic>>> fetchCategories({int page = 1, String? search}) async {
    final result = _map(await _api.get('/realestate-categories',
        query: {'page': '$page', 'per_page': '15', if (truthy(search)) 'search': search},
        fallback: 'Failed to fetch real estate categories'.tr));
    final data = result['data'];
    return _rows(jsOr([
      result['realestatecategories'],
      result['categories'],
      data is Map ? data['data'] : null,
      data,
      const <Object?>[],
    ]));
  }

  /// createRealEstateCategory: JSON POST /realestate-categories.
  Future<Map<String, dynamic>> createCategory(
      {required String name, required String description, required String projectId, required String status}) async {
    final result = _map(await _api.post('/realestate-categories',
        body: {
          'name': name.trim(),
          'description': description.trim(),
          'project_id': projectId,
          'status': status,
        },
        fallback: 'Failed to create category'.tr));
    return _map(jsOr([result['realestatecategory'], result['category'], result['data'], <String, dynamic>{}]));
  }

  /// updateRealEstateCategory: JSON PUT /realestate-categories/{id}. The web
  /// sends no status here, so neither does this.
  Future<Map<String, dynamic>> updateCategory(Object id,
      {required String name, required String description, required String projectId, required String status}) async {
    final result = _map(await _api.put('/realestate-categories/$id',
        body: {
          'name': name.trim(),
          'description': description.trim(),
          if (projectId.isNotEmpty) 'project_id': projectId,
          // Required by the server, though the web leaves it out (and so can't save).
          'status': status,
        },
        fallback: 'Failed to update real estate category'.tr));
    return _map(jsOr([result['realestatecategory'], result['category'], result['data'], result]));
  }

  /// deleteRealEstateCategory: DELETE /realestate-categories/{id}.
  Future<void> deleteCategory(Object id) =>
      _api.delete('/realestate-categories/$id', fallback: 'Failed to delete real estate category'.tr);

  // ── Shared ────────────────────────────────────────────────────────────────

  /// fetchProjects(1, {}): GET /projects?page=1&_t=… (never cached).
  Future<List<Map<String, dynamic>>> fetchProjects() async {
    final result = await _api.get('/projects',
        query: {'page': '1', '_t': '${DateTime.now().millisecondsSinceEpoch}'},
        fallback: 'Failed to load projects. Please try again.'.tr);
    final m = _map(result);
    final data = m['data'];
    final list = jsOr([m['projects'], data is Map ? data['data'] : null, data, const <Object?>[]]);
    if (list is! List) throw ApiException('Unexpected response format: projects is not an array'.tr);
    return _rows(list);
  }

  /// AIWritingPanel.run(): POST /project/generate-content.
  Future<String> generateContent({required String prompt, required String type}) async {
    final data = await _api.post('/project/generate-content',
        body: {'prompt': prompt, 'type': type, 'length': 'medium'},
        fallback: 'Failed to generate content. Please try again.'.tr);
    if (data is String) return data;
    if (data is Map) return '${data['content'] ?? data['text'] ?? ''}';
    return '';
  }

  Future<dynamic> _multipart(String path, List<MapEntry<String, String>> fields, String fallback) async {
    final form = FormData()..fields.addAll(fields);
    try {
      final response = await _api.dio.post(path, data: form);
      return response.data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: fallback);
    }
  }
}

final realEstateApiProvider = Provider<RealEstateApi>((ref) => RealEstateApi(ref.watch(apiClientProvider)));

/// The listing form as handleSubmit hands it to create/update (priceCurrency
/// already reduced to its symbol).
class ListingSubmit {
  const ListingSubmit({
    required this.projectId,
    required this.category,
    required this.featureImage,
    required this.otherImages,
    required this.publishStatus,
    required this.label,
    required this.videoUrl,
    required this.title,
    required this.hashTags,
    required this.description,
    required this.price,
    required this.priceCurrency,
    required this.propertyType,
    required this.propertyStatus,
    required this.bedrooms,
    required this.bathrooms,
    required this.squareFeet,
    required this.country,
    required this.city,
    required this.features,
    required this.address,
    required this.contactName,
    required this.contactEmail,
    required this.contactPhone,
  });

  final String projectId;
  final String category;
  final String? featureImage;
  final List<String> otherImages;
  final String publishStatus;
  final String label;
  final String videoUrl;
  final String title;
  final String hashTags;
  final String description;
  final String price;
  final String priceCurrency;
  final String propertyType;
  final String propertyStatus;
  final String bedrooms;
  final String bathrooms;
  final String squareFeet;
  final String country;
  final String city;
  final String features;
  final String address;
  final String contactName;
  final String contactEmail;
  final String contactPhone;
}

// ── Page state ──────────────────────────────────────────────────────────────

class RealEstateList {
  const RealEstateList({this.rows = const [], this.total = 0, this.error});

  final List<Map<String, dynamic>> rows;
  final int total;

  /// The load error the page prints under the collection.
  final String? error;
}

/// real-estate-management/page.jsx: loadListings(1). Reloads when the account
/// or active workspace changes.
class RealEstateListingsController extends AsyncNotifier<RealEstateList> {
  @override
  Future<RealEstateList> build() async {
    ref.watch(authControllerProvider.select((s) => s.value?.email));
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    return _load(const RealEstateList());
  }

  Future<RealEstateList> _load(RealEstateList previous) async {
    try {
      final r = await ref.read(realEstateApiProvider).fetchProperties(page: 1);
      return RealEstateList(rows: r.rows, total: r.total);
    } on ApiException catch (e) {
      return RealEstateList(rows: previous.rows, total: previous.total, error: e.message);
    } catch (e) {
      return RealEstateList(rows: previous.rows, total: previous.total, error: 'Something went wrong'.tr);
    }
  }

  Future<void> reload() async {
    final previous = state.value ?? const RealEstateList();
    state = const AsyncLoading();
    state = AsyncData(await _load(previous));
  }

  /// `setListings(prev => prev.filter(l => l.id !== row.id))` — the total the
  /// stat card shows stays the server's, as on the web.
  void remove(Object? id) {
    final s = state.value;
    if (s == null) return;
    state = AsyncData(RealEstateList(rows: s.rows.where((r) => '${r['id']}' != '$id').toList(), total: s.total));
  }
}

final realEstateListingsProvider =
    AsyncNotifierProvider<RealEstateListingsController, RealEstateList>(RealEstateListingsController.new);

/// real-estate-categories/page.jsx: fetchRealEstateCategories(1).
class RealEstateCategoriesController extends AsyncNotifier<RealEstateList> {
  @override
  Future<RealEstateList> build() async {
    ref.watch(authControllerProvider.select((s) => s.value?.email));
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    try {
      final rows = await ref.read(realEstateApiProvider).fetchCategories(page: 1);
      return RealEstateList(rows: rows, total: rows.length);
    } on ApiException catch (e) {
      return RealEstateList(error: e.message.isEmpty ? 'Failed to load categories'.tr : e.message);
    }
  }

  void _set(List<Map<String, dynamic>> rows) => state = AsyncData(RealEstateList(rows: rows, total: rows.length));

  /// handleCategoryCreated: prepend.
  void added(Map<String, dynamic> cat) => _set([cat, ...?state.value?.rows]);

  /// handleCategoryUpdated: replace by id.
  void updated(Map<String, dynamic> cat) =>
      _set([for (final c in state.value?.rows ?? const <Map<String, dynamic>>[]) '${c['id']}' == '${cat['id']}' ? cat : c]);

  void remove(Object? id) => _set((state.value?.rows ?? const []).where((c) => '${c['id']}' != '$id').toList());
}

final realEstateCategoriesProvider =
    AsyncNotifierProvider<RealEstateCategoriesController, RealEstateList>(RealEstateCategoriesController.new);
