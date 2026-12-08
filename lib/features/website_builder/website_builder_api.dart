import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/storage/session_store.dart';
import '../legal_builder/legal_builder_api.dart' show extractLegalError;
import '../tools/email/email_pages_api.dart' show isQuotaMessage;
import 'website_page_html.dart' show toHtmlFragment;

/// The website builder's data and endpoints, ported from
///
///   website-builder-mode/page.jsx                  fetchProjectData, buildPageObject
///   components/fetchWebsitePageByName.js
///   components/applyClonedPages.js, cloneMerge.js
///   components/useCloneUrl.js, useAriziyJob.js     the two web-app routes
///   contexts/AuthContext.js                        sendAIPrompt, saveWebsitePages, publish…
///   lib/builderPagesPayload.js, lib/ariziySite.js

bool _truthy(Object? v) => v != null && v != false && v != '' && v != 0;
String _s(Object? v) => v == null ? '' : '$v';
Map _map(Object? v) => v is Map ? v : const {};

/// The web's `a || b || c` over strings.
String firstText(List<Object?> values) => values.where(_truthy).map(_s).firstOrNull ?? '';

/// Project types whose GET takes `?pagename=` (PAGENAME_QUERY_TYPES): the plain
/// request answers with the page list, and each page's markup comes by name.
const pagenameQueryTypes = {'website'};

// ── Models ──────────────────────────────────────────────────────────────────

/// One page of the site (buildPageObject).
@immutable
class WebsitePage {
  const WebsitePage({
    required this.id,
    required this.pagename,
    this.htmlcode = '',
    this.pageCss = '',
    this.pageJs = '',
    this.complete = false,
    this.raw = const {},
  });

  /// Reads a page row or an AI reply's page, in either field spelling.
  /// [complete] says the row is the server's whole copy of the page.
  factory WebsitePage.fromJson(Map row, {bool complete = false, Object? id, String? pagename}) {
    final name = firstText([pagename, row['pagename'], row['name'], 'New Page']);
    final html = _s(row['htmlcode']);
    return WebsitePage(
      id: id ?? row['id'] ?? 'local-$name-${DateTime.now().millisecondsSinceEpoch}',
      pagename: name,
      htmlcode: html,
      pageCss: firstText([_s(row['page_css']).trim(), _s(row['customCss']).trim()]),
      pageJs: firstText([_s(row['page_js']).trim(), _s(row['customJs']).trim()]),
      complete: complete && html.trim().isNotEmpty,
      raw: Map<String, dynamic>.from(row),
    );
  }

  final Object id;
  final String pagename;
  final String htmlcode;
  final String pageCss;
  final String pageJs;

  /// This is the server's whole copy: markup, styles and script. Only such a
  /// page may be edited and saved, since a save writes all three. A name from
  /// the page list, or a page as a chat reply described it, is not.
  final bool complete;

  /// The row as it came, for Site Settings.
  final Map<String, dynamic> raw;

  bool named(String name) => pagename.toLowerCase() == name.toLowerCase();

  WebsitePage copyWith({Object? id, String? htmlcode, String? pageCss, String? pageJs, bool? complete}) => WebsitePage(
        id: id ?? this.id,
        pagename: pagename,
        htmlcode: htmlcode ?? this.htmlcode,
        pageCss: pageCss ?? this.pageCss,
        pageJs: pageJs ?? this.pageJs,
        complete: complete ?? this.complete,
        raw: raw,
      );

  Map<String, dynamic> toMap() => {
        ...raw,
        'id': id,
        'pagename': pagename,
        'name': pagename,
        'htmlcode': htmlcode,
        'page_css': pageCss,
        'page_js': pageJs,
      };
}

/// One bubble of the chat.
@immutable
class WebsiteChatMessage {
  const WebsiteChatMessage({
    required this.text,
    required this.isUser,
    this.images = const [],
    this.isQuotaError = false,
    this.remaining,
  });

  final String text;
  final bool isUser;
  final List<String> images;
  final bool isQuotaError;
  final num? remaining;
}

/// The page's `stripHtml` over stored messages.
String _stripHtml(String text) => text
    .replaceAll(RegExp(r'<[^>]+>'), '')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .trim();

