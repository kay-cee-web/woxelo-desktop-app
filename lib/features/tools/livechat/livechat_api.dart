import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/config/app_config.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';

/// Every call the (LiveChatFeature) pages make through `@/lib/axios`, with
/// the same method, path and body. The web reads `error.response.data` itself
/// (and treats a 200 `{ status: false }` as data, not an error), so these go
/// through [ApiClient.dio] directly and failures surface as [LcHttpError]
/// carrying the raw body for the screens to unwrap exactly as the pages do.

/// An axios-style failure: HTTP status, the decoded response body and the
/// transport message (`err.message`).
class LcHttpError implements Exception {
  const LcHttpError({this.status, this.body, required this.message});

  final int? status;
  final Object? body;
  final String message;

  Map<String, dynamic> get data => body is Map ? Map<String, dynamic>.from(body! as Map) : const {};

  /// `err.response?.data?.<key>` when it is a non-empty string (JS `||`).
  String? str(String key) => lcStr(data[key]);

  /// `err.response?.data?.errors` when it is an object.
  Map<String, dynamic>? get errors {
    final e = data['errors'];
    return e is Map ? Map<String, dynamic>.from(e) : null;
  }

  factory LcHttpError.fromDio(DioException e) => LcHttpError(
        status: e.response?.statusCode,
        body: e.response?.data,
        message: e.response != null
            ? 'Request failed with status code ${e.response!.statusCode}'
            : (e.message ?? 'Network Error'),
      );

  @override
  String toString() => message;
}

/// A JS-truthy string: non-empty, else null.
String? lcStr(Object? v) {
  if (v == null || v == false) return null;
  final s = '$v';
  return s.isEmpty ? null : s;
}

/// `Number(x ?? 0)` for the count fields.
num lcNum(Object? v) {
  if (v == null) return 0;
  if (v is num) return v;
  return num.tryParse('$v'.trim()) ?? double.nan;
}

/// `new Date(x).toLocaleDateString('en-US', { year, month: 'long', day })`.
String lcLongDate(Object? createdAt) {
  final parsed = createdAt == null ? null : DateTime.tryParse('$createdAt');
  return parsed == null ? 'Invalid Date'.tr : DateFormat('MMMM d, y').format(parsed.toLocal());
}

// ── Widgets (livechat/page.jsx fetchAllLiveChats) ───────────────────────────

class LiveChatWidget {
  const LiveChatWidget({
    required this.id,
    required this.name,
    required this.email,
    required this.url,
    required this.apiKey,
    required this.status,
    required this.dateCreated,
  });

  final Object? id;
  final String? name;
  final String? email;
  final String? url;
  final String? apiKey;

  /// `item.status == 1 ? 'Active' : 'Inactive'`.
  final String status;
  final String dateCreated;

  String get idKey => '$id';

  /// The row fields the page filters and sorts on, by column key.
  String? field(String key) => switch (key) {
        'name' => name,
        'email' => email,
        'url' => url,
        'status' => status,
        'dateCreated' => dateCreated,
        _ => null,
      };

  factory LiveChatWidget.fromJson(Map<String, dynamic> item) {
    final s = item['status'];
    // Loose `== 1`: 1, '1', true all match.
    final active = s == 1 || s == true || '$s'.trim() == '1';
    return LiveChatWidget(
      id: item['id'],
      name: item['name'] == null ? null : '${item['name']}',
      email: item['email'] == null ? null : '${item['email']}',
      url: item['website_url'] == null ? null : '${item['website_url']}',
      apiKey: item['api_key'] == null ? null : '${item['api_key']}',
      status: active ? 'Active' : 'Inactive',
      dateCreated: lcLongDate(item['created_at']),
    );
  }
}

class LiveChatList {
  const LiveChatList({required this.widgets, required this.websites});

  final List<LiveChatWidget> widgets;

  /// `response.data.websites` — handed to the modal, which never uses it.
  final List<Object?> websites;
}

// ── Help Vault (help-vault/[id]/page.jsx) ────────────────────────────────────

