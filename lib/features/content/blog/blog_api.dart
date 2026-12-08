import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../shell/data/shell_data.dart';
import 'blog_html.dart';

/// The blog calls the web pages make through useAuth() (AuthContext.js):
/// fetchBlogPosts, createBlogPost, updateBlogPost, deleteBlogPost,
/// fetchBlogCategories, createBlogCategory, updateBlogCategory,
/// deleteBlogCategory, fetchProjects — plus the AI panel's
/// `/project/generate-content`. Same endpoints, bodies and response parsing.

String _dateCreated(Object? createdAt) {
  final parsed = createdAt == null ? null : DateTime.tryParse('$createdAt');
  // toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric' })
  return parsed == null ? 'N/A'.tr : DateFormat('MMM d, y').format(parsed.toLocal());
}

String _str(Object? v) => v == null ? '' : '$v';

/// JS truthiness for the `a || b` chains the web uses.
bool _truthy(Object? v) => v != null && v != false && v != 0 && v != '';

Object? _or(List<Object?> values) => values.firstWhere(_truthy, orElse: () => null);

// ── Blog post (normalizePost in blog-post-management/page.jsx) ──────────────

class BlogPost {
  const BlogPost({
    required this.id,
    required this.title,
    required this.description,
    required this.descriptionPreview,
    required this.content,
    required this.contentPreview,
    required this.status,
    required this.dateCreated,
    required this.image,
    required this.projectId,
    required this.categoryId,
    required this.projectType,
    required this.label,
    required this.tags,
    required this.scheduleDatetime,
    required this.raw,
  });

  final Object? id;
  final String title;
  final String description;
  final String descriptionPreview;
  final String content;
  final String contentPreview;

  /// 'Published' | 'Draft' | 'Pending'.
  final String status;
  final String dateCreated;
  final String image;
  final String projectId;
  final String categoryId;
  final String projectType;
  final String label;
  final String tags;

  /// `YYYY-MM-DDTHH:mm` or ''.
  final String scheduleDatetime;
  final Map<String, dynamic> raw;

  String get name => title.isEmpty ? 'Untitled Post'.tr : title;

  factory BlogPost.fromJson(Map<String, dynamic> post) {
    final rawStatus = post['status'];
    // Logic values, translated where ContentStatusBadge draws them.
    var status = /*tr*/ 'Pending';
    if (rawStatus == true || rawStatus == 1) {
      status = /*tr*/ 'Published';
    } else if (rawStatus is String) {
      final s = rawStatus.toLowerCase().trim();
      if (s == 'true' || s == '1' || s == 'published' || s == 'publish') {
        status = 'Published';
      } else if (s == 'draft' || s == 'false' || s == '0') {
        status = /*tr*/ 'Draft';
      }
    }

    final rawSchedule = _str(_or([post['schedule_datetime'], post['scheduledatetime']]));
    final schedule = rawSchedule.isEmpty ? '' : _slice16(rawSchedule.replaceFirst(' ', 'T'));
    final rawContent = _str(_or([post['content'], post['body'], post['post_content']]));
    final rawDescription = _str(_or([post['description']]));

    return BlogPost(
      id: post['id'],
      title: _str(_or([post['title']])),
      description: rawDescription,
      descriptionPreview: stripHtml(rawDescription, 120),
      content: rawContent,
      contentPreview: stripHtml(rawContent, 160),
      status: status,
      dateCreated: _dateCreated(_or([post['created_at']])),
      image: _str(_or([post['image_url'], post['image']])),
      projectId: _str(_or([post['project_id']])),
      categoryId: _str(_or([post['category_id'], post['blog_category_id']])),
      projectType: _str(_or([post['platform_type'], 'blog'])),
      label: _str(_or([post['label']])),
      tags: _str(_or([post['tags']])),
      scheduleDatetime: schedule,
      raw: post,
    );
  }
}

String _slice16(String s) => s.length > 16 ? s.substring(0, 16) : s;

// ── Blog category (normalizeCategory in blog-post-categories/page.jsx) ──────