/// fetchProjectData's reading of `project.chats`: what each stored reply says,
/// with plans and whole-site replies left out.
List<WebsiteChatMessage> parseWebsiteChats(Object? chats) {
  final out = <WebsiteChatMessage>[];
  for (final chat in chats is List ? chats : const []) {
    if (chat is! Map) continue;
    final stored = chat['message'] ?? '';
    Object? parsed = stored;
    if (stored is String) {
      try {
        parsed = jsonDecode(stored);
      } catch (_) {
        // plain text
      }
    }
    var text = _s(stored);
    if (parsed is Map) {
      final type = parsed['type'];
      if (type == 'website_plan' || type == 'website_create') continue;
      if (type == 'page_update') {
        final n = parsed['changes'] is List ? (parsed['changes'] as List).length : 0;
        text = n == 1 ? '✅ Changes applied successfully'.tr : '✅ Updated {count} sections on your page'.trf({'count': n});
      } else if (type == 'page_create') {
        text = firstText([
          parsed['reply'],
          '✅ "{page}" page created successfully!'.trf({'page': firstText([parsed['page'], 'New'.tr])}),
        ]);
      } else if (type == 'page_edit') {
        text = firstText([
          parsed['summary'],
          'Updated the {section} section.'.trf({'section': firstText([parsed['section'], parsed['page'], 'page'.tr])}),
        ]);
      } else if (stored is String) {
        text = firstText([parsed['message'], stored]);
      } else {
        text = firstText([parsed['reply'], parsed['message'], jsonEncode(stored)]);
      }
    }
    out.add(WebsiteChatMessage(text: _stripHtml(text), isUser: chat['role'] == 'user'));
  }
  return out;
}

/// What sendAIPrompt returns. [reply] is the whole answer body.
@immutable
class WebsiteAiResult {
  const WebsiteAiResult({
    required this.success,
    this.isQuotaError = false,
    this.isNetworkError = false,
    this.error = '',
    this.message = '',
    this.remaining,
    this.reply = const {},
  });

  final bool success;
  final bool isQuotaError;

  /// No answer came back. The server may still have finished the work.
  final bool isNetworkError;
  final String error;
  final String message;
  final num? remaining;
  final Map reply;

  /// sendAIPrompt's reading of an answer, whatever its status.
  static WebsiteAiResult fromResponse(int status, Object? data) {
    Object? decoded = data;
    if (data is String) {
      try {
        decoded = data.isEmpty ? const {} : jsonDecode(data);
      } catch (_) {
        decoded = {'message': data.isEmpty ? 'HTTP $status' : data, 'status': false};
      }
    }
    final body = _map(decoded);
    final ok = status >= 200 && status < 300;
    final code = ok ? (body['status_code'] ?? body['code'] ?? body['http_status']) : status;
    final message = _s(body['message']);
    final nested = body['error'] is String ? body['error'] as String : '';
    final remaining = body['remaining'] is num ? body['remaining'] as num : null;
    // `error` is why; `message` is only a label for what failed.
    final reason = [nested, message].where((t) => t.isNotEmpty && isQuotaMessage(t)).firstOrNull ?? '';

    final failed = !ok || body['status'] == false;
    // The web reads any answer that mentions a plan or tokens as a refusal,
    // even a successful one ("Added your subscription section").
    if (code == 429 || code == 403 || (failed && reason.isNotEmpty)) {
      return WebsiteAiResult(
        success: false,
        isQuotaError: true,
        error: reason.isNotEmpty
            ? reason
            : 'You have run out of AI tokens. Please upgrade your plan or top up to continue.'.tr,
        message: message,
        remaining: remaining,
      );
    }
    if (failed) {
      return WebsiteAiResult(
        success: false,
        error: firstText([message, nested, 'Request failed with status {status}'.trf({'status': status})]),
        message: message,
      );
    }
    return WebsiteAiResult(success: body['status'] == true, message: message, reply: body);
  }
}

/// applyClonedPages' outcome.
typedef ApplyPagesResult = ({bool success, String message});

/// CLONE_MODES.
const cloneMerge = 'merge';
const cloneReplace = 'replace';
const cloneSync = 'sync';

/// CLONE_BATCH_SIZE: a cloned page can be megabytes.
const cloneBatchSize = 2;

/// cloneMerge.js pageNameOf, over a raw page.
String clonedPageName(Map page) => firstText([page['pagename'], page['name']]);

