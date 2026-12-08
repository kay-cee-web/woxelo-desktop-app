import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../tools/email/email_pages_api.dart' show isQuotaMessage;

/// The legal page builder's data and endpoints, ported from
///
///   (legal-pages)/legal-page-builder/[slug]/page.jsx   fetchProjectBySlug, saveTemplateMessage
///   (legal-pages)/legal-chat-panel/page.jsx            createAILegalPage, sendLegalPageAIPrompt,
///                                                      createLegalPageFromAIResponse
///   (legal-pages)/saveLegalPage.js                     the edit-mode save and its read-back
///   (legal-pages)/renderLegalPageHTML.js               the document the preview draws
///   (components)/apiError.js                           extractErrorMessage

// ── JS-ish helpers ──────────────────────────────────────────────────────────

/// JavaScript truthiness, for the web's `a || b` chains.
bool _truthy(Object? v) => v != null && v != false && v != '' && v != 0;

/// The first truthy value of [vs], as the web's `a || b || c`.
Object? _or(List<Object?> vs) => vs.firstWhere(_truthy, orElse: () => vs.isEmpty ? null : vs.last);

String _s(Object? v) => v == null ? '' : (v is String ? v : '$v');

Map _map(Object? v) => v is Map ? v : const {};

/// `toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })`.
String legalClock([DateTime? at]) {
  final t = at ?? DateTime.now();
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '${h.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// legal-chat-panel safeStringify.
String safeStringify(Object? value) {
  if (!_truthy(value)) return '';
  if (value is String) return value;
  if (value is List) return value.map(_s).join();
  if (value is Map) return jsonEncode(value);
  return '$value';
}

// ── Models ──────────────────────────────────────────────────────────────────

/// One bubble of the legal chat. [messageType] is the web's: 'user',
/// 'answer', 'data_request', 'page_request', 'page_edit', 'page_create',
/// 'error', 'quota_error' (and 'questions' / 'clarifying-questions').
@immutable
class LegalChatMessage {
  const LegalChatMessage({
    required this.text,
    required this.isUser,
    this.timestamp = '',
    this.messageType,
    this.images = const [],
    this.remaining,
  });

  final String text;
  final bool isUser;
  final String timestamp;
  final String? messageType;

  /// Images sent with a user message this session.
  final List<String> images;

  /// Tokens left, on a quota error that reported it.
  final num? remaining;
}

/// The page's `legalPageData` state.
@immutable
class LegalPageData {
  const LegalPageData({
    this.type = '',
    this.title = '',
    this.description = '',
    this.htmlContent = '',
    this.customCss = '',
    this.customJs = '',
    this.slug = '',
    this.content,
    this.projectId,
    this.projectKind = '',
    this.itemId,
    this.name = '',
    this.serverDescription = '',
  });

  /// The document kind ('dpa', 'privacy-policy').
  final String type;
  final String title;

  /// The prompt the document was asked for (or the record's description).
  final String description;
  final String htmlContent;
  final String customCss;
  final String customJs;
  final String slug;
  final String? content;
  final Object? projectId;

  /// The project's kind ('legal_page'), not [type].
  final String projectKind;
  final Object? itemId;

  /// The record's own name and description, kept apart from [title] and
  /// [description], which a fresh creation overlays with the prompt.
  final String name;
  final String serverDescription;

  static const _keep = Object();

  LegalPageData copyWith({
    String? type,
    String? title,
    String? description,
    String? htmlContent,
    String? customCss,
    String? customJs,
    String? slug,
    Object? content = _keep,
    Object? projectId = _keep,
    String? projectKind,
    Object? itemId = _keep,
    String? name,
    String? serverDescription,
  }) =>
      LegalPageData(
        type: type ?? this.type,
        title: title ?? this.title,
        description: description ?? this.description,
        htmlContent: htmlContent ?? this.htmlContent,
        customCss: customCss ?? this.customCss,
        customJs: customJs ?? this.customJs,
        slug: slug ?? this.slug,
        content: identical(content, _keep) ? this.content : content as String?,
        projectId: identical(projectId, _keep) ? this.projectId : projectId,
        projectKind: projectKind ?? this.projectKind,
        itemId: identical(itemId, _keep) ? this.itemId : itemId,
        name: name ?? this.name,
        serverDescription: serverDescription ?? this.serverDescription,
      );
}

/// What fetchProjectBySlug returns.
@immutable
class LegalProject {
  const LegalProject({
    required this.projectId,
    required this.projectKind,
    required this.itemId,
    required this.name,
    required this.title,
    required this.description,
    required this.type,
    required this.slug,
    required this.htmlContent,
    required this.customCss,
    required this.customJs,
    required this.content,
    required this.chatHistory,
  });

  final Object? projectId;
  final String projectKind;
  final Object? itemId;
  final String name;
  final String title;
  final String description;
  final String type;
  final String slug;
  final String htmlContent;
  final String customCss;
  final String customJs;
  final String? content;
  final List<LegalChatMessage> chatHistory;

  /// Null unless the body says `status` and carries a project.
  static LegalProject? fromJson(Object? data, String slug) {
    final body = _map(data);
    if (!_truthy(body['status']) || body['project'] is! Map) return null;
    final project = body['project'] as Map;
    final item = _map(project['item']);
    final rawChats = project['chats'] is List ? project['chats'] as List : const [];
    return LegalProject(
      projectId: _or([item['project_id'], project['id']]),
      projectKind: _s(_or([project['type'], ''])),
      itemId: item['id'],
      name: _s(_or([item['name'], project['name'], ''])),
      title: _s(_or([item['title'], item['name'], project['name'], ''])),
      description: _s(_or([item['description'], ''])),
      type: _s(_or([item['type'], project['type'], ''])),
      slug: _s(_or([item['slug'], slug])),
      // The persisted document lives in item.htmlcode; item.content is older.
      htmlContent: _s(_or([item['htmlcode'], item['content'], ''])),
      customCss: _s(_or([item['customCss'], ''])),
      customJs: _s(_or([item['customJs'], ''])),
      content: _truthy(item['content']) ? _s(item['content']) : null,
      chatHistory: [for (final c in rawChats) if (c is Map) parseLegalChat(c)],
    );
  }
}

/// fetchProjectBySlug's parseChatMessage: a stored chat row as a bubble.
LegalChatMessage parseLegalChat(Map chat) {
  final isUser = chat['role'] == 'user' || chat['is_user'] == true || chat['sender'] == 'user';
  final rawValue = _or([chat['message'], chat['content'], chat['text'], '']);
  final raw = _s(rawValue);
  final created = DateTime.tryParse(_s(chat['created_at']));
  final ts = created == null ? '' : legalClock(created.toLocal());

  if (isUser) return LegalChatMessage(text: raw, isUser: true, timestamp: ts, messageType: 'user');

  Map? parsed;
  if (rawValue is String && raw.trim().startsWith('{')) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) parsed = decoded;
    } catch (_) {
      // not JSON: plain text
    }
  }

  if (parsed == null) return LegalChatMessage(text: raw, isUser: false, timestamp: ts, messageType: 'answer');

  if (parsed['type'] == 'data_request') {
    final fields = parsed['data_needed'] is List ? parsed['data_needed'] as List : const [];
    final intro = _s(_or([parsed['message'], 'I need some information to proceed.'.tr]));
    final list = fields.isEmpty
        ? ''
        : '\n\n${[for (var i = 0; i < fields.length; i++) '${i + 1}. **${_s(fields[i]).replaceAll('_', ' ')}**'].join('\n')}';
    return LegalChatMessage(text: intro + list, isUser: false, timestamp: ts, messageType: 'data_request');
  }

  if (parsed['type'] == 'page_request') {
    final questions = parsed['questions'] is List ? parsed['questions'] as List : const [];
    final intro = _s(_or([
      parsed['message'],
      'To create your {type}, I need some clarification:'
          .trf({'type': _s(_or([parsed['page_type'], parsed['page'], 'document'.tr]))}),
    ]));
    final list = questions.isEmpty
        ? ''
        : '\n\n${[for (var i = 0; i < questions.length; i++) '${i + 1}. ${_s(questions[i])}'].join('\n')}';
    return LegalChatMessage(text: intro + list, isUser: false, timestamp: ts, messageType: 'page_request');
  }

  if (parsed['type'] == 'page_edit') {
    final summary = _s(_or([
      parsed['summary'],
      "I've updated the {page}. Check the preview.".trf({'page': _s(_or([parsed['page'], 'document'.tr]))}),
    ]));
    return LegalChatMessage(text: summary, isUser: false, timestamp: ts, messageType: 'page_edit');
  }

  final text = _or([parsed['message'], parsed['summary'], parsed['response'], raw]);
  return LegalChatMessage(
    text: text is String ? text : jsonEncode(text),
    isUser: false,
    timestamp: ts,
    messageType: _s(_or([parsed['type'], 'answer'])),
  );
}