class HelpFaq {
  const HelpFaq({required this.id, required this.title, required this.description, required this.category, this.orderId});

  final Object? id;
  final String title;
  final String description;

  /// '' when none.
  final String category;
  final Object? orderId;

  /// `faq.order_id ?? 0` for the sorts.
  num get orderNum => orderId == null ? 0 : lcNum(orderId);

  factory HelpFaq.fromJson(Map<String, dynamic> j) => HelpFaq(
        id: j['id'],
        title: j['title'] == null ? '' : '${j['title']}',
        description: j['description'] == null ? '' : '${j['description']}',
        category: lcStr(j['category']) ?? '',
        orderId: j['order_id'],
      );
}

// ── Messages (messages/[id]/page.jsx) ────────────────────────────────────────

enum LcMsgStatus { sending, sent, read, failed }

/// One message, as the API sends it plus the page's local `_status`,
/// `_deleted`, `_edited`, `_editing` and `_errorText` flags.
class LcMessage {
  const LcMessage({
    required this.id,
    this.message,
    this.file,
    this.sender,
    this.isRead,
    this.createdAt,
    this.sessionName,
    this.visitorId,
    this.localStatus,
    this.errorText,
    this.deleted = false,
    this.edited = false,
    this.editing = false,
    this.localFiles = const [],
  });

  final Object id;
  final String? message;

  /// `file`: a JSON-encoded array string, an array, a single URL, or absent.
  final Object? file;
  final String? sender;
  final Object? isRead;
  final String? createdAt;
  final String? sessionName;
  final String? visitorId;

  final LcMsgStatus? localStatus;
  final String? errorText;
  final bool deleted;
  final bool edited;
  final bool editing;

  /// Paths of files attached to an optimistic message (the web's blob URLs).
  final List<String> localFiles;

  String get idKey => '$id';
  bool get isOwn => sender == 'user';

  /// getMsgStatus.
  LcMsgStatus get status => localStatus ?? (isRead == 1 ? LcMsgStatus.read : LcMsgStatus.sent);

  DateTime? get created => createdAt == null ? null : DateTime.tryParse(createdAt!)?.toLocal();

  factory LcMessage.fromJson(Map<String, dynamic> j) => LcMessage(
        id: j['id'] ?? '',
        message: j['message'] == null ? null : '${j['message']}',
        file: j['file'],
        sender: j['sender'] == null ? null : '${j['sender']}',
        isRead: j['is_read'],
        createdAt: j['created_at'] == null ? null : '${j['created_at']}',
        sessionName: lcStr(j['session_name']),
        visitorId: lcStr(j['visitor_id']),
      );

  static const _keep = Object();

  LcMessage copyWith({
    Object? message = _keep,
    Object? localStatus = _keep,
    Object? errorText = _keep,
    bool? deleted,
    bool? edited,
    bool? editing,
  }) =>
      LcMessage(
        id: id,
        message: identical(message, _keep) ? this.message : message as String?,
        file: file,
        sender: sender,
        isRead: isRead,
        createdAt: createdAt,
        sessionName: sessionName,
        visitorId: visitorId,
        localStatus: identical(localStatus, _keep) ? this.localStatus : localStatus as LcMsgStatus?,
        errorText: identical(errorText, _keep) ? this.errorText : errorText as String?,
        deleted: deleted ?? this.deleted,
        edited: edited ?? this.edited,
        editing: editing ?? this.editing,
        localFiles: localFiles,
      );
}

/// A conversation from `/user-livechat/sessions/{id}`.
class LcSession {
  const LcSession(this.raw);

  final Map<String, dynamic> raw;

  Object? get id => raw['id'];
  String get idKey => '${raw['id']}';

  Map<String, dynamic>? get lastMessage {
    final lm = raw['last_message'];
    return lm is Map ? Map<String, dynamic>.from(lm) : null;
  }

  /// `session.status === 0`.
  bool get isClosed => raw['status'] == 0;

  String? get flag => lcStr(raw['flag']);
  String? get country => lcStr(raw['country']);
  String? get websiteUrl => lcStr(raw['website_url']);
  String? get visitorId => lcStr(raw['visitor_id']);
  String? get createdAt => lcStr(raw['created_at']);

