import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../shell/data/shell_data.dart';
import '../../../core/i18n/i18n.dart';

/// The course and course-category calls from the web AuthContext
/// (fetchCourses, createCourse, updateCourse, deleteCourse,
/// fetchCourseCategories, createCourseCategory, updateCourseCategory,
/// deleteCourseCategory, fetchProjects) plus the AI writer's
/// `/project/generate-content`, each with the same endpoint, method, body and
/// response parsing.

typedef Json = Map<String, dynamic>;

/// JavaScript truthiness, for porting `a || b` chains faithfully.
bool truthy(Object? v) => v != null && v != false && v != 0 && v != '' && !(v is double && v.isNaN);

Object? firstTruthy(Iterable<Object?> values) {
  for (final v in values) {
    if (truthy(v)) return v;
  }
  return null;
}

/// `String(x)` as JavaScript prints it (`5`, not `5.0`).
String jsString(Object? v) {
  if (v == null) return '';
  if (v is double) {
    if (v.isNaN) return 'NaN';
    if (v.isFinite && v == v.truncateToDouble()) return v.toInt().toString();
  }
  return '$v';
}

/// `Number(x)`.
num jsNumber(Object? v) {
  if (v == null || v == '') return 0;
  if (v is num) return v;
  if (v is bool) return v ? 1 : 0;
  return num.tryParse('$v'.trim()) ?? double.nan;
}

List<Json> _maps(Object? v) => v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Json>[];

Json _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

/// `formatValidationErrors` in AuthContext.js.
String formatValidationErrors(Object? errors) {
  if (errors is! Map) return '';
  return errors.values
      .map((m) => m is List ? m.map((e) => '$e').join(' ') : '$m')
      .where((s) => s.isNotEmpty)
      .join(' ');
}