/// A legal page reference carried by a reply (the panel's `legalPage`).
@immutable
class LegalPageRef {
  const LegalPageRef({
    this.id,
    this.name,
    this.title,
    this.slug,
    this.url,
    this.type,
    this.content,
    this.htmlContent,
    this.customCss,
    this.customJs,
    this.projectId,
  });

  final Object? id;
  final String? name;
  final String? title;
  final String? slug;
  final String? url;
  final String? type;
  final String? content;
  final String? htmlContent;
  final String? customCss;
  final String? customJs;
  final Object? projectId;
}

/// What the chat panel hands the page's handleSpecialAIReply.
@immutable
class LegalSpecialReply {
  const LegalSpecialReply({
    required this.success,
    this.htmlContent,
    this.content,
    this.customCss,
    this.customJs,
    this.projectId,
    this.legalPage,
    this.isTemplateUse = false,
  });

  final bool success;
  final String? htmlContent;
  final String? content;
  final String? customCss;
  final String? customJs;
  final Object? projectId;
  final LegalPageRef? legalPage;
  final bool isTemplateUse;
}

/// sendLegalPageAIPrompt's reading of POST /projects/{id}/ai-legalpage-chat.
@immutable
class LegalAiResult {
  const LegalAiResult({
    required this.success,
    required this.response,
    this.isPageRequest = false,
    this.isDataRequest = false,
    this.isPageEdit = false,
    this.isPageCreate = false,
    this.questions,
    this.dataNeeded,
    this.pageContent,
    this.page,
    this.pageType,
    this.summary,
    this.htmlContent,
    this.customCss,
    this.customJs,
  });

