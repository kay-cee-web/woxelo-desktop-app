import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../content/blog/blog_html.dart' show htmlToMarkdown, markdownToHtml;
import 'email_html_view.dart' show decodeHtmlEntities;
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/session_store.dart';
import 'email_api.dart';

/// The calls behind the four Email Marketing pages ported after the first
/// batch: contacts/[listId], create-email-campaign, email-campaign-templates
/// and email-editor/[slug]. A sibling of [EmailApi] (which the list pages
/// keep) so each test fakes only what its pages use.
///
/// From AuthContext.js: fetchContacts, createContact, updateContact,
/// deleteContact, importContacts, uploadImportedContact,
/// createEmailCampaignScratch, updateEmailCampaign, fetchEmailCampaignById,
/// generateEmailWithAI, fetchEmailCampaignTemplates, fetchEmailTemplateSingle,
/// createEmailCampaignFromTemplate. From AddContactModal: the countriesnow.space
/// country/city lookups. From the email editor's own script
/// (public/email-editor/custom/script.js): get-campaign, update-template,
/// send-test-email-to-user, update-send-template and generate-subject-ai.

Object? _get(Object? map, String key) => map is Map ? map[key] : null;

Object? _or(List<Object?> values) => values.firstWhere(jsTruthy, orElse: () => null);

List<EmailRow> _rows(Object? list) =>
    list is List ? list.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];

String _message(Object? result, String fallback) {
  final m = _get(result, 'message');
  return jsTruthy(m) ? '$m' : fallback;
}