/// `slugify` in PreviewPublishStep.jsx.
String slugify(Object? value) => '${value ?? ''}'
    .toLowerCase()
    .trim()
    .replaceAll(RegExp(r'[^a-z0-9\s-]'), '')
    .replaceAll(RegExp(r'\s+'), '-')
    .replaceAll(RegExp(r'-+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

class CoursesApi {
  CoursesApi(this._client);

  final ApiClient _client;

  Dio get _dio => _client.dio;

  // ── Courses ────────────────────────────────────────────────────────────────

  /// GET /courses → `result.data?.data || result.data || result.courses || []`.
  Future<List<Json>> fetchCourses() async {
    final result = await _client.get('/courses', fallback: 'Failed to fetch courses'.tr);
    if (result is! Map) return [];
    final data = result['data'];
    final list = firstTruthy([data is Map ? data['data'] : null, data, result['courses']]);
    return _maps(list);
  }

  /// POST /courses (multipart). Succeeds only on `status === true || success === true`.
  Future<({Json course, String message})> createCourse(FormData body) async {
    final result = await _multipart('/courses', body, 'An error occurred while creating course'.tr);
    final r = _map(result);
    if (r['status'] == true || r['success'] == true) {
      return (
        course: _map(firstTruthy([r['data'], r['course'], r])),
        message: truthy(r['message']) ? '${r['message']}' : 'Course created successfully'.tr,
      );
    }
    final fieldErrors = r['errors'] ?? (r['data'] is Map ? r['data']['errors'] : null);
    final msg = firstTruthy([formatValidationErrors(fieldErrors), r['message'], r['error']]);
    throw ApiException(msg == null ? 'An error occurred while creating course'.tr : '$msg');
  }

  /// POST /courses/{id} with `_method=PUT`. Fails on a non-2xx or `status === false`.
  Future<({Json course, String message})> updateCourse(Object id, FormData body) async {
    body.fields.add(const MapEntry('_method', 'PUT'));
    final result = await _multipart('/courses/$id', body, 'Could not update course'.tr);
    final r = _map(result);
    if (r['status'] == false) {
      final fieldErrors = r['errors'] ?? (r['data'] is Map ? r['data']['errors'] : null);
      final msg = firstTruthy([formatValidationErrors(fieldErrors), r['message'], r['error']]);
      throw ApiException(msg == null ? 'Course update failed'.tr : '$msg');
    }
    return (
      course: _map(firstTruthy([r['course'], r['data'], r])),
      message: truthy(r['message']) ? '${r['message']}' : 'Course updated successfully'.tr,
    );
  }

  /// DELETE /courses/{id}.
  Future<String> deleteCourse(Object id) async {
    final data = _map(await _client.delete('/courses/$id', fallback: 'Failed to delete course'.tr));
    if (truthy(data['success']) || truthy(data['status'])) {
      return truthy(data['message']) ? '${data['message']}' : 'Course deleted successfully'.tr;
    }
    throw ApiException(truthy(data['message']) ? '${data['message']}' : 'Failed to delete course'.tr);
  }

  // ── Course categories ──────────────────────────────────────────────────────

  /// GET /course-categories?page=&per_page=15.
  Future<List<Json>> fetchCourseCategories([int page = 1]) async {
    final result = await _client.get('/course-categories',
        query: {'page': '$page', 'per_page': '15'}, fallback: 'Failed to fetch course categories'.tr);
    if (result is! Map) return [];
    final data = result['data'];
    final raw = firstTruthy([
      result['coursecategory'],
      result['coursecategories'],
      result['categories'],
      data is Map ? data['data'] : null,
      data,
    ]);
    return _maps(raw);
  }

  /// POST /course-categories (JSON, via postProxy).
  Future<Json> createCourseCategory(Json category) async {
    final payload = {
      'name': '${category['name'] ?? ''}'.trim(),
      'description': '${category['description'] ?? ''}'.trim(),
      'project_id': category['project_id'],
      'platform_type': truthy(category['platform_type']) ? category['platform_type'] : '',
      'status': category['status'] ?? 'publish',
    };
    final result = _map(await _client.post('/course-categories', body: payload, fallback: 'Failed to create category'.tr));
    if (result['status'] == true || truthy(result['success'])) {
      return _map(firstTruthy([result['data'], result['category'], result]));
    }
    final msg = firstTruthy([result['message'], result['error']]);
    throw ApiException(msg == null ? 'Failed to create category'.tr : '$msg');
  }

  /// POST /course-categories/{id} (multipart, `_method=PUT`).
  Future<Json> updateCourseCategory(Object id, Json payload) async {
    final form = FormData()
      ..fields.addAll([
        const MapEntry('_method', 'PUT'),
        MapEntry('name', truthy(payload['name']) ? '${payload['name']}' : ''),
        MapEntry('description', truthy(payload['description']) ? '${payload['description']}' : ''),
        MapEntry('platform_type', truthy(payload['platform_type']) ? '${payload['platform_type']}' : ''),
        MapEntry('status', truthy(payload['status']) ? '${payload['status']}' : 'published'),
        if (truthy(payload['project_id'])) MapEntry('project_id', '${payload['project_id']}'),
      ]);
    final data = _map(await _multipart('/course-categories/$id', form, 'Failed to update course category'.tr));
    if (truthy(data['success']) || truthy(data['status'])) {
      return _map(firstTruthy([data['category'], data['data'], data]));
    }
    throw ApiException(truthy(data['message']) ? '${data['message']}' : 'Failed to update course category'.tr);
  }

  /// DELETE /course-categories/{id}.
  Future<String> deleteCourseCategory(Object id) async {
    final data = _map(await _client.delete('/course-categories/$id', fallback: 'Failed to delete course category'.tr));
    if (truthy(data['success']) || truthy(data['status'])) {
      return truthy(data['message']) ? '${data['message']}' : 'Category deleted successfully'.tr;
    }
    throw ApiException(truthy(data['message']) ? '${data['message']}' : 'Failed to delete course category'.tr);
  }

  // ── Shared ─────────────────────────────────────────────────────────────────

  /// fetchProjects(1): GET /projects?page=1&_t=… → `projects || data.data || data`.
  Future<List<Json>> fetchProjects() async {
    final result = await _client.get('/projects',
        query: {'page': '1', '_t': '${DateTime.now().millisecondsSinceEpoch}'},
        fallback: 'Failed to load projects. Please try again.'.tr);
    if (result is! Map) return [];
    final data = result['data'];
    return _maps(firstTruthy([result['projects'], data is Map ? data['data'] : null, data]));
  }

  /// AIWritingPanel: POST /project/generate-content → string, `content` or `text`.
  Future<String> generateContent({required String prompt, required String type}) async {
    final data = await _client.post('/project/generate-content',
        body: {'prompt': prompt, 'type': type, 'length': 'medium'},
        fallback: 'Failed to generate content. Please try again.'.tr);
    if (data is String) return data;
    if (data is Map) return '${data['content'] ?? data['text'] ?? ''}';
    return '';
  }

  Future<dynamic> _multipart(String path, FormData body, String fallback) async {
    try {
      final response = await _dio.post(path, data: body);
      return response.data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: fallback);
    }
  }
}

final coursesApiProvider = Provider<CoursesApi>((ref) => CoursesApi(ref.watch(apiClientProvider)));

// ── Lists ────────────────────────────────────────────────────────────────────

/// The page's `courses` state: reloads on the active workspace changing.
class CoursesController extends AsyncNotifier<List<Json>> {
  @override
  Future<List<Json>> build() {
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    return ref.read(coursesApiProvider).fetchCourses();
  }

  Future<void> reload() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(coursesApiProvider).fetchCourses());
  }

  /// `setCourses(prev => prev.filter(c => c.id !== row.id))`.
  void remove(Object? id) {
    final list = state.value;
    if (list == null) return;
    state = AsyncData(list.where((c) => '${c['id']}' != '$id').toList());
  }
}