  final bool success;
  final String response;
  final bool isPageRequest;
  final bool isDataRequest;
  final bool isPageEdit;
  final bool isPageCreate;
  final List<Object?>? questions;
  final List<Object?>? dataNeeded;
  final String? pageContent;
  final String? page;
  final String? pageType;
  final String? summary;
  final String? htmlContent;
  final String? customCss;
  final String? customJs;

  static LegalAiResult fromJson(Object? data) {
    final result = _map(data);
    final replyValue = _or([result['reply'], data]);
    final reply = _map(replyValue);
    final type = reply['type'];
    final replyData = _map(reply['data']);
    String trimmed(Object? v) => v is String ? v.trim() : _s(v).trim();

    var aiText = '';
    List<Object?>? questions;
    List<Object?>? dataNeeded;
    var isPageRequest = false, isDataRequest = false, isPageEdit = false, isPageCreate = false;
    String? pageContent;

    if (type == 'data_request') {
      isDataRequest = true;
      dataNeeded = reply['data_needed'] is List ? List<Object?>.from(reply['data_needed'] as List) : [];
      final needMore = 'I need some additional information to proceed.'.tr;
      aiText = '${_s(_or([reply['message'], needMore]))}\n\n';
      aiText += dataNeeded.isNotEmpty
          ? 'Please provide the following:\n{fields}'.trf({
              'fields': [for (var i = 0; i < dataNeeded.length; i++) '${i + 1}. **${_s(dataNeeded[i]).replaceAll('_', ' ')}**']
                  .join('\n'),
            })
          : '(No specific fields listed — please describe your business/setup.)'.tr;
    } else if (type == 'page_request') {
      isPageRequest = true;
      questions = reply['questions'] is List ? List<Object?>.from(reply['questions'] as List) : [];
      aiText = 'To create a more accurate {type}, I need some clarification:\n\n{questions}'.trf({
        'type': _s(_or([reply['page_type'], reply['page'], 'document'.tr])),
        'questions': questions.isNotEmpty
            ? [for (var i = 0; i < questions.length; i++) '${i + 1}. ${_s(questions[i])}'].join('\n')
            : 'Please provide more details about your needs.'.tr,
      });
    } else if (type == 'page_edit') {
      isPageEdit = true;
      final summary = trimmed(reply['summary']);
      aiText = summary.isNotEmpty
          ? summary
          : "I've updated the {page}. Check the preview.".trf({'page': _s(_or([reply['page'], 'document'.tr]))});
      final raw = replyData['content'];
      pageContent = _truthy(raw) ? safeStringify(raw) : null;
    } else if (type == 'page_create') {
      isPageCreate = true;
      final summary = trimmed(reply['summary']);
      aiText = summary.isNotEmpty
          ? summary
          : 'New {type} has been created.'.trf({'type': _s(_or([reply['page_type'], reply['page'], 'document'.tr]))});
      final raw = _or([reply['content'], replyData['content']]);
      pageContent = _truthy(raw) ? safeStringify(raw) : null;
    } else if (type == 'answer' && _truthy(reply['message'])) {
      aiText = trimmed(reply['message']);
    } else if (_truthy(reply['message'])) {
      aiText = trimmed(reply['message']);
    } else if (replyValue is String) {
      aiText = replyValue.trim();
    } else if (_truthy(result['message']) && result['status'] == true) {
      aiText = trimmed(result['message']);
    } else {
      aiText = 'Your request has been processed — check the preview on the right.'.tr;
    }

    String? opt(Object? v) => _truthy(v) ? _s(v) : null;
    return LegalAiResult(
      success: result['status'] == true,
      response: aiText.trim().isEmpty ? 'Request processed.'.tr : aiText.trim(),
      isPageRequest: isPageRequest,
      isDataRequest: isDataRequest,
      isPageEdit: isPageEdit,
      isPageCreate: isPageCreate,
      questions: questions,
      dataNeeded: dataNeeded,
      pageContent: pageContent,
      page: opt(reply['page']),
      pageType: opt(reply['page_type']),
      summary: opt(reply['summary']),
      // The document comes back under `data`; older shapes used html_content / updated_html.
      htmlContent: opt(_or([replyData['htmlcode'], result['html_content'], result['updated_html']])),
      customCss: opt(replyData['customCss']),
      customJs: opt(replyData['customJs']),
    );
  }
}