  /// getSessionRef.
  String get sessionRef => lcStr(lastMessage?['session_ref']) ?? lcStr(raw['session_ref']) ?? '';

  /// getDisplayName.
  String get displayName =>
      lcStr(lastMessage?['session_name']) ?? visitorId ?? lcStr(lastMessage?['visitor_id']) ?? 'Anonymous Visitor'.tr;

  String get avatarLetter => displayName.substring(0, 1).toUpperCase();

  /// isUnread: last message from the visitor and `is_read === 0`.
  bool get isUnread => lastMessage?['sender'] == 'visitor' && lastMessage?['is_read'] == 0;
}

// ── API ──────────────────────────────────────────────────────────────────────

List<Map<String, dynamic>> _maps(Object? list) =>
    list is List ? list.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];

class LiveChatApi {
  LiveChatApi(this._client);

  final ApiClient _client;

  Dio get _dio => _client.dio;

  Future<dynamic> _run(Future<Response<dynamic>> Function() call) async {
    try {
      return (await call()).data;
    } on DioException catch (e) {
      throw LcHttpError.fromDio(e);
    }
  }

  Map<String, dynamic> _map(Object? data) => data is Map ? Map<String, dynamic>.from(data) : const {};

  /// GET /live-chats — `response.data.livechats` and `.websites`.
  Future<LiveChatList> fetchLiveChats() async {
    final data = _map(await _run(() => _dio.get('/live-chats')));
    final list = data['livechats'];
    if (list is! List) throw const LcHttpError(message: "Cannot read properties of undefined (reading 'map')");
    final websites = data['websites'];
    return LiveChatList(
      widgets: _maps(list).map(LiveChatWidget.fromJson).toList(),
      websites: websites is List ? List<Object?>.from(websites) : const [],
    );
  }

  /// GET /user-livechat/messages/count?limit=1 (or `?livechat_id=<id>&limit=1`).
  /// Returns the raw body; callers check `status === false` themselves.
  Future<Map<String, dynamic>> messageCount({Object? livechatId}) async {
    final path = livechatId == null
        ? '/user-livechat/messages/count?limit=1'
        : '/user-livechat/messages/count?livechat_id=$livechatId&limit=1';
    return _map(await _run(() => _dio.get(path)));
  }

  /// DELETE /live-chats/{id}.
  Future<void> deleteLiveChat(Object? id) => _run(() => _dio.delete('/live-chats/$id'));

  /// POST /live-chats `{ website, name, email, status }`.
  Future<void> createLiveChat(Map<String, Object?> payload) => _run(() => _dio.post('/live-chats', data: payload));

  /// PUT /live-chats/{id} — the modal's fields or the settings page's
  /// `{ data_settings }`.
  Future<void> updateLiveChat(Object? id, Map<String, Object?> payload) =>
      _run(() => _dio.put('/live-chats/$id', data: payload));

  /// GET /live-chats/{id} — `response.data.data`.
  Future<Map<String, dynamic>?> fetchLiveChat(Object? id) async {
    final widget = _map(await _run(() => _dio.get('/live-chats/$id')))['data'];
    return widget is Map ? Map<String, dynamic>.from(widget) : null;
  }

  /// POST /live-chats/send-instructions `{ email, installation_code }`.
  Future<void> sendInstructions({required String email, required String installationCode}) =>
      _run(() => _dio.post('/live-chats/send-instructions', data: {'email': email, 'installation_code': installationCode}));

  /// GET /help-collections/{livechatId} — `res.data.data ?? []`.
  Future<List<HelpFaq>> fetchHelpCollections(Object? livechatId) async {
    final data = _map(await _run(() => _dio.get('/help-collections/$livechatId')))['data'];
    return _maps(data).map(HelpFaq.fromJson).toList();
  }

  /// POST /help-collections/{livechatId} `{ title, description, category, order }`.
  Future<void> createHelpCollection(Object? livechatId, Map<String, Object?> body) =>
      _run(() => _dio.post('/help-collections/$livechatId', data: body));