final coursesProvider = AsyncNotifierProvider<CoursesController, List<Json>>(CoursesController.new);

class CourseCategoriesController extends AsyncNotifier<List<Json>> {
  @override
  Future<List<Json>> build() {
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    return ref.read(coursesApiProvider).fetchCourseCategories(1);
  }

  Future<void> reload() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(coursesApiProvider).fetchCourseCategories(1));
  }

  void remove(Object? id) {
    final list = state.value;
    if (list == null) return;
    state = AsyncData(list.where((c) => '${c['id']}' != '$id').toList());
  }
}

final courseCategoriesProvider =
    AsyncNotifierProvider<CourseCategoriesController, List<Json>>(CourseCategoriesController.new);

// ── Formatting ───────────────────────────────────────────────────────────────

/// `new Date(s).toLocaleDateString('en-US', {year, month, day})`.
String? formatWebDate(Object? raw, {bool longMonth = false}) {
  if (!truthy(raw)) return null;
  final d = DateTime.tryParse('$raw');
  if (d == null) return 'Invalid Date'.tr;
  return DateFormat(longMonth ? 'MMMM d, y' : 'MMM d, y').format(d.toLocal());
}

// ── Course payload (PreviewPublishStep.jsx buildPayload + FormData loop) ─────

/// The multipart fields the web posts, in the same order and with blanks
/// omitted (`value !== null && value !== undefined && value !== ''`).
/// Stands for "no link": the server can't store a lesson without one. Read back
/// as empty.
const noLessonUrl = '#';

/// Stands for "no limit" on students, read back as empty.
const noStudentLimit = 1000000;