/// saveLegalPage's outcome. Never thrown: the caller shows [error] and
/// [details] and keeps the edit pending.
@immutable
class LegalSaveResult {
  const LegalSaveResult({required this.success, this.unverified = false, this.error, this.details = const [], this.status});

  final bool success;

  /// Written, but the read-back could not confirm it.
  final bool unverified;
  final String? error;
  final List<String> details;
  final int? status;
}

/// One saved snapshot (versionsRequest.js normalizeVersion).
@immutable
class LegalVersion {
  const LegalVersion({required this.id, this.createdAt = '', this.versionNumber = '', this.pageName = ''});

  final String id;
  final String createdAt;
  final String versionNumber;
  final String pageName;
}

/// loadProjectVersions' reading of the answer, whose shape is undocumented:
/// the first plausible list, sorted newest first with undated rows last.
List<LegalVersion> parseLegalVersions(Object? result) {
  final r = _map(result);
  final d = _map(r['data']);
  final list = [r['versions'], d['versions'], r['history'], d['history'], d['data'], r['data'], r['items'], result]
      .whereType<List>()
      .firstOrNull;
  if (list == null) return const [];
  String first(Object? source, List<String> keys) =>
      keys.map((k) => _s(_map(source)[k]).trim()).firstWhere((v) => v.isNotEmpty, orElse: () => '');
  const names = ['pagename', 'page_name', 'pageName', 'name', 'title', 'label'];
  final versions = [
    for (final (i, item) in list.whereType<Map>().indexed)
      LegalVersion(
        id: _s(_or([first(item, const ['id', 'uuid', 'version_id', 'versionId']), 'version-$i'])),
        createdAt: first(item, const [
          'created_at', 'createdAt', 'saved_at', 'savedAt', 'timestamp', 'updated_at', 'updatedAt', 'date', //
        ]),
        versionNumber: first(item, const ['version', 'version_number', 'versionNumber', 'revision', 'sequence']),
        pageName: [item, item['page'], item['pageData'], item['snapshot']]
            .map((s) => first(s, names))
            .firstWhere((n) => n.isNotEmpty, orElse: () => ''),
      ),
  ];
  DateTime? at(LegalVersion v) => DateTime.tryParse(v.createdAt);
  return versions
    ..sort((a, b) {
      final (x, y) = (at(a), at(b));
      if (x == null || y == null) return x == y ? 0 : (x == null ? 1 : -1);
      return y.compareTo(x);
    });
}

// ── apiError.js extractErrorMessage ─────────────────────────────────────────

/// extractErrorMessage: the real reason a call failed, whether it is an out
/// of tokens refusal, and the tokens left when the body says.
({String message, List<String> details, bool isQuotaError, num? remaining}) extractLegalError(
  Object error, [
  String? fallback,
]) {
  final body = error is ApiException ? _map(error.body) : const {};
  final errMessage = error is ApiException
      ? error.message
      : error is StateError
          ? error.message
          : '$error'.replaceFirst(RegExp(r'^(Exception|Bad state): '), '');
  final quota = [body['error'], body['message'], errMessage].whereType<String>().firstWhere(
        (t) => t.isNotEmpty && isQuotaMessage(t),
        orElse: () => '',
      );
  final message = quota.isNotEmpty
      ? quota
      : (body['message'] is String && (body['message'] as String).isNotEmpty)
          ? body['message'] as String
          : (body['error'] is String && (body['error'] as String).isNotEmpty)
              ? body['error'] as String
              : errMessage.isNotEmpty
                  ? errMessage
                  : (fallback ?? 'Something went wrong. Please try again.'.tr);

  final details = <String>[];
  final err = body['error'] is String ? (body['error'] as String).trim() : '';
  if (err.isNotEmpty && err != _s(body['message']).trim()) details.add(err);
  final errors = body['errors'];
  if (errors is Map) {
    for (final v in errors.values) {
      for (final line in v is List ? v : [v]) {
        if (line is String && line.trim().isNotEmpty) details.add(line.trim());
      }
    }
  }
  final remaining = body['remaining'];
  return (message: message, details: details, isQuotaError: quota.isNotEmpty, remaining: remaining is num ? remaining : null);
}

// ── The API ─────────────────────────────────────────────────────────────────

/// legal-chat-panel's createAILegalPage: the description for each type.
const legalTypeDescriptions = {
  'terms-of-service': 'Terms Of Service',
  'privacy-policy': 'Privacy Policy',
  'cookie-policy': 'Cookie Policy',
  'refund-policy': 'Refund Policy',
  'disclaimer': 'Disclaimer',
  'copyright-notice': 'Copyright Notice',
  'acceptable-use-policy': 'Acceptable Use Policy',
  'dmca-policy': 'DMCA Policy',
  'end-user-license-agreement': 'EULA',
  'accessibility-statement': 'Accessibility Statement',
  'governing-law': 'Governing Law',
  'user-generated-content-policy': 'User-Generated Content Policy',
  'return-and-exchange-policy': 'Return and Exchange Policy',
  'limitation-of-liability': 'Limitation of Liability',
  'indemnification-clause': 'Indemnification Clause',
  'termination-clause': 'Termination Clause',
  'coppa-policy': 'COPPA Policy',
  'payment-terms': 'Payment Terms',
  'subscription-terms': 'Subscription Terms',
  'third-party-links-disclaimer': 'Third-Party Links Disclaimer',
};