/// A CSV the user picked or dropped.
class CsvFile {
  const CsvFile({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;

  String get text => utf8.decode(bytes, allowMalformed: true);
}

/// fetchContacts' `{ contacts, pagination, list }`.
class ContactsResult {
  const ContactsResult({required this.contacts, required this.pagination, this.list});

  final List<EmailRow> contacts;
  final EmailPagination pagination;

  /// `result.list || null`: the list's meta (name, description, status, contacts_count).
  final EmailRow? list;
}

/// AddContactModal's form.
class ContactForm {
  const ContactForm({
    required this.firstName,
    this.lastName = '',
    required this.email,
    this.phone = '',
    this.country = '',
    this.city = '',
    this.address = '',
    this.status = 'active',
  });

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String country;
  final String city;
  final String address;
  final String status;

  /// createContact's payload (every field trimmed, blanks as '').
  Map<String, Object?> toCreatePayload(Object? listId) => {
        'first_name': firstName.trim(),
        'last_name': lastName.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'country': country.trim(),
        'city': city.trim(),
        'address': address.trim(),
        'status': status.isEmpty ? 'active' : status,
        'list_id': jsTruthy(listId) ? listId : null,
      };

  /// updateContact's payload: the modal sends every field, so every field goes.
  Map<String, Object?> toUpdatePayload() => {
        'first_name': firstName.trim(),
        'last_name': lastName.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'country': country.trim(),
        'city': city.trim(),
        'address': address.trim(),
        'status': status,
      };
}

/// The create-email-campaign form as handleSubmit builds it.
class CampaignPayload {
  const CampaignPayload({
    required this.deliveryType,
    required this.mailAccountId,
    required this.listId,
    required this.subject,
    required this.body,
    required this.scheduleDatetime,
  });

  final String deliveryType;
  final String? mailAccountId;
  final String listId;
  final String subject;
  final String body;

  /// `YYYY-MM-DDTHH:mm` or ''.
  final String scheduleDatetime;

  static int? _number(String? v) => v == null || v.isEmpty ? null : (int.tryParse(v) ?? num.tryParse(v)?.toInt());

  Map<String, Object?> toJson() => {
        'delivery_type': deliveryType,
        'mail_account_id': _number(mailAccountId),
        'list_id': _number(listId),
        'subject': subject.trim(),
        'body': body.trim(),
        'schedule_datetime': scheduleDatetime.isEmpty ? null : scheduleDatetime,
      };
}

/// One template card, as parseEmailTemplatesHtml builds it.
class EmailTemplate {
  const EmailTemplate({
    required this.id,
    required this.name,
    required this.type,
    required this.partial,
    required this.section,
    required this.htmlContent,
    this.image,
  });

  final String id;
  final String name;
  final String type;
  final String partial;
  final String section;
  final String htmlContent;

  /// Always null from the API; the card renders [htmlContent] instead.
  final String? image;
}

/// The editor's `CURRENT_CAMPAIGN`: GET /email-campaigns/get-campaign/{slug}.
class EditorCampaign {
  const EditorCampaign({required this.campaign, required this.mailAccounts, required this.lists});

  final EmailRow campaign;
  final List<EmailRow> mailAccounts;
  final List<EmailRow> lists;

  /// `campaign.body`, the design HTML.
  String get body => jsTruthy(campaign['body']) ? '${campaign['body']}' : '';
}

/// The editor's update-send-template form.
class SendCampaignForm {
  const SendCampaignForm({
    required this.slug,
    required this.mailAccountId,
    required this.recipients,
    required this.recipientDetails,
    required this.subject,
    required this.body,
    required this.scheduleDatetime,
  });

  final String slug;
  final String mailAccountId;

  /// The manual addresses joined with ', ', or the chosen list id.
  final String recipients;

  /// 'manually' | 'existing'.
  final String recipientDetails;
  final String subject;
  final String body;
  final String scheduleDatetime;

  Map<String, String> toFields() => {
        'mailaccount_id': mailAccountId,
        'list': recipients,
        'subject': subject,
        'status': '4',
        'slug': slug,
        'recipientDetails': recipientDetails,
        'body': body,
        'schedule_datetime': scheduleDatetime,
      };
}

/// The template partials in display order, with the label the type filter uses.
const emailTemplatePartials = [
  ('basic-templates', /*tr*/ 'Basic'),
  ('welcome-templates', /*tr*/ 'Welcome'),
  ('announce-templates', /*tr*/ 'Announce'),
  ('educate-inform-templates', /*tr*/ 'Educate-inform'),
  ('invite-to-event-templates', /*tr*/ 'Invite-to-event'),
  ('seasonal-templates', /*tr*/ 'Seasonal'),
  ('sell-product-templates', /*tr*/ 'Promotional'),
  ('newsletter-templates', /*tr*/ 'Newsletter'),
  ('thank-you-templates', /*tr*/ 'Thank You'),
  ('sms-templates', /*tr*/ 'SMS'),
];

final _templateDiv = RegExp(
  r'<div[^>]*class="[^"]*weviy-email-marketing-template[^"]*"[^>]*data-template="([^"]+)"[^>]*>([\s\S]*?)</div>\s*(?=<div[^>]*class="[^"]*weviy-email-marketing-template|$)',
  caseSensitive: false,
);

/// parseEmailTemplatesHtml: each `weviy-email-marketing-template` div with its
/// `data-template` key becomes a card named "Basic Template 1".
List<EmailTemplate> parseEmailTemplatesHtml(String html, String partial, String label) {
  if (html.isEmpty) return const [];
  return [
    for (final m in _templateDiv.allMatches(html))
      EmailTemplate(
        id: '${partial}__${m[1]}',
        name: m[1]!.replaceAll('-', ' ').replaceAllMapped(RegExp(r'\b\w'), (c) => c[0]!.toUpperCase()),
        type: label,
        partial: partial,
        section: m[1]!,
        htmlContent: m[0]!,
      ),
  ];
}

/// "May be JSON-wrapped or raw HTML": `parsed.html || parsed.data || parsed.content || text`.
String unwrapHtml(Object? response) {
  Object? parsed = response;
  if (response is String) {
    try {
      parsed = jsonDecode(response);
    } catch (_) {
      return response;
    }
  }
  if (parsed is Map) {
    final v = _or([parsed['html'], parsed['data'], parsed['content']]);
    if (v is String) return v;
  }
  return response is String ? response : (response == null ? '' : jsonEncode(response));
}

// ── Quota wording ────────────────────────────────────────────────────────────

const _quotaPhrases = [
  'quota',
  'limit exceeded',
  'rate limit',
  'too many requests',
  'plan limit',
  'usage limit',
  'token limit',
  'upgrade',
  'credits',
  'subscription',
  'run out',
  'out of ai token',
  'out of token',
  'has reached',
];

/// apiError.js isQuotaMessage().
bool isQuotaMessage(String text) {
  final lower = text.toLowerCase();
  return _quotaPhrases.any(lower.contains) || (lower.contains('token') && lower.contains('limit'));
}

/// The email editor's woxelomail_isQuotaError() wording test.
bool isEditorQuotaMessage(String text) =>
    RegExp('run out of tokens|out of credits|quota|insufficient tokens|upgrade your plan', caseSensitive: false)
        .hasMatch(text);

/// woxelomail_errorText's "statusText only" filter: those words tell nobody anything.
String editorErrorText(String? message, String fallback) {
  final text = (message ?? '').trim();
  if (text.isEmpty) return fallback;
  if (RegExp(r'^(bad request|unprocessable (entity|content)|internal server error|forbidden|unauthorized|not found|conflict|too many requests)$',
          caseSensitive: false)
      .hasMatch(text)) {
    return fallback;
  }
  return text;
}

class EmailPagesApi {
  EmailPagesApi(this._client, {Dio? external}) : _external = external ?? Dio();

  final ApiClient _client;

  /// No auth header: countriesnow.space is a public third-party API.
  final Dio _external;

  Dio get _dio => _client.dio;

  /// A Dio call with the backend's own words on failure.
  Future<dynamic> _call(Future<Response<dynamic>> Function() call, String fallback) async {
    try {
      return (await call()).data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: fallback);
    }
  }

  static void _requireId(Object? id, String message) {
    if (!jsTruthy(id)) throw ApiException(message);
  }

  // ── Contacts ───────────────────────────────────────────────────────────────

  /// GET /contacts/{list_id}?page=1&per_page=15 (or /contacts) —
  /// `contacts || data.data || data`, plus `list`.
  Future<ContactsResult> fetchContacts({int page = 1, Map<String, String> filters = const {}, Object? listId}) async {
    final query = {
      'page': '$page',
      'per_page': '15',
      if ((filters['search'] ?? '').isNotEmpty) 'search': filters['search']!,
      if ((filters['status'] ?? '').isNotEmpty) 'status': filters['status']!,
    };
    final result = await _client.get(jsTruthy(listId) ? '/contacts/$listId' : '/contacts',
        query: query, fallback: 'Failed to fetch contacts'.tr);
    final data = _get(result, 'data');
    final raw = _or([_get(result, 'contacts'), _get(data, 'data'), data]);
    final contacts = _rows(raw);
    final list = _get(result, 'list');
    return ContactsResult(
      contacts: contacts,
      pagination: EmailPagination.from(result, raw is List ? raw.length : 0),
      list: list is Map && jsTruthy(list) ? Map<String, dynamic>.from(list) : null,
    );
  }

  /// POST /store-contact/{list_id} (or /store-contact).
  Future<String> createContact(ContactForm form, {Object? listId}) async {
    final result = await _client.post(jsTruthy(listId) ? '/store-contact/$listId' : '/store-contact',
        body: form.toCreatePayload(listId), fallback: 'Failed to create contact'.tr);
    return _message(result, 'Contact created successfully'.tr);
  }

  /// PUT /update-contact/{id}.
  Future<String> updateContact(Object? id, ContactForm form) async {
    _requireId(id, 'Contact ID is required'.tr);
    final result =
        await _client.put('/update-contact/$id', body: form.toUpdatePayload(), fallback: 'Failed to update contact'.tr);
    return _message(result, 'Contact updated successfully'.tr);
  }

  /// DELETE /delete-contact/{id}.
  Future<String> deleteContact(Object? id) async {
    _requireId(id, 'Contact ID is required'.tr);
    final result = await _client.delete('/delete-contact/$id', fallback: 'Failed to delete contact'.tr);
    return _message(result, 'Contact deleted successfully'.tr);
  }

  /// GET https://countriesnow.space/api/v0.1/countries — the names, sorted.
  Future<List<String>> fetchCountries() async {
    final res = await _external.get<dynamic>('https://countriesnow.space/api/v0.1/countries');
    final data = res.data is String ? jsonDecode(res.data as String) : res.data;
    if (_get(data, 'error') == true || _get(data, 'data') is! List) return const [];
    final names = [for (final c in _get(data, 'data') as List) if (_get(c, 'country') != null) '${_get(c, 'country')}'];
    return names..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// POST https://countriesnow.space/api/v0.1/countries/cities `{ country }` — sorted.
  Future<List<String>> fetchCities(String country) async {
    final res = await _external.post<dynamic>('https://countriesnow.space/api/v0.1/countries/cities',
        data: {'country': country}, options: Options(contentType: Headers.jsonContentType));
    final data = res.data is String ? jsonDecode(res.data as String) : res.data;
    if (_get(data, 'error') == true || _get(data, 'data') is! List) return const [];
    return [for (final c in _get(data, 'data') as List) '$c']..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  static FormData _csvForm(CsvFile file) =>
      FormData()..files.add(MapEntry('csvFile', MultipartFile.fromBytes(file.bytes, filename: file.name)));

  /// POST /store-imported-contact (multipart `csvFile`). Resolves to the message.
  Future<String> importContacts(CsvFile file) async {
    final result =
        await _call(() => _dio.post('/store-imported-contact', data: _csvForm(file)), 'Failed to upload CSV file'.tr);
    return _message(result, 'File uploaded successfully'.tr);
  }

  /// POST /upload-imported-contact/{listId}: the CSV again, each
  /// `import_*` field's 1-based column index, and `import_list`.
  Future<String> uploadImportedContact(Object? listId, Map<String, int> mapping, CsvFile file) async {
    final form = _csvForm(file);
    mapping.forEach((k, v) => form.fields.add(MapEntry(k, '$v')));
    if (jsTruthy(listId)) form.fields.add(MapEntry('import_list', '$listId'));
    final path = jsTruthy(listId) ? '/upload-imported-contact/$listId' : '/upload-imported-contact';
    final result = await _call(() => _dio.post(path, data: form), 'Failed to import contacts'.tr);
    return _message(result, 'Contacts imported successfully'.tr);
  }

  // ── Campaigns ──────────────────────────────────────────────────────────────

  /// GET /email-campaigns/{id} — `emailcampaign || email_campaign || campaign || data || result`.
  Future<EmailRow> fetchEmailCampaignById(Object? id) async {
    _requireId(id, 'Campaign ID is required'.tr);
    final result = await _client.get('/email-campaigns/$id', fallback: 'Failed to fetch campaign'.tr);
    final c = _or([
      _get(result, 'emailcampaign'),
      _get(result, 'email_campaign'),
      _get(result, 'campaign'),
      _get(result, 'data'),
      result,
    ]);
    if (c is! Map) throw ApiException('Could not load campaign details'.tr);
    return Map<String, dynamic>.from(c);
  }

  /// POST /email-campaigns/create-from-plain.
  Future<String> createEmailCampaignScratch(CampaignPayload payload) async {
    final result = await _client.post('/email-campaigns/create-from-plain',
        body: payload.toJson(), fallback: 'Failed to create campaign'.tr);
    return _message(result, 'Campaign created successfully'.tr);
  }

  /// PUT /email-campaigns/{id}.
  Future<String> updateEmailCampaign(Object? id, CampaignPayload payload) async {
    _requireId(id, 'Campaign ID is required'.tr);
    final result =
        await _client.put('/email-campaigns/$id', body: payload.toJson(), fallback: 'Failed to update campaign'.tr);
    return _message(result, 'Campaign updated successfully'.tr);
  }

  /// generateEmailWithAI: POST /email-campaigns/generate-email-ai, then
  /// (non-fatal) /email-campaigns/generate-subject-ai on the body. Errors
  /// carry the web's friendly wording.
  Future<({String subject, String body})> generateEmailWithAI(
      {required String emailType, required String title, required String description}) async {
    Object? result;
    try {
      try {
        final res = await _dio.post<dynamic>('/email-campaigns/generate-email-ai', data: {
          'generationType': 'template_email',
          'emailType': emailType,
          'title': title.trim(),
          'prompt': description.trim(),
        });
        result = res.data;
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        if (e.response == null) throw ApiException('Could not reach the server. Check your connection and try again.'.tr);
        if (status == 408 || status == 504) {
          throw ApiException('Generation timed out. The AI is busy — please try again in a moment.'.tr);
        }
        if (status == 429) throw ApiException('Too many requests. Please wait a moment before trying again.'.tr);
        final body = e.response?.data;
        final raw = '${_or([_get(body, 'message'), _get(body, 'error')]) ?? ''}';
        if (status == 403 || isQuotaMessage(raw)) {
          throw ApiException('You have run out of token. Please upgrade your plan to continue.'.tr);
        }
        throw ApiException(raw.isNotEmpty ? raw : 'Email generation failed. Please try again.'.tr, statusCode: status);
      }
      final text = result;
      if (text is String && text.isNotEmpty) {
        try {
          result = jsonDecode(text);
        } catch (_) {
          throw ApiException('The server returned an unexpected response. Please try again.'.tr);
        }
      }
      final body = _or([
        _get(result, 'generated'),
        _get(result, 'body'),
        _get(_get(result, 'data'), 'body'),
        _get(result, 'email_body'),
      ]);
      if (body == null) {
        throw ApiException('The AI returned an empty email. Please try again or rephrase your description.'.tr);
      }
      var subject = '';
      try {
        final res = await _dio.post<dynamic>('/email-campaigns/generate-subject-ai', data: {'content': '$body'});
        final s = _or([
          _get(res.data, 'subject'),
          _get(_get(res.data, 'data'), 'subject'),
          _get(res.data, 'generated'),
          _get(res.data, 'message'),
        ]);
        subject = s == null ? '' : '$s';
      } catch (_) {
        // Non-fatal: the body still comes back.
      }
      return (subject: subject, body: '$body');
    } on ApiException catch (e) {
      final raw = e.message;
      if (isQuotaMessage(raw)) {
        throw ApiException('You have used up your token. Please upgrade your plan to continue.'.tr);
      }
      if (raw.contains('timeout') || raw.contains('timed out')) {
        throw ApiException('Generation timed out. The AI is busy — please try again in a moment.'.tr);
      }
      rethrow;
    }
  }

  // ── Templates ──────────────────────────────────────────────────────────────

  Future<String> _text(String path, {Map<String, dynamic>? query}) async {
    final res = await _dio.get<String>(path, queryParameters: query, options: Options(responseType: ResponseType.plain));
    return res.data ?? '';
  }

  /// fetchEmailCampaignTemplates: every selected partial (all when [types]
  /// is empty) fetched in parallel; a partial that fails is skipped. [search]
  /// filters by name or type, client-side.
  Future<List<EmailTemplate>> fetchEmailCampaignTemplates({List<String> types = const [], String search = ''}) async {
    final partials = types.isEmpty ? emailTemplatePartials : emailTemplatePartials.where((p) => types.contains(p.$2));
    final results = await Future.wait(partials.map((p) async {
      try {
        return (p, await _text('/partials-email-marketing/${p.$1}'));
      } catch (_) {
        return (p, null);
      }
    }));
    final term = search.toLowerCase().trim();
    return [
      for (final (p, text) in results)
        if (text != null)
          for (final t in parseEmailTemplatesHtml(unwrapHtml(text), p.$1, p.$2))
            if (term.isEmpty || t.name.toLowerCase().contains(term) || t.type.toLowerCase().contains(term)) t,
    ];
  }

  /// GET /partials-email-marketing/{partial}/section?section={section} — the full HTML.
  Future<String> fetchEmailTemplateSingle(String partial, String section) async {
    try {
      return unwrapHtml(await _text('/partials-email-marketing/$partial/section', query: {'section': section}));
    } on DioException catch (e) {
      throw ApiException('HTTP {status}: Failed to fetch template'.trf({'status': e.response?.statusCode ?? 0}),
          statusCode: e.response?.statusCode);
    }
  }

  /// POST /email-campaigns/create-from-template `{ email_html }`. Resolves to
  /// the new campaign's slug (`(campaign || data || result).slug`).
  Future<String> createEmailCampaignFromTemplate(String html) async {
    if (html.trim().isEmpty) throw ApiException('Email HTML is required'.tr);
    final result = await _client.post('/email-campaigns/create-from-template',
        body: {'email_html': html}, fallback: 'Failed to create campaign from template'.tr);
    final data = _or([_get(result, 'campaign'), _get(result, 'data'), result]);
    final slug = _get(data, 'slug');
    if (!jsTruthy(slug)) throw ApiException('No slug returned from campaign creation'.tr);
    return '$slug';
  }

  // ── Email editor ───────────────────────────────────────────────────────────

  /// makeApiRequest's rule: a 2xx that says `success: false` is a failure.
  static dynamic _checked(dynamic result) {
    if (result is Map && result['success'] == false) {
      final m = _or([result['error'], result['message']]);
      throw ApiException(m == null ? 'The server rejected the request.'.tr : '$m');
    }
    return result;
  }

  /// GET /email-campaigns/get-campaign/{slug}: the design plus the sender
  /// accounts (`usermailaccounts`) and `lists` for the send form.
  Future<EditorCampaign> loadEditorCampaign(String slug) async {
    final result = _checked(await _call(() => _dio.get('/email-campaigns/get-campaign/$slug'), 'Failed to load campaign'.tr));
    final campaign = _get(result, 'campaign');
    return EditorCampaign(
      campaign: campaign is Map ? Map<String, dynamic>.from(campaign) : <String, dynamic>{},
      mailAccounts: _rows(_get(result, 'usermailaccounts')),
      lists: _rows(_get(result, 'lists')),
    );
  }

  /// Save as Draft: POST /email-campaigns/update-template (multipart `slug`, `body`).
  Future<String> saveTemplateDraft(String slug, String body) async {
    final result = _checked(await _call(
        () => _dio.post('/email-campaigns/update-template', data: FormData.fromMap({'slug': slug, 'body': body})),
        'Something went wrong'.tr));
    return _message(result, 'Draft saved successfully'.tr);
  }

  /// Send Test Email: POST /email-campaign/send-test-email-to-user (multipart `body`).
  Future<String> sendTestEmail(String body) async {
    final result = _checked(await _call(
        () => _dio.post('/email-campaign/send-test-email-to-user', data: FormData.fromMap({'body': body})),
        'Something went wrong'.tr));
    return _message(result, 'Test email sent successfully'.tr);
  }

  /// Send / Schedule: POST /email-campaigns/update-send-template (multipart).
  Future<String> sendCampaign(SendCampaignForm form) async {
    final result = _checked(await _call(
        () => _dio.post('/email-campaigns/update-send-template', data: FormData.fromMap(form.toFields())),
        'Something went wrong'.tr));
    return _message(result, 'Email sent successfully'.tr);
  }

  /// POST /email-campaigns/generate-subject-ai `{ content }`. Throws when no
  /// subject comes back: an empty answer is a failure, never a placeholder.
  Future<String> generateSubject(String content) async {
    final result = _checked(await _call(() => _dio.post('/email-campaigns/generate-subject-ai', data: {'content': content}),
        'Could not generate subject.'.tr));
    final subject = _get(result, 'subject');
    if (!jsTruthy(subject)) {
      final m = _or([_get(result, 'error'), _get(result, 'message')]);
      throw ApiException(editorErrorText(m == null ? null : '$m', 'The server returned no subject. Please try again.'.tr));
    }
    return '$subject';
  }
}

final emailPagesApiProvider = Provider<EmailPagesApi>((ref) => EmailPagesApi(ref.watch(apiClientProvider)));

// ── Browser hand-offs ────────────────────────────────────────────────────────

/// What leaves the app for the browser: the visual email editor and exact
/// HTML previews. Behind a provider so tests can record instead of launching.
class EmailBrowser {
  EmailBrowser(this._session);

  final SessionStore _session;

  /// The URL the web page's iframe loads:
  /// `/email-editor/index.html?slug=…&type=…&token=…`. The editor reads the API
  /// token from its query string, exactly as it does inside the web app.
  Uri visualEditorUri(String slug, {String type = ''}) => Uri.parse('${AppConfig.webAppUrl}/email-editor/index.html').replace(
        queryParameters: {'slug': slug, 'type': type, 'token': _session.token ?? ''},
      );

  Future<bool> openVisualEditor(String slug, {String type = ''}) =>
      launchUrl(visualEditorUri(slug, type: type), mode: LaunchMode.externalApplication);

  /// Writes [html] to a temp file and opens it in the default browser: the
  /// exact rendering the web's iframes give.
  Future<bool> openHtml(String html, {String name = 'email-preview'}) async {
    final dir = await Directory.systemTemp.createTemp('woxelo_email_');
    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-');
    final file = File('${dir.path}${Platform.pathSeparator}$safe.html');
    final doc = RegExp(r'<html[\s>]', caseSensitive: false).hasMatch(html)
        ? html
        : '<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">'
            '<style>*{box-sizing:border-box}body{margin:0;padding:0}</style></head><body>$html</body></html>';
    await file.writeAsString(doc);
    return launchUrl(Uri.file(file.path), mode: LaunchMode.externalApplication);
  }
}

final emailBrowserProvider = Provider<EmailBrowser>((ref) => EmailBrowser(ref.watch(sessionStoreProvider)));

/// `router.push(path)`: in-app when the screen is native, else the web.
/// A provider so tests can record where a page sends the user.
final emailLinkProvider = Provider<Future<void> Function(BuildContext context, String path)>((ref) => AppLinks.open);

/// The editor text (blog_rich_text's Markdown-style marks) for HTML the web
/// pasted into Quill: a saved campaign body or an AI-generated email. Whole
/// HTML documents lose their head/styles and their table layout becomes
/// paragraphs, as Quill flattens them too.
String htmlToEditorText(String html) {
  if (html.trim().isEmpty) return '';
  final cleaned = html
      .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '')
      .replaceAll(RegExp(r'<!DOCTYPE[^>]*>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<(script|style|head|title)\b[^>]*>[\s\S]*?</\1\s*>', caseSensitive: false), '')
      .replaceAllMapped(RegExp(r'<(/?)(table|tbody|thead|tfoot|tr|td|th|center|section|header|footer|body|html)\b[^>]*>',
          caseSensitive: false), (m) => '<${m[1]}div>');
  return htmlToMarkdown(cleaned);
}

/// handleSubmit's `stripHtml(body)` (the text content), keeping a line
/// break between paragraphs where `textContent` runs them together.
String editorTextToPlain(String editorText) {
  final html = markdownToHtml(editorText)
      .replaceAll(RegExp(r'</(p|h[1-6]|blockquote|pre|ul|ol)>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'</li>|<br\s*/?>', caseSensitive: false), '\n');
  return decodeHtmlEntities(html.replaceAll(RegExp(r'<[^>]*>'), ''))
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// The `<input type="file" accept=".csv">` click.
Future<CsvFile?> pickCsvFile() async {
  final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['csv']);
  if (file == null) return null;
  return CsvFile(name: file.name, bytes: await file.readAsBytes());
}

final csvPickerProvider = Provider<Future<CsvFile?> Function()>((ref) => pickCsvFile);