List<MapEntry<String, String>> buildCourseFields(Json form, List<Json> modules, Json pricing, {DateTime? now}) {
  String trimmed(Object? v) => '${v ?? ''}'.trim();
  final paid = pricing['pricingType'] == 'paid';
  final rawCurrency = truthy(pricing['currency']) ? '${pricing['currency']}' : 'USD';
  final currency = rawCurrency.contains(' - ') ? rawCurrency.split(' - ')[1] : rawCurrency;
  final slug = firstTruthy([
        slugify(pricing['urlSlug']),
        slugify(form['courseTitle']),
      ]) ??
      'course-${(now ?? DateTime.now()).millisecondsSinceEpoch}';
  final status = truthy(pricing['publicationStatus']) ? pricing['publicationStatus'] : 'draft';
  final publishedAt = DateFormat('yyyy-MM-dd HH:mm:ss').format((now ?? DateTime.now()).toUtc());
  final salePrice = truthy(pricing['salePrice']) ? jsNumber(pricing['salePrice']) : 0;
  final certificate = truthy(pricing['provideCertificate']) ? 1 : 0;

  // The server insists on these, while the form offers them as optional: what
  // the person left empty falls back to what they did write.
  final title = trimmed(form['courseTitle']);
  final description = trimmed(form['description']);
  final summary = description.replaceAll(RegExp(r'<[^>]*>|\s+'), ' ').trim();
  String or(Object? value, String fallback) => trimmed(value).isEmpty ? fallback : trimmed(value);
  final cover = firstTruthy([form['coverImagePreview'], form['thumbnailPreview']]);

  final payload = <String, Object?>{
    'name': trimmed(form['courseTitle']),
    'title': trimmed(form['courseTitle']),
    'description': trimmed(form['description']),
    'project_id': truthy(form['project']) ? form['project'] : null,
    'category_id': truthy(form['category']) ? form['category'] : null,
    'difficulty': form['difficulty'] ?? '',
    'language': form['language'] ?? '',
    'objectives': or(form['objectives'], description),
    'prerequisites': or(form['prerequisites'], 'None'),
    'tags': or(form['tags'], 'course'),
    'label': truthy(form['label']) ? form['label'] : 'featured',
    'duration_hours': truthy(form['duration_hours']) ? jsNumber(form['duration_hours']) : 0,
    'pricing_type': truthy(pricing['pricingType']) ? pricing['pricingType'] : 'free',
    'price_type': truthy(pricing['pricingType']) ? pricing['pricingType'] : 'free',
    'price': paid ? jsNumber(truthy(pricing['price']) ? pricing['price'] : 0) : 0,
    'discount_price': salePrice,
    'sale_price': salePrice,
    'currency': currency,
    'status': status,
    'publish_status': status,
    'publication_status': status,
    'published_at': publishedAt,
    'platform_type': truthy(form['projectType']) ? form['projectType'] : 'web',
    'access_level': truthy(pricing['accessLevel']) ? pricing['accessLevel'] : 'public',
    'enable_comments': truthy(pricing['enableComments']) ? 1 : 0,
    'enable_certificate': certificate,
    'provide_certificate': certificate,
    'course_format': truthy(pricing['courseFormat']) ? pricing['courseFormat'] : 'self-paced',
    // The server wants at least 1; left empty means no limit.
    'max_students': truthy(pricing['maxStudents']) ? jsNumber(pricing['maxStudents']) : noStudentLimit,
    'seo_title': or(pricing['seoTitle'], title),
    'seo_description': or(pricing['seoDescription'], summary.length > 160 ? summary.substring(0, 160) : summary),
    'slug': slug,
    'url_slug': slug,
    'social_share_text': or(pricing['socialShareText'], title),
    'thumbnail': truthy(form['thumbnailPreview']) ? form['thumbnailPreview'] : null,
    'cover_image': truthy(cover) ? cover : null,
  };

  final fields = <MapEntry<String, String>>[];
  payload.forEach((key, value) {
    if (value != null && value != '') fields.add(MapEntry(key, jsString(value)));
  });

  for (final (mi, module) in modules.indexed) {
    fields
      ..add(MapEntry('modules[$mi][title]', '${module['title'] ?? ''}'))
      ..add(MapEntry('modules[$mi][description]', or(module['description'], '${module['title'] ?? ''}')))
      ..add(MapEntry('modules[$mi][order]', '${mi + 1}'));
    final lessons = _maps(module['lessons']);
    for (final (li, lesson) in lessons.indexed) {
      final p = 'modules[$mi][lessons][$li]';
      final duration = truthy(lesson['duration_minutes']) ? jsNumber(lesson['duration_minutes']) : 0;
      final url = firstTruthy([trimmed(lesson['contentUrl']), trimmed(lesson['url'])]) ?? '';
      fields.addAll([
        MapEntry('$p[title]', '${lesson['title'] ?? ''}'),
        MapEntry('$p[type]', truthy(lesson['type']) ? '${lesson['type']}' : 'Video'),
        MapEntry('$p[description]', or(lesson['description'], '${lesson['title'] ?? ''}')),
        MapEntry('$p[duration_minutes]', truthy(duration) ? jsString(duration) : '0'),
        MapEntry('$p[preview_access]', truthy(lesson['previewAccess']) ? '1' : '0'),
        MapEntry('$p[content]', or(lesson['content'], '${lesson['title'] ?? ''}')),
        // A lesson without a link still needs one for the server: see [noLessonUrl].
        MapEntry('$p[content_url]', '$url'.isEmpty ? noLessonUrl : '$url'),
        MapEntry('$p[file_name]', or(lesson['fileName'], '${lesson['title'] ?? ''}')),
        MapEntry('$p[order]', '${li + 1}'),
      ]);
    }
  }
  return fields;
}

FormData courseFormData(Json form, List<Json> modules, Json pricing) =>
    FormData()..fields.addAll(buildCourseFields(form, modules, pricing));