class BlogCategory {
  const BlogCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.projectId,
    required this.status,
    required this.dateCreated,
    required this.raw,
  });

  final Object? id;
  final String name;

  /// '—' when the API sent none, like the web.
  final String description;
  final String projectId;
  final String status;
  final String dateCreated;
  final Map<String, dynamic> raw;

  factory BlogCategory.fromJson(Map<String, dynamic> cat) => BlogCategory(
        id: cat['id'],
        name: _str(_or([cat['name'], 'Untitled'])),
        description: _str(_or([cat['description'], '—'])),
        projectId: _str(_or([cat['project_id']])),
        status: _str(_or([cat['status'], 'Pending'])),
        dateCreated: _dateCreated(_or([cat['created_at']])),
        raw: cat,
      );
}

class BlogProject {
  const BlogProject({required this.id, required this.name, required this.type});

  final String id;
  final String name;
  final String type;

  factory BlogProject.fromJson(Map<String, dynamic> j) =>
      BlogProject(id: _str(j['id']), name: _str(j['name']), type: _str(j['type']));
}

// ── API ──────────────────────────────────────────────────────────────────────

List<Map<String, dynamic>> _maps(Object? list) =>
    list is List ? list.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];

Map<String, dynamic> _record(Object? result, String key) {
  if (result is! Map) return const {};
  final picked = _or([result['data'], result[key], result]);
  return picked is Map ? Map<String, dynamic>.from(picked) : Map<String, dynamic>.from(result);
}

class BlogApi {
  BlogApi(this._client);

  final ApiClient _client;

  /// GET /blog-posts?page=1 — `blogposts || blog_posts || data.data || data`.
  Future<List<BlogPost>> fetchPosts({int page = 1}) async {
    final result = await _client.get('/blog-posts', query: {'page': '$page'}, fallback: 'Failed to fetch blog posts'.tr);
    Object? list;
    if (result is Map) {
      final data = result['data'];
      list = _or([result['blogposts'], result['blog_posts'], data is Map ? data['data'] : null, data]);
    }
    return _maps(list).map(BlogPost.fromJson).toList();
  }

  /// POST /blog-posts (multipart) — every non-null field appended as is.
  Future<Map<String, dynamic>> createPost(Map<String, Object?> payload) async {
    final form = FormData();
    payload.forEach((k, v) {
      if (v != null) form.fields.add(MapEntry(k, '$v'));
    });
    final result = await _multipart('/blog-posts', form, 'Failed to create blog post'.tr);
    return _record(result, 'blog_post');
  }

  /// POST /blog-posts/{id} with `_method=PUT` (Laravel multipart override).
  Future<Map<String, dynamic>> updatePost(Object id, Map<String, Object?> payload) async {
    final form = FormData()..fields.add(const MapEntry('_method', 'PUT'));
    payload.forEach((k, v) {
      if (v == null) return;
      form.fields.add(MapEntry(k, v is bool ? (v ? '1' : '0') : '$v'));
    });
    final result = await _multipart('/blog-posts/$id', form, 'Failed to update blog post'.tr);
    return _record(result, 'blog_post');
  }

