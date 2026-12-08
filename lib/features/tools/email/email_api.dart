import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../shell/data/shell_data.dart';
import '../../../core/i18n/i18n.dart';

/// The Email Marketing calls the web pages make through useAuth()
/// (AuthContext.js): fetchMailAccounts, createMailAccount, updateMailAccount,
/// deleteMailAccount, fetchContactLists, createContactList, updateContactList,
/// deleteContactList, fetchEmailCampaigns, deleteEmailCampaign,
/// deleteEmailCampaignsBulk — plus CreateCampaignModal's direct
/// `api.post('/email-campaigns/create-from-template')`. Same methods, paths,
/// bodies and response unwrapping.

/// A record exactly as the API sent it; the pages read raw keys like the web.
typedef EmailRow = Map<String, dynamic>;

/// JS truthiness for the `a || b` chains the web uses (an empty array is truthy).
bool jsTruthy(Object? v) => v != null && v != false && v != 0 && v != '' && !(v is double && v.isNaN);

Object? _or(List<Object?> values) => values.firstWhere(jsTruthy, orElse: () => null);

List<EmailRow> _rows(Object? list) =>
    list is List ? list.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];

Object? _get(Object? map, String key) => map is Map ? map[key] : null;

/// `result.message || fallback`.
String _message(Object? result, String fallback) {
  final m = _get(result, 'message');
  return jsTruthy(m) ? '$m' : fallback;
}

/// The `{ current_page, last_page, total, ... }` object every fetch returns.
class EmailPagination {
  const EmailPagination({this.currentPage = 1, this.lastPage = 1, this.total = 0, this.perPage = 15});

  final int currentPage;
  final int lastPage;
  final int total;
  final int perPage;

  static int _int(Object? v, int fallback) {
    if (!jsTruthy(v)) return fallback;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? fallback;
  }

  /// `result.data?.x || result.meta?.x || fallback`.
  factory EmailPagination.from(Object? result, int count) {
    final data = _get(result, 'data');
    final meta = _get(result, 'meta');
    int pick(String key, int fallback) => _int(_or([_get(data, key), _get(meta, key)]), fallback);
    return EmailPagination(
      currentPage: pick('current_page', 1),
      lastPage: pick('last_page', 1),
      total: pick('total', count),
      perPage: pick('per_page', 15),
    );
  }
}

class CampaignsPage {
  const CampaignsPage({required this.campaigns, required this.pagination});

  final List<EmailRow> campaigns;
  final EmailPagination pagination;

  CampaignsPage copyWith({List<EmailRow>? campaigns}) =>
      CampaignsPage(campaigns: campaigns ?? this.campaigns, pagination: pagination);
}

/// The mail account form as CreateMailAccountModal keeps it.
class MailAccountForm {
  const MailAccountForm({
    required this.host,
    required this.username,
    required this.password,
    required this.port,
    required this.encryptionType,
    required this.senderEmail,
    required this.senderName,
    required this.status,
  });

  final String host;
  final String username;
  final String password;
  final String port;
  final String encryptionType;
  final String senderEmail;
  final String senderName;
  final String status;

  /// The payload both createMailAccount and updateMailAccount build — every
  /// field is defined, so update sends them all too (password included, even
  /// when left blank).
  Map<String, Object?> toPayload() => {
        'host': host.trim(),
        'username': username.trim(),
        'password': password,
        'port': port.trim(),
        'encryption_type': encryptionType.isEmpty ? 'tls' : encryptionType,
        'senderemail': senderEmail.trim(),
        'sendername': senderName.trim(),
        'status': status.isEmpty ? 'active' : status,
      };
}

class EmailApi {
  EmailApi(this._client);

  final ApiClient _client;

  static Map<String, String> _query(int page, Map<String, String> filters) => {
        'page': '$page',
        'per_page': '15',
        if ((filters['search'] ?? '').isNotEmpty) 'search': filters['search']!,
        if ((filters['status'] ?? '').isNotEmpty) 'status': filters['status']!,
      };

  /// The web's `if (!id) throw new Error(...)` guard.
  static void _requireId(Object? id, String message) {
    if (!jsTruthy(id)) throw ApiException(message);
  }

