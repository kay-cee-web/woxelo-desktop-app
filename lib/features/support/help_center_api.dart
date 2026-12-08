import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

/// fetchHelpcenterPosts / fetchHelpcenterPostById / fetchHelpcenterCategories
/// in the web AuthContext, plus help-center/useHelpCenterData.js.
///
///   GET /helpcenter-posts        → { data: [...] }
///   GET /helpcenter-posts/{id}   → { data: {...} }
///   GET /helpcenter-categories   → { data: [...] }  (names, Font Awesome icons)
class HelpPost {
  const HelpPost({
    required this.id,
    required this.title,
    this.description = '',
    this.tags = '',
    this.categoryId = '',
    this.categoryName = '',
    this.categoryDescription = '',
    this.imageUrl = '',
    this.updatedAt = '',
    this.createdAt = '',
  });

  final String id;
  final String title;

  /// Server-authored HTML: the article body.
  final String description;

  /// Comma-separated, each optionally `#`-prefixed.
  final String tags;
  final String categoryId;
  final String categoryName;
  final String categoryDescription;
  final String imageUrl;
  final String updatedAt;
  final String createdAt;

  static HelpPost? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] == null) return null;
    String s(Object? v) => v == null ? '' : '$v';
    return HelpPost(
      id: s(raw['id']),
      title: s(raw['title']),
      description: s(raw['description']),
      tags: s(raw['tags']),
      categoryId: s(raw['category_id']),
      categoryName: s(raw['category_name'] ?? raw['category']),
      categoryDescription: s(raw['category_description']),
      imageUrl: s(raw['image_url']),
      updatedAt: s(raw['updated_at']),
      createdAt: s(raw['created_at']),
    );
  }

  /// The post page's tag list: split on commas, `#` and blanks dropped.
  List<String> get tagList => tags
      .split(',')
      .map((t) => t.trim().replaceFirst(RegExp('^#'), ''))
      .where((t) => t.isNotEmpty)
      .toList();

  /// The search filter both list screens use: title, body or tags.
  bool matches(String query) {
    final q = query.toLowerCase();
    return title.toLowerCase().contains(q) ||
        description.toLowerCase().contains(q) ||
        tags.toLowerCase().contains(q);
  }
}

class HelpCategory {
  const HelpCategory({
    required this.id,
    required this.name,
    this.description = '',
    this.icon = '',
    this.updatedAt = '',
    this.posts = const [],
    this.latestUpdatedAt = '',
  });

  final String id;
  final String name;
  final String description;

  /// A Font Awesome class, e.g. `fa-solid fa-mobile-screen`.
  final String icon;
  final String updatedAt;
  final List<HelpPost> posts;
  final String latestUpdatedAt;

  static HelpCategory? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] == null) return null;
    String s(Object? v) => v == null ? '' : '$v';
    return HelpCategory(
      id: s(raw['id']),
      name: s(raw['name']),
      description: s(raw['description']),
      icon: s(raw['icon']),
      updatedAt: s(raw['updated_at']),
    );
  }

  HelpCategory copyWith({List<HelpPost>? posts, String? latestUpdatedAt}) => HelpCategory(
        id: id,
        name: name,
        description: description,
        icon: icon,
        updatedAt: updatedAt,
        posts: posts ?? this.posts,
        latestUpdatedAt: latestUpdatedAt ?? this.latestUpdatedAt,
      );
}

class HelpCenterApi {
  HelpCenterApi(this._api);

  final ApiClient _api;

  Future<List<HelpPost>> fetchPosts() async {
    final result = await _api.get('/helpcenter-posts', fallback: 'Failed to fetch helpcenter posts'.tr);
    final data = result is Map ? result['data'] : null;
    return (data is List ? data : const []).map(HelpPost.fromJson).whereType<HelpPost>().toList();
  }

  Future<HelpPost> fetchPostById(String id) async {
    final result = await _api.get('/helpcenter-posts/$id', fallback: 'Failed to fetch helpcenter post'.tr);
    final post = HelpPost.fromJson(result is Map ? result['data'] : null);
    if (post == null) throw StateError('Failed to load article.'.tr);
    return post;
  }