  Future<dynamic> _multipart(String path, FormData form, String fallback) async {
    try {
      final response = await _client.dio.post(path, data: form);
      return response.data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: fallback);
    }
  }

  /// DELETE /blog-posts/{id}.
  Future<void> deletePost(Object id) => _client.delete('/blog-posts/$id', fallback: 'Failed to delete blog post'.tr);

  /// GET /blog-categories?page=1 — `blogcategories || categories || data.data || data`.
  Future<List<BlogCategory>> fetchCategories({int page = 1}) async {
    final result =
        await _client.get('/blog-categories', query: {'page': '$page'}, fallback: 'Failed to fetch blog categories'.tr);
    Object? list;
    if (result is Map) {
      final data = result['data'];
      list = _or([result['blogcategories'], result['categories'], data is Map ? data['data'] : null, data]);
    }
    return _maps(list).map(BlogCategory.fromJson).toList();
  }

  /// POST /blog-categories (JSON) — `data || category || result`.
  Future<Map<String, dynamic>> createCategory(Map<String, Object?> payload) async {
    final result = await _client.post('/blog-categories', body: payload, fallback: 'Failed to create blog category'.tr);
    return _record(result, 'category');
  }

  /// PUT /blog-categories/{id} (JSON).
  Future<Map<String, dynamic>> updateCategory(Object id, Map<String, Object?> payload) async {
    final result =
        await _client.put('/blog-categories/$id', body: payload, fallback: 'Failed to update blog category'.tr);
    return _record(result, 'category');
  }

  /// DELETE /blog-categories/{id}.
  Future<void> deleteCategory(Object id) =>
      _client.delete('/blog-categories/$id', fallback: 'Failed to delete blog category'.tr);

  /// GET /projects?page=1&_t=… — `projects || data.data || data`.
  Future<List<BlogProject>> fetchProjects() async {
    final result = await _client.get('/projects',
        query: {'page': '1', '_t': '${DateTime.now().millisecondsSinceEpoch}'},
        fallback: 'Failed to load projects. Please try again.'.tr);
    Object? list;
    if (result is Map) {
      final data = result['data'];
      list = _or([result['projects'], data is Map ? data['data'] : null, data]);
    }
    if (list != null && list is! List) throw const ApiException('Unexpected response format: projects is not an array');
    return _maps(list).map(BlogProject.fromJson).toList();
  }

  /// AIWritingPanel: POST /project/generate-content.
  Future<String> generateContent({required String prompt, required String title}) async {
    final data = await _client.post('/project/generate-content',
        body: {
          'prompt': title.isNotEmpty ? '$prompt || The blog post is titled: "$title"' : prompt,
          'type': 'blog post Description',
          'length': 'medium',
        },
        fallback: 'Failed to generate content. Please try again.'.tr);
    if (data is String) return data;
    if (data is Map) return _str(data['content'] ?? data['text'] ?? '');
    return '';
  }
}

final blogApiProvider = Provider<BlogApi>((ref) => BlogApi(ref.watch(apiClientProvider)));

// ── Lists ────────────────────────────────────────────────────────────────────

bool _sameId(Object? a, Object? b) => '$a' == '$b';

class BlogPostsController extends AsyncNotifier<List<BlogPost>> {
  @override
  Future<List<BlogPost>> build() {
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    return ref.read(blogApiProvider).fetchPosts();
  }

  List<BlogPost> get _list => state.value ?? const [];

  void added(Map<String, dynamic> post) => state = AsyncData([BlogPost.fromJson(post), ..._list]);

  void updated(Map<String, dynamic> post) {
    final next = BlogPost.fromJson(post);
    state = AsyncData([for (final p in _list) _sameId(p.id, next.id) ? next : p]);
  }

  void removed(Object? id) => state = AsyncData(_list.where((p) => !_sameId(p.id, id)).toList());
}

final blogPostsProvider = AsyncNotifierProvider<BlogPostsController, List<BlogPost>>(BlogPostsController.new);

class BlogCategoriesController extends AsyncNotifier<List<BlogCategory>> {
  @override
  Future<List<BlogCategory>> build() {
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    return ref.read(blogApiProvider).fetchCategories();
  }

  List<BlogCategory> get _list => state.value ?? const [];

  void added(Map<String, dynamic> cat) => state = AsyncData([BlogCategory.fromJson(cat), ..._list]);

  void updated(Map<String, dynamic> cat) {
    final next = BlogCategory.fromJson(cat);
    state = AsyncData([for (final c in _list) _sameId(c.id, next.id) ? next : c]);
  }

  void removed(Object? id) => state = AsyncData(_list.where((c) => !_sameId(c.id, id)).toList());
}

final blogCategoriesProvider =
    AsyncNotifierProvider<BlogCategoriesController, List<BlogCategory>>(BlogCategoriesController.new);