/// saveLegalPage.js UPDATE_LEGAL_PAGE_ENDPOINT.
const updateLegalPageEndpoint = '/legal-pages/update-page';

class LegalBuilderApi {
  LegalBuilderApi(this._api);

  final ApiClient _api;

  /// fetchProjectBySlug('legal_page', slug): null when there is no such
  /// project (the web logs and returns null on any failure too).
  Future<LegalProject?> fetchProject(String slug) async {
    if (slug.isEmpty) return null;
    try {
      final data = await _api.get('/projects/legal_page/${Uri.encodeComponent(slug)}');
      return LegalProject.fromJson(data, slug);
    } on ApiException {
      return null;
    }
  }

  /// POST /projects/save-template-custom-message; failures are only logged.
  Future<void> saveTemplateMessage(Object? projectId, String message) async {
    if (!_truthy(projectId) || message.isEmpty) return;
    try {
      await _api.post('/projects/save-template-custom-message', body: {'project_id': projectId, 'message': message});
    } on ApiException catch (e) {
      debugPrint('[saveTemplateMessage] Failed to save message: $e');
    }
  }

  /// createAILegalPage: POST /legal-pages/ai-store.
  Future<LegalSpecialReply> createAiLegalPage(String type) async {
    final description = legalTypeDescriptions[type] ?? type;
    final data = _map(await _api.post('/legal-pages/ai-store', body: {'pagename': type.trim(), 'description': description}));
    final page = _map(_or([data['legalpage'], data['legalPage'], data['legal_page'], const {}]));
    return LegalSpecialReply(
      success: true,
      projectId: page['project_id'],
      legalPage: LegalPageRef(
        id: page['id'],
        name: _s(_or([page['name'], type])),
        slug: _truthy(page['slug']) ? _s(page['slug']) : null,
        url: _truthy(page['url']) ? _s(page['url']) : null,
        projectId: page['project_id'],
        type: _truthy(page['type']) ? _s(page['type']) : null,
        content: _truthy(page['content']) ? _s(page['content']) : null,
      ),
    );
  }

  /// sendLegalPageAIPrompt: POST /projects/{projectId}/ai-legalpage-chat.
  Future<LegalAiResult> sendPrompt(
    Object projectId,
    String prompt, {
    String? legalSlug,
    String? pageName,
    String saveChat = 'yes',
    required String model,
  }) async {
    final text = prompt.trim();
    if (text.isEmpty) throw StateError('Prompt cannot be empty'.tr);
    final data = await _api.post('/projects/$projectId/ai-legalpage-chat', body: {
      'message': text,
      'legal_slug': (legalSlug ?? '').isEmpty ? null : legalSlug,
      'pagename': _or([pageName, legalSlug, 'legal-page']),
      'save_chat': saveChat,
      'model': model,
    });
    return LegalAiResult.fromJson(data);
  }