/// renameIncoming: gives every incoming page a name that is free.
({List<Map<String, dynamic>> pages, List<({String from, String to})> renames}) renameIncoming(
  Iterable<String> takenBy,
  Iterable<Map> incoming,
) {
  final used = {for (final n in takenBy) if (n.isNotEmpty) n.toLowerCase()};
  final renames = <({String from, String to})>[];
  final pages = <Map<String, dynamic>>[];
  for (final page in incoming) {
    final original = firstText([clonedPageName(page), 'page']);
    var name = original;
    for (var suffix = 2; used.contains(name.toLowerCase()); suffix++) {
      name = '$original-$suffix';
    }
    used.add(name.toLowerCase());
    if (name != original) renames.add((from: original, to: name));
    pages.add({...page, 'pagename': name});
  }
  return (pages: pages, renames: renames);
}

/// toPagesHtmlPayload for one page.
Map<String, dynamic> _pagePayload(Map page) => {
      'pageName': firstText([page['pagename'], page['name'], 'home']),
      'htmlcode': toHtmlFragment(_s(page['htmlcode'])),
      'customCss': firstText([page['page_css'], page['customCss']]),
      'customJs': firstText([page['page_js'], page['customJs']]),
    };

// ── The Woxelo API ──────────────────────────────────────────────────────────

/// Posts to the AI chat and hands back whatever was answered, error bodies
/// included. Throws [ApiException] without a status when nothing was.
typedef WebsiteAiPost = Future<({int status, Object? body})> Function(String path, Map<String, dynamic> body);

class WebsiteBuilderApi {
  WebsiteBuilderApi(this._api, {this._aiPost});

  final ApiClient _api;
  final WebsiteAiPost? _aiPost;

  /// GET /projects/{type}/{slug}, optionally for one page. Throws when the
  /// project can't be read.
  Future<Map> fetchProject(String type, String slug, {String? pagename}) async {
    final data = _map(await _api.get(
      '/projects/${Uri.encodeComponent(type)}/${Uri.encodeComponent(slug)}',
      query: pagename == null ? null : {'pagename': pagename},
      fallback: 'Failed to fetch project'.tr,
    ));
    if (!_truthy(data['status']) || data['project'] is! Map) throw ApiException('Project not found'.tr);
    return data['project'] as Map;
  }

  /// fetchWebsitePageByName: the server's whole copy of one page, or null when
  /// it has none. Matched by name; the web falls back to the first page, which
  /// would draw (and then save) one page under another's name.
  Future<WebsitePage?> fetchPage(String type, String slug, String pagename) async {
    final project = await fetchProject(type, slug, pagename: pagename);
    final pages = _map(project['item'])['pages'];
    for (final p in pages is List ? pages : const []) {
      if (p is Map && firstText([p['pagename'], p['name']]).toLowerCase() == pagename.toLowerCase()) {
        return WebsitePage.fromJson(p, complete: true);
      }
    }
    return null;
  }

  /// saveWebsiteCreationMessage; failures are only logged.
  Future<void> saveCreationMessage(Object? projectId, String message) async {
    if (!_truthy(projectId) || message.isEmpty) return;
    try {
      await _api.post('/projects/save-template-custom-message', body: {'project_id': projectId, 'message': message});
    } on ApiException catch (e) {
      debugPrint('[saveWebsiteCreationMessage] Failed: $e');
    }
  }

  /// sendAIPrompt: POST /projects/{id}/ai-website-chat. Spends AI tokens.
  Future<WebsiteAiResult> sendPrompt(
    Object projectId,
    String prompt, {
    required String websiteSlug,
    required Object? websiteId,
    required String pagename,
    String saveChat = 'yes',
    String model = '',
  }) async {
    final text = prompt.trim();
    if (text.isEmpty) return WebsiteAiResult(success: false, error: 'Prompt cannot be empty'.tr);
    try {
      final answer = await (_aiPost ?? _postAi)('/projects/$projectId/ai-website-chat', {
        'message': text,
        'website_slug': websiteSlug.isEmpty ? null : websiteSlug,
        'website_id': websiteId,
        'pagename': pagename.isEmpty ? 'index' : pagename,
        'save_chat': saveChat,
        if (model.isNotEmpty) 'model': model,
      });
      return WebsiteAiResult.fromResponse(answer.status, answer.body);
    } on ApiException catch (e) {
      if (e.statusCode != null) return WebsiteAiResult.fromResponse(e.statusCode!, e.body ?? {'status': false, 'message': e.message});
      return WebsiteAiResult(success: false, isNetworkError: true, error: e.message);
    }
  }