  /// PUT /help-collections/{faqId} `{ title, description, category }`.
  Future<void> updateHelpCollection(Object? faqId, Map<String, Object?> body) =>
      _run(() => _dio.put('/help-collections/$faqId', data: body));

  /// DELETE /help-collections/{faqId}.
  Future<void> deleteHelpCollection(Object? faqId) => _run(() => _dio.delete('/help-collections/$faqId'));

  /// POST /help-collections/swap-order `{ livechat_id, from_order_id, to_order_id }`.
  Future<void> swapHelpOrder({required Object? livechatId, required Object? fromOrderId, required Object? toOrderId}) =>
      _run(() => _dio.post('/help-collections/swap-order',
          data: {'livechat_id': livechatId, 'from_order_id': fromOrderId, 'to_order_id': toOrderId}));

  /// GET /user-livechat/sessions/{id} — `r.data.data` when it is an array.
  Future<List<LcSession>> fetchSessions(Object? livechatId) async {
    final data = _map(await _run(() => _dio.get('/user-livechat/sessions/$livechatId')))['data'];
    return data is List ? _maps(data).map(LcSession.new).toList() : const [];
  }

  /// GET /user-livechat/messages/{id}/{sessionRef} — an array, or a single
  /// object wrapped in one.
  Future<List<LcMessage>> fetchMessages(Object? livechatId, String sessionRef) async {
    final raw = _map(await _run(() => _dio.get('/user-livechat/messages/$livechatId/$sessionRef')))['data'];
    final list = raw is List ? raw : (raw is Map ? [raw] : const []);
    return _maps(list).map(LcMessage.fromJson).toList();
  }

  /// POST /user-livechat/store-message (multipart/form-data).
  Future<void> storeMessage(Map<String, String> fields, List<String> filePaths) async {
    final form = FormData();
    fields.forEach((k, v) => form.fields.add(MapEntry(k, v)));
    for (final path in filePaths) {
      form.files.add(MapEntry('files[]', await MultipartFile.fromFile(path, filename: path.split(RegExp(r'[\\/]')).last)));
    }
    await _run(() => _dio.post('/user-livechat/store-message', data: form));
  }

  /// PATCH /livechat/message/{mid} `{ content, session_ref, livechat_id }`.
  Future<void> editMessage(Object mid, Map<String, Object?> body) =>
      _run(() => _dio.patch('/livechat/message/$mid', data: body));

  /// DELETE /livechat/message/{mid} with `{ session_ref, livechat_id }` as the body.
  Future<void> deleteMessage(Object mid, Map<String, Object?> body) =>
      _run(() => _dio.delete('/livechat/message/$mid', data: body));

  /// POST /user-livechat/close-session `{ session_ref, livechat_id }`.
  Future<void> closeSession(Map<String, Object?> body) =>
      _run(() => _dio.post('/user-livechat/close-session', data: body));

  /// AiReplyPanel: `fetch('/api/ai-reply')` — a Next.js route on the web
  /// app's own host (no auth header). Throws `API error <status>` like the page.
  Future<String> aiReply(String transcript) async {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 60),
      validateStatus: (_) => true,
    ));
    final Response<dynamic> res;
    try {
      res = await dio.post('${AppConfig.webAppUrl}/api/ai-reply',
          data: {'transcript': transcript}, options: Options(headers: {'Content-Type': 'application/json'}));
    } on DioException catch (e) {
      throw LcHttpError(message: e.message ?? 'Failed to fetch');
    }
    final code = res.statusCode ?? 0;
    if (code < 200 || code >= 300) throw LcHttpError(status: code, message: 'API error $code');
    final data = res.data;
    if (data is! Map) throw const LcHttpError(message: 'Unexpected token < in JSON');
    return lcStr(data['reply']) ?? lcStr(data['content']) ?? '';
  }
}

final liveChatApiProvider = Provider<LiveChatApi>((ref) => LiveChatApi(ref.watch(apiClientProvider)));