  /// createLegalPageFromAIResponse: POST /legal-pages/create-custom-legal-page.
  /// Throws when the response carries no page.
  Future<LegalSpecialReply> createFromAiResponse({
    required String page,
    required String pageContent,
    String? summary,
    String? existingSlug,
  }) async {
    final rawPage = page.isEmpty ? 'legal-document' : page;
    String cap(String w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1);
    final formattedType = rawPage.split('-').map(cap).join(' ');
    String capitalizeWords(String s) => s.split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase()).join(' ');
    final data = _map(await _api.post('/legal-pages/create-custom-legal-page', body: {
      'name': rawPage,
      'type': formattedType == 'DMCA Policy' ? formattedType : capitalizeWords(formattedType),
      'slug': (existingSlug ?? '').isEmpty ? null : existingSlug,
      'description': summary ?? 'AI-generated legal document',
      'content': pageContent,
    }));
    final saved = _or([data['legalpage'], data['legalPage'], data['data']]);
    if (saved is! Map) throw StateError('No legal page data in response'.tr);
    final html = _s(_or([saved['content'], saved['html_content'], '']));
    return LegalSpecialReply(
      success: true,
      htmlContent: html,
      legalPage: LegalPageRef(
        id: saved['id'],
        slug: _truthy(saved['slug']) ? _s(saved['slug']) : null,
        type: _truthy(saved['type']) ? _s(saved['type']) : null,
        name: _truthy(saved['name']) ? _s(saved['name']) : null,
        url: _truthy(saved['url']) ? _s(saved['url']) : null,
        content: _truthy(saved['content']) ? _s(saved['content']) : null,
        htmlContent: html,
        projectId: saved['project_id'],
      ),
    );
  }

  /// handleSpecialAIReply's `fetch(reply.legalPage.url)`: the page's HTML, or
  /// null on any failure.
  Future<String?> fetchHtml(String url) async {
    try {
      final res = await Dio().get<String>(url, options: Options(responseType: ResponseType.plain));
      return res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300 ? res.data : null;
    } catch (e) {
      debugPrint('[handleSpecialAIReply] Failed to fetch HTML from URL: $e');
      return null;
    }
  }

  /// readStoredRecord: what the server holds now, or null when the read
  /// itself fails (not the same as "stored nothing").
  Future<({String content, String name})?> readStoredRecord(String slug) async {
    try {
      final data = await _api.get(
        '/projects/legal_page/${Uri.encodeComponent(slug)}',
        // Served from cache this would echo the pre-save document.
        query: {'_': DateTime.now().millisecondsSinceEpoch},
      );
      final item = _map(_map(data)['project'])['item'];
      if (item is! Map) return null;
      return (content: _s(_or([item['htmlcode'], item['content'], ''])), name: _s(_or([item['name'], ''])));
    } on ApiException catch (e) {
      debugPrint('[legal-save] Could not read the record back to verify: $e');
      return null;
    }
  }

  /// versionsRequest.js loadProjectVersions:
  /// GET /projects-version-history/{projectId}/versions, newest first.
  Future<List<LegalVersion>> loadVersions(Object projectId) async {
    final data = await _api.get(
      '/projects-version-history/${Uri.encodeComponent('$projectId')}/versions',
      fallback: 'Failed to load version history'.tr,
    );
    return parseLegalVersions(data);
  }

  /// versionsRequest.js restoreProjectVersion, for the one page a legal
  /// document is. The route's page type is 'legal': it rejects the project's
  /// own 'legal_page'. Returns the server's message.
  Future<String> restoreVersion({required Object projectId, required Object pageId, required String versionId}) async {
    final data = _map(await _api.post(
      '/projects-version-history/${Uri.encodeComponent('$projectId')}/pages/legal/${Uri.encodeComponent('$pageId')}'
      '/versions/${Uri.encodeComponent(versionId)}/restore',
      fallback: 'Failed to restore this version'.tr,
    ));
    if (data['status'] == false || data['success'] == false) {
      throw ApiException(_s(_or([data['message'], data['error'], 'Failed to restore this version'.tr])));
    }
    final message = _s(data['message']).trim();
    return message.isEmpty ? 'This version has been restored.'.tr : message;
  }

  /// saveLegalPage: POST /legal-pages/update-page, confirmed by reading the
  /// record back — this endpoint reports success for writes it discards.
  Future<LegalSaveResult> savePage({
    required String slug,
    required String pageName,
    required String htmlContent,
    String customCss = '',
    String customJs = '',
  }) async {
    if (slug.isEmpty) return LegalSaveResult(success: false, error: 'This document has no slug to save against.'.tr);
    final payload = {
      'slug': slug,
      'pageData': jsonEncode([
        {'pageName': pageName.isEmpty ? 'Untitled' : pageName, 'htmlcode': htmlContent, 'customCss': customCss, 'customJs': customJs},
      ]),
    };

    final before = await readStoredRecord(slug);
    try {
      final data = _map(await _api.post(updateLegalPageEndpoint, body: payload));
      if (data['status'] == false || data['success'] == false) {
        return LegalSaveResult(success: false, error: _s(_or([data['message'], data['error'], 'The server refused the save.'.tr])));
      }
    } on ApiException catch (e) {
      final info = extractLegalError(e, 'Failed to save changes.'.tr);
      return LegalSaveResult(success: false, error: info.message, details: info.details, status: e.statusCode ?? 0);
    }

    final after = await readStoredRecord(slug);
    if (after == null) return const LegalSaveResult(success: true, unverified: true);
    if (looksStored(htmlContent, after.content)) return const LegalSaveResult(success: true);
    if (before != null && normalizeLegalHtml(after.content) == normalizeLegalHtml(before.content)) {
      return LegalSaveResult(
        success: false,
        error: 'The server accepted the save but never stored it.'.tr,
        details: ['Your edit is still here — do not reload. Report this to backend.'.tr],
      );
    }
    return LegalSaveResult(
      success: false,
      error: 'The server saved something other than your edit.'.tr,
      details: ['The document changed but does not match what was sent. Reload before editing further.'.tr],
    );
  }
}

final legalBuilderApiProvider = Provider<LegalBuilderApi>((ref) => LegalBuilderApi(ref.watch(apiClientProvider)));

/// saveLegalPage.js normalize: markup differences that carry no meaning.
String normalizeLegalHtml(String html) =>
    html.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'>\s+<'), '><').trim();

/// saveLegalPage.js looksStored: an exact match, or a distinctive slice from
/// the middle of what was sent surviving in what came back.
bool looksStored(String sent, String stored) {
  final a = normalizeLegalHtml(sent);
  final b = normalizeLegalHtml(stored);
  if (a.isEmpty) return false;
  if (a == b) return true;
  if (a.length < 200) return false;
  final mid = a.length ~/ 2;
  return b.contains(a.substring(mid - 75, mid + 75));
}