  /// The client's own post drops the body of a 200 that says `status: false`
  /// (where the out of tokens reason is) and gives up after a minute; a page
  /// takes longer than that to build.
  Future<({int status, Object? body})> _postAi(String path, Map<String, dynamic> body) async {
    try {
      final res = await _api.dio.post<dynamic>(
        path,
        data: body,
        options: Options(receiveTimeout: const Duration(minutes: 10)),
      );
      return (status: res.statusCode ?? 200, body: res.data);
    } on DioException catch (e) {
      final res = e.response;
      if (res == null) throw ApiException.fromDio(e);
      return (status: res.statusCode ?? 500, body: res.data);
    }
  }

  /// saveWebsitePages: POST /websites/update-ai-website. The endpoint merges by
  /// `pageName`, so only the edited page goes (SEND_ONLY_EDITED_PAGE).
  Future<void> savePage(String slug, WebsitePage page) async {
    if (slug.isEmpty) throw ApiException('Website slug is required'.tr);
    await _api.post(
      '/websites/update-ai-website',
      body: {
        'slug': slug,
        'pagesHtml': jsonEncode([_pagePayload(page.toMap())]),
        'save_chat': 'no',
      },
      fallback: 'Failed to save pages'.tr,
    );
  }

  /// publishWebsite / unpublishWebsite. Returns the answer.
  Future<Map> setPublished(String slug, bool publish) async {
    if (slug.trim().isEmpty) throw ApiException('Website slug is required'.tr);
    return _map(await _api.post(
      publish ? '/websites/publish' : '/websites/unpublish',
      body: {'slug': slug.trim()},
      fallback: publish ? 'Failed to publish website'.tr : 'Failed to unpublish website'.tr,
    ));
  }

  /// optimizeWebsiteSeo. Returns the server's message.
  Future<String> optimizeSeo(String url, Object? projectId, String slug) async {
    final data = _map(await _api.post(
      '/websites/seo-optimization',
      body: {'website_url': url.trim(), 'project_id': projectId, 'slug': slug.isEmpty ? null : slug},
      fallback: 'Failed to optimize website SEO'.tr,
    ));
    return firstText([data['message'], 'Website SEO optimized successfully'.tr]);
  }

  /// DELETE /projects/{id}: the whole site.
  Future<void> deleteProject(Object projectId) async {
    await _api.delete('/projects/${Uri.encodeComponent('$projectId')}', fallback: 'Failed to delete project'.tr);
  }

  /// deletePageRequest.js. Returns the server's message.
  Future<String> deletePage({required Object? projectId, required String slug, required String pagename}) async {
    if (!_truthy(projectId)) throw ApiException('Missing project id'.tr);
    if (slug.isEmpty) throw ApiException('Missing project slug'.tr);
    if (pagename.isEmpty) throw ApiException('Please choose a page to delete'.tr);
    final path = ['projects', '$projectId', 'website', slug, 'pages', pagename].map(Uri.encodeComponent).join('/');
    final data = _map(await _api.delete('/$path', fallback: 'Failed to delete page'.tr));
    return firstText([data['message'], '"{page}" was deleted.'.trf({'page': pagename})]);
  }