  // ── Mail accounts ──────────────────────────────────────────────────────────

  /// GET /mail-accounts?page=1&per_page=15 — `mailaccounts || mail_accounts || data.data || data`.
  Future<List<EmailRow>> fetchMailAccounts({int page = 1, Map<String, String> filters = const {}}) async {
    final result = await _client.get('/mail-accounts',
        query: _query(page, filters), fallback: 'Failed to fetch mail accounts'.tr);
    final data = _get(result, 'data');
    return _rows(_or([_get(result, 'mailaccounts'), _get(result, 'mail_accounts'), _get(data, 'data'), data]));
  }

  /// POST /mail-accounts. Resolves to the success message.
  Future<String> createMailAccount(MailAccountForm form) async {
    final result =
        await _client.post('/mail-accounts', body: form.toPayload(), fallback: 'Failed to create mail account'.tr);
    return _message(result, 'Mail account created successfully'.tr);
  }

  /// PUT /mail-accounts/{id}.
  Future<String> updateMailAccount(Object? id, MailAccountForm form) async {
    _requireId(id, 'Mail account ID is required'.tr);
    final result =
        await _client.put('/mail-accounts/$id', body: form.toPayload(), fallback: 'Failed to update mail account'.tr);
    return _message(result, 'Mail account updated successfully'.tr);
  }

  /// DELETE /mail-accounts/{id}.
  Future<String> deleteMailAccount(Object? id) async {
    _requireId(id, 'Mail account ID is required'.tr);
    final result = await _client.delete('/mail-accounts/$id', fallback: 'Failed to delete mail account'.tr);
    return _message(result, 'Mail account deleted successfully'.tr);
  }

  // ── Contact (subscriber) lists ─────────────────────────────────────────────

  /// GET /lists?page=1&per_page=15 — `subscriberlists || subscriber_lists || lists || data.data || data`.
  Future<List<EmailRow>> fetchContactLists({int page = 1, Map<String, String> filters = const {}}) async {
    final result =
        await _client.get('/lists', query: _query(page, filters), fallback: 'Failed to fetch subscriber lists'.tr);
    final data = _get(result, 'data');
    return _rows(_or([
      _get(result, 'subscriberlists'),
      _get(result, 'subscriber_lists'),
      _get(result, 'lists'),
      _get(data, 'data'),
      data,
    ]));
  }

  /// POST /lists — `{ name, description: trim || '', status: status || 'active' }`.
  Future<String> createContactList({required String name, required String description, required String status}) async {
    final result = await _client.post('/lists',
        body: {'name': name.trim(), 'description': description.trim(), 'status': status.isEmpty ? 'active' : status},
        fallback: 'Failed to create  list'.tr);
    return _message(result, ' list created successfully'.tr);
  }

  /// PUT /lists/{id}.
  Future<String> updateContactList(Object? id,
      {required String name, required String description, required String status}) async {
    _requireId(id, 'List ID is required'.tr);
    final result = await _client.put('/lists/$id',
        body: {'name': name.trim(), 'description': description.trim(), 'status': status},
        fallback: 'Failed to update subscriber list'.tr);
    return _message(result, 'Subscriber list updated successfully'.tr);
  }

  /// DELETE /lists/{id}.
  Future<String> deleteContactList(Object? id) async {
    _requireId(id, 'List ID is required'.tr);
    final result = await _client.delete('/lists/$id', fallback: 'Failed to delete subscriber list'.tr);
    return _message(result, 'Subscriber list deleted successfully'.tr);
  }

  // ── Email campaigns ────────────────────────────────────────────────────────

  /// GET /email-campaigns?page=1&per_page=15 —
  /// `emailcampaigns || email_campaigns || campaigns || data.data || data`.
  Future<CampaignsPage> fetchEmailCampaigns({int page = 1, Map<String, String> filters = const {}}) async {
    final result = await _client.get('/email-campaigns',
        query: _query(page, filters), fallback: 'Failed to fetch email campaigns'.tr);
    final data = _get(result, 'data');
    final raw = _or([
      _get(result, 'emailcampaigns'),
      _get(result, 'email_campaigns'),
      _get(result, 'campaigns'),
      _get(data, 'data'),
      data,
    ]);
    final campaigns = _rows(raw);
    return CampaignsPage(campaigns: campaigns, pagination: EmailPagination.from(result, raw is List ? raw.length : 0));
  }