// ── A prompt staged for the builder ─────────────────────────────────────────

/// The web's sessionStorage `pendingLegalPagePrompt`: legal-pages-interface
/// stages what the person typed right before opening the builder, which reads
/// and clears it on load and sends it.
class PendingLegalPrompt extends Notifier<String?> {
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

final pendingLegalPromptProvider = NotifierProvider<PendingLegalPrompt, String?>(PendingLegalPrompt.new);

// ── renderLegalPageHTML.js ──────────────────────────────────────────────────

/// stripStyleTags.js.
String stripStyleTags(String html) =>
    html.replaceAll(RegExp(r'<style(?=[\s/>])[^>]*>[\s\S]*?<\/style\s*>', caseSensitive: false), '');

/// convertMarkdownToHTML: markdown the AI left between HTML parts.
String convertLegalMarkdown(String html) {
  // html.split(/(?=\*\*[A-Z])/)
  final starts = [0, for (final m in RegExp(r'\*\*[A-Z]').allMatches(html)) if (m.start > 0) m.start];
  final parts = [for (var i = 0; i < starts.length; i++) html.substring(starts[i], i + 1 < starts.length ? starts[i + 1] : html.length)];
  return parts.map((part) {
    if (part.trimLeft().startsWith('<')) return part;
    var p = part;
    p = p.replaceAllMapped(RegExp(r'^## (.+)$', multiLine: true), (m) => '<h2>${m[1]}</h2>');
    p = p.replaceAllMapped(RegExp(r'^# (.+)$', multiLine: true), (m) => '<h1>${m[1]}</h1>');
    p = p.replaceAllMapped(RegExp(r'^\*\*([^*]+)\*\*:', multiLine: true), (m) => '<h3>${m[1]}</h3>');
    p = p.replaceAllMapped(RegExp(r'^- \*\*([^*]+)\*\*: ([\s\S]+?)(?=\n- |\n\n|\n\*\*|$)', multiLine: true), (m) {
      final body = m[2]!.trim().replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (b) => '<strong>${b[1]}</strong>');
      return '<li><strong>${m[1]}</strong>: $body</li>';
    });
    p = p.replaceAllMapped(RegExp(r'(<li>[\s\S]+?<\/li>(\s*<li>[\s\S]+?<\/li>)*)'), (m) => '<ul>${m[1]}</ul>');
    p = p.replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => '<strong>${m[1]}</strong>');
    p = p.replaceAllMapped(RegExp(r'^- (.+)$', multiLine: true), (m) => '<li>${m[1]}</li>');
    // The web's "orphan" check tests a match that always starts with <li>, so it always wraps.
    p = p.replaceAllMapped(RegExp(r'(<li>[^<]+<\/li>)'), (m) => '<ul>${m[1]}</ul>');
    p = p.replaceAllMapped(RegExp(r'^(?!<)(.{10,})$', multiLine: true), (m) => '<p>${m[1]}</p>');
    return p;
  }).join();
}

const _legalCss = r'''
@import url('https://fonts.googleapis.com/css2?family=Manrope:wght@400;500;700');
@import url('https://fonts.googleapis.com/css2?family=Clicker+Script&family=Jost:wght@200;300;400;500;600;700;800;900&display=swap');

*{
    padding: 0;
    margin: 0;
    box-sizing: border-box;
}

.woxelo-legalterm-template-1-wrapper.terms-container{
    font-family: "Poppins", sans-serif;
    font-weight: 500 !important;
}

.woxelo-legalterm-template-1-wrapper .terms-hero{
    height: 45vh;
    background-size: cover;
    background-position: center;
    width: 100%;
    color: white;
    padding: 20px;
}

.termHero-link{
    font-size: 25px;
    cursor: pointer;
    color: #fff;
}

.woxelo-legalterm-template-1-wrapper .termsHero-title{
    height: 100%;
    width: 100%;
    display: flex;
    align-items: center;
    justify-content: center;
}

.woxelo-legalterm-template-1-wrapper .terms-hero h2{
    text-align: center;
    font-size: 30px;
    max-width: 900px;
    letter-spacing: 1px;
    margin-top: -20px;
}

.woxelo-legalterm-template-1-wrapper .terms-content{
    padding:50px 200px;
    margin-top: 70px;
}

.woxelo-legalterm-template-1-wrapper .terms-content h1,
.woxelo-legalterm-template-1-wrapper .terms-content h2,
.woxelo-legalterm-template-1-wrapper .terms-content h3,
.woxelo-legalterm-template-1-wrapper .terms-content h4,
.woxelo-legalterm-template-1-wrapper .terms-content h5,
.woxelo-legalterm-template-1-wrapper .terms-content h6{
    color: #2E3A46 !important;
    margin-bottom: 1rem !important;
    margin-top: 1rem !important;
    font-weight: 700;
}

.woxelo-legalterm-template-1-wrapper .terms-content h1{
    font-size: 2.375rem;
}

.woxelo-legalterm-template-1-wrapper .terms-content small{
    margin-top: 1.5rem !important;
    margin-bottom: 1.5rem !important;
    display: block;
}

.woxelo-legalterm-template-1-wrapper .terms-content h2{
    font-size: 1.875rem;
}

.woxelo-legalterm-template-1-wrapper .terms-content p{
    font-size: 15px;
    line-height: 1.5;
    margin-bottom: 1rem;
    color: #131920;
    word-spacing: 0.5px;
}

.woxelo-legalterm-template-1-wrapper .terms-content h3{
    font-size: 1.5rem;
}

.woxelo-legalterm-template-1-wrapper footer{
    background-color: whitesmoke;
    padding: 20px;
    text-align: center;
}

.woxelo-legalterm-template-1-wrapper footer p{
    font-size: 15px;
    line-height: 1.5;
    margin-bottom: 1rem;
    color: #131920;
    word-spacing: 0.5px;
}

/* responsive */
@media (max-width:1350px) {
    .woxelo-legalterm-template-1-wrapper .terms-content{
        padding:50px 100px;
    }
}

@media (max-width:1200px) {
    .woxelo-legalterm-template-1-wrapper .terms-content p{
        font-size: 14px;
    }
}

@media (max-width:600px) {
    .woxelo-legalterm-template-1-wrapper .terms-content{
        padding:30px;
    }
}

@media (max-width:400px) {
    .woxelo-legalterm-template-1-wrapper .terms-content{
        padding:50px 15px;
        margin-top: 25px;
    }
}
''';