  /// applyClonedPages: POST /websites/update-website-clone-data, two pages at a
  /// time, one request after another.
  ///
  /// Only the first carries [mode]; the rest are 'merge', because 'sync' and
  /// 'replace' remove what came before and would undo the first batch.
  Future<ApplyPagesResult> applyPages({
    required String slug,
    required List<Map<String, dynamic>> pages,
    required String mode,
    Map? site,
    void Function(int batch, int batches, int saved, int total)? onProgress,
  }) async {
    if (slug.isEmpty) return (success: false, message: 'This website has no slug to save against.'.tr);
    if (pages.isEmpty) return (success: false, message: 'There are no pages to save.'.tr);
    if (!const {cloneMerge, cloneReplace, cloneSync}.contains(mode)) {
      return (success: false, message: 'Unknown save mode for this clone.'.tr);
    }
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final entries = [
      for (final (i, page) in pages.indexed)
        {
          // Columns the endpoint writes but this flow never edits.
          for (final key in const ['meta_title', 'meta_description', 'meta_keyword', 'header_includes', 'track_code'])
            if (page[key] != null && page[key] != '') key: page[key],
          ..._pagePayload(page),
          // NOT NULL on the server, and a cloned page never had one.
          'data_category': _truthy(page['data_category']) ? page['data_category'] : '$stamp$i',
        },
    ];
    final batches = [
      for (var i = 0; i < entries.length; i += cloneBatchSize) entries.skip(i).take(cloneBatchSize).toList(),
    ];
    var saved = 0;
    var message = '';
    for (final (i, batch) in batches.indexed) {
      onProgress?.call(i + 1, batches.length, saved, entries.length);
      final pageData = jsonEncode(batch);
      final savedNote = saved == 1
          ? 'The first page of this clone was already saved.'.tr
          : 'The first {count} pages of this clone were already saved.'.trf({'count': saved});
      final partial = saved == 0 ? '' : ' $savedNote';
      try {
        final data = _map(await _api.post('/websites/update-website-clone-data', body: {
          'slug': slug,
          'pageData': pageData,
          'mode': i == 0 ? mode : cloneMerge,
          if (i == 0) ...siteRecordFields(site),
        }));
        if (data['status'] == false || data['success'] == false) {
          final refused = firstText([data['message'], data['error'], 'The server refused the save.'.tr]);
          return (success: false, message: '$refused$partial');
        }
        if (data['message'] is String) message = data['message'] as String;
      } on ApiException catch (e) {
        if (e.statusCode == null) {
          final mb = (utf8.encode(pageData).length / 1024 / 1024).toStringAsFixed(2);
          return (
            success: false,
            message: 'The save never reached the server. This batch was {size} MB — it may be over the upload limit.'
                    .trf({'size': mb}) +
                partial,
          );
        }
        final failed = extractLegalError(e, 'Could not save the cloned pages.'.tr).message;
        return (success: false, message: '$failed$partial');
      }
      saved += batch.length;
    }
    return (success: true, message: message.isEmpty ? 'The cloned pages were saved.'.tr : message);
  }
}

/// ariziySite.js siteRecordFields: blanks are dropped, so a job that said
/// nothing never writes over a name the project has.
Map<String, dynamic> siteRecordFields(Map? site) => {
      for (final (column, source) in const [
        ('website_name', 'website_name'),
        ('website_type', 'website_type'),
        ('website_description', 'description'),
      ])
        if (_truthy(site?[source])) column: site![source],
    };

final websiteBuilderApiProvider =
    Provider<WebsiteBuilderApi>((ref) => WebsiteBuilderApi(ref.watch(apiClientProvider)));

// ── The web app's job routes ────────────────────────────────────────────────

/// `/api/website-clone` and `/api/website-build` on the web app, which hold the
/// cloning service's key. Both are create-then-poll jobs.
class WebsiteJobsApi {
  WebsiteJobsApi({Dio? dio, this.token})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: AppConfig.webAppUrl,
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 90),
              validateStatus: (_) => true,
            ));

  final Dio _dio;

  /// The signed-in person's token. The web sends it with the clone request
  /// (one of its providers runs on our own backend) and with nothing else.
  final String? Function()? token;

  static ({bool ok, Map body}) _answer(Response<dynamic> res) {
    final status = res.statusCode ?? 500;
    return (ok: status >= 200 && status < 300, body: _map(res.data));
  }

  /// Throws when the web app can't be reached.
  Future<({bool ok, Map body})> start(String path, Map<String, dynamic> body, {bool signed = false}) async {
    final bearer = signed ? token?.call() : null;
    return _answer(await _dio.post<dynamic>(
      path,
      data: body,
      options: Options(headers: {if (bearer != null && bearer.isNotEmpty) 'Authorization': 'Bearer $bearer'}),
    ));
  }

  Future<({bool ok, Map body})> poll(String path, String jobId) async =>
      _answer(await _dio.get<dynamic>(path, queryParameters: {'jobId': jobId}));
}

final websiteJobsApiProvider = Provider<WebsiteJobsApi>((ref) {
  final session = ref.watch(sessionStoreProvider);
  return WebsiteJobsApi(token: () => session.token);
});

// ── A prompt staged for the builder ─────────────────────────────────────────

/// The web's sessionStorage `pendingWebsitePrompt`: Home's continue card (and
/// the new-project launcher) stage what the person typed right before opening
/// the builder, which reads and clears it on load and sends it once.
class PendingWebsitePrompt extends Notifier<String?> {
  @override
  String? build() => null;

  void stage(String prompt) => state = prompt;

  /// Reads and clears.
  String? take() {
    final v = state;
    state = null;
    return v;
  }
}

final pendingWebsitePromptProvider = NotifierProvider<PendingWebsitePrompt, String?>(PendingWebsitePrompt.new);