  /// DELETE /email-campaigns/delete-email-campaign/{id}. A 200 that says
  /// `success: false` is still a failure.
  Future<String> deleteEmailCampaign(Object? id) async {
    _requireId(id, 'Campaign ID is required'.tr);
    final result =
        await _client.delete('/email-campaigns/delete-email-campaign/$id', fallback: 'Failed to delete campaign'.tr);
    if (_get(result, 'success') == false) {
      final m = _or([_get(result, 'message'), _get(result, 'error')]);
      throw ApiException(m == null ? 'Failed to delete campaign'.tr : '$m');
    }
    return _message(result, 'Campaign deleted successfully'.tr);
  }

  /// DELETE /email-campaigns/delete-selected with `{ ids }`.
  Future<String> deleteEmailCampaignsBulk(List<Object> ids) async {
    if (ids.isEmpty) throw ApiException('No campaign IDs provided'.tr);
    final result = await _client.delete('/email-campaigns/delete-selected',
        body: {'ids': ids}, fallback: 'Failed to delete campaigns'.tr);
    return _message(result, 'Campaigns deleted successfully'.tr);
  }

  /// CreateCampaignModal "From scratch": POST /email-campaigns/create-from-template.
  /// Resolves to the new campaign's slug (`campaign.slug ?? data.slug ?? slug`).
  Future<String> createCampaignFromScratch() async {
    final result = await _client.post('/email-campaigns/create-from-template',
        body: {'email_html': '<div class="weviy-email-marketing-template"> </div>'},
        fallback: 'Failed to create campaign. Please try again.'.tr);
    final slug = _get(_get(result, 'campaign'), 'slug') ?? _get(_get(result, 'data'), 'slug') ?? _get(result, 'slug');
    if (!jsTruthy(slug)) throw ApiException('No campaign slug returned from server.'.tr);
    return '$slug';
  }
}

final emailApiProvider = Provider<EmailApi>((ref) => EmailApi(ref.watch(apiClientProvider)));

// ── Lists ────────────────────────────────────────────────────────────────────

bool sameId(Object? a, Object? b) => '$a' == '$b';

class MailAccountsController extends AsyncNotifier<List<EmailRow>> {
  @override
  Future<List<EmailRow>> build() {
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    return ref.read(emailApiProvider).fetchMailAccounts();
  }

  /// loadAccounts(): back to the skeleton, then the server's list.
  void reload() => ref.invalidateSelf();

  void removed(Object? id) =>
      state = AsyncData((state.value ?? const []).where((a) => !sameId(a['id'], id)).toList());
}

final mailAccountsProvider =
    AsyncNotifierProvider<MailAccountsController, List<EmailRow>>(MailAccountsController.new);

class ContactListsController extends AsyncNotifier<List<EmailRow>> {
  @override
  Future<List<EmailRow>> build() {
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    return ref.read(emailApiProvider).fetchContactLists();
  }

  void reload() => ref.invalidateSelf();

  void removed(Object? id) =>
      state = AsyncData((state.value ?? const []).where((l) => !sameId(l['id'], id)).toList());
}

final contactListsProvider =
    AsyncNotifierProvider<ContactListsController, List<EmailRow>>(ContactListsController.new);

class EmailCampaignsController extends AsyncNotifier<CampaignsPage> {
  @override
  Future<CampaignsPage> build() {
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    return ref.read(emailApiProvider).fetchEmailCampaigns();
  }

  void reload() => ref.invalidateSelf();

  void removed(Iterable<Object?> ids) {
    final current = state.value;
    if (current == null) return;
    final drop = ids.map((i) => '$i').toSet();
    state = AsyncData(
        current.copyWith(campaigns: current.campaigns.where((c) => !drop.contains('${c['id']}')).toList()));
  }
}

final emailCampaignsProvider =
    AsyncNotifierProvider<EmailCampaignsController, CampaignsPage>(EmailCampaignsController.new);