/// renderLegalPageHTML: the full standalone document — page HTML, the legal
/// stylesheet, Bootstrap, Font Awesome, the page's customCss and customJs.
///
/// The web adds `data-editable` attributes here in edit mode (with
/// DOMParser); the desktop preview does the same inside the page, see
/// legal_preview.dart.
String renderLegalPageHtml({
  required String htmlContent,
  String title = 'Legal Document',
  String customCss = '',
  String customJs = '',
  bool editMode = false,
}) {
  if (htmlContent.isEmpty) {
    return '<!DOCTYPE html><html><body><div class="p-8 text-center text-gray-500">No content available</div></body></html>';
  }
  // Styles go before the markdown pass, which would litter a stylesheet with tags.
  var fragment = stripStyleTags(htmlContent.trim());
  fragment = convertLegalMarkdown(fragment);
  fragment = fragment
      .replaceAll(RegExp(r'<!DOCTYPE[^>]*>', caseSensitive: false), '')
      // The web's replacement is '$1' with no group, which JS inserts literally.
      .replaceAll(RegExp(r'<html[^>]*>[\s\S]*?<\/html>', caseSensitive: false), r'$1')
      .replaceAll(RegExp(r'<head[^>]*>[\s\S]*?<\/head>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<body[^>]*>|<\/body>', caseSensitive: false), '')
      .trim();

  final editCss = editMode
      ? '''

      [data-editable] { cursor: pointer; transition: all 0.2s; }
      [data-editable]:hover { outline: 2px dashed #6610f2; outline-offset: 4px; background: rgba(102,16,242,0.04); }
    '''
      : '';

  return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>$title</title>

<style>
  $_legalCss
</style>

  <!-- Bootstrap 5 -->
  <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet" integrity="sha384-QWTKZyjpPEjISv5WaRU9OFeRpok6YctnYmDr5pNlyT2bRjXh0JMhjY6hW+ALEwIH" crossorigin="anonymous">

  <!-- Font Awesome -->
  <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.0/css/all.min.css">


  <!-- Custom overrides -->
  <style>
    body {
      margin: 0;
      padding: 0;
      font-family: 'Inter', system-ui, sans-serif;
      background: #ffffff;
      color: #000000;
      line-height: 1.7;
    }
    h1, h2, h3, h4, h5, h6 { color: #111827; }
    a { color: #4f46e5; }

    footer { text-align: center; padding: 2rem; margin-top: 4rem; border-top: 1px solid #e5e7eb; color: #6b7280; }
    $editCss
  </style>

  <!-- Document-specific styles generated for this page (must win over defaults) -->
  ${customCss.isNotEmpty ? '<style>\n$customCss\n</style>' : ''}
</head>
<body>
  ${fragment.isNotEmpty ? fragment : '<p class="text-center text-gray-500">No content generated yet</p>'}

  <!-- Bootstrap JS -->
  <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>

  <!-- Suppress common iframe warnings -->
  <script>
    window.addEventListener('error', e => {
      if (e.message.includes('CORS') || e.message.includes('Cookie') || e.message.includes('Refused')) {
        e.preventDefault();
      }
    }, true);
  </script>

  <!-- Document-specific behaviour generated for this page -->
  ${customJs.isNotEmpty ? '<script>\n$customJs\n</script>' : ''}
</body>
</html>''';
}