  Future<List<HelpCategory>> fetchCategories() async {
    final result = await _api.get('/helpcenter-categories', fallback: 'Failed to fetch helpcenter categories'.tr);
    final data = result is Map ? result['data'] : null;
    return (data is List ? data : const []).map(HelpCategory.fromJson).whereType<HelpCategory>().toList();
  }
}

final helpCenterApiProvider = Provider<HelpCenterApi>((ref) => HelpCenterApi(ref.watch(apiClientProvider)));

/// The categories fetchHelpcenterPosts derives from the posts themselves: one
/// per category_id, named from the post (or "Category 15").
List<HelpCategory> deriveHelpCategories(List<HelpPost> posts) {
  final map = <String, HelpCategory>{};
  for (final p in posts) {
    map.putIfAbsent(
      p.categoryId,
      () => HelpCategory(
        id: p.categoryId,
        name: p.categoryName.isNotEmpty ? p.categoryName : 'Category {id}'.trf({'id': p.categoryId}),
        description: p.categoryDescription,
      ),
    );
  }
  return map.values.toList();
}

/// withPosts(): attach a category's posts; its "last update" is the newest
/// article, or its own updated_at when it has none.
HelpCategory _withPosts(HelpCategory c, List<HelpPost> posts) {
  final own = posts.where((p) => p.categoryId == c.id).toList();
  DateTime? latest;
  for (final p in own) {
    final at = DateTime.tryParse(p.updatedAt);
    if (at != null && (latest == null || at.isAfter(latest))) latest = at;
  }
  return c.copyWith(posts: own, latestUpdatedAt: latest?.toUtc().toIso8601String() ?? c.updatedAt);
}

/// mergeHelpCenterCategories(): the named list when there is one (else the
/// derived list), plus a card for any category that has posts but is missing
/// from it.
List<HelpCategory> mergeHelpCenterCategories(List<HelpPost> posts, List<HelpCategory> named) {
  final derived = deriveHelpCategories(posts);
  final resolved = (named.isNotEmpty ? named : derived).map((c) => _withPosts(c, posts)).toList();
  final known = resolved.map((c) => c.id).toSet();
  final orphans = derived.where((c) => !known.contains(c.id)).map((c) => _withPosts(c, posts));
  return [...resolved, ...orphans];
}

/// useHelpCenterData(): both loads at once. A failed post load fails the
/// page; a failed category load just falls back to the derived categories.
Future<({List<HelpPost> posts, List<HelpCategory> categories})> loadHelpCenter(HelpCenterApi api) async {
  Future<List<HelpCategory>> named() async {
    try {
      return await api.fetchCategories();
    } catch (_) {
      return const [];
    }
  }

  final categoriesFuture = named();
  final posts = await api.fetchPosts();
  return (posts: posts, categories: mergeHelpCenterCategories(posts, await categoriesFuture));
}

/// The message a failed load shows: the server's, else a generic one.
String helpErrorMessage(Object error, [String? fallback]) {
  if (error is ApiException) return error.message;
  if (error is StateError) return error.message;
  return fallback ?? 'Something went wrong.'.tr;
}

/// CATEGORY_DISPLAY_NAMES: presentable names for categories keyed by id.
const helpCategoryDisplayNames = {
  '7': /*tr*/ 'AI Content Generator',
  '10': /*tr*/ 'ADA Compliance Widget',
  '12': /*tr*/ 'Websites',
};

/// categoryLabel(): the override, else the API name, else 'Category'.
String helpCategoryLabel(HelpCategory? c) {
  if (c == null) return 'Category'.tr;
  final name = helpCategoryDisplayNames[c.id]?.tr ?? c.name;
  return name.isEmpty ? 'Category'.tr : name;
}

/// getMonthsAgo(): "8.3 months ago"; '' for a missing or bad date.
String helpMonthsAgo(String date, {DateTime? now}) {
  if (date.isEmpty) return '';
  final d = DateTime.tryParse(date);
  if (d == null) return '';
  final diff = (now ?? DateTime.now()).difference(d).inMilliseconds / (1000 * 60 * 60 * 24 * 30.44);
  return '{n} months ago'.trf({'n': diff.toStringAsFixed(1)});
}
