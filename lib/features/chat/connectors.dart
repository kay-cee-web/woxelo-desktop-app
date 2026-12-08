import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

/// The connector plumbing shared by the chat (connect links, channel chips)
/// and the Autopilot settings panels (App Connections, Communication
/// Channels):
///
///  - sidebar-settings/app-connections/connectionCatalog.js  ([connections])
///  - sidebar-settings/communication-channels/channelCatalog.js  ([channels])
///  - sidebar-settings/app-connections/connectorsApi.js — connect
///    ([ConnectorsApi.connectUrl]), status ([ConnectorsApi.connectStatus],
///    [fetchConnectedIds]) and disconnect ([ConnectorsApi.disconnect])
///  - sidebar-settings/communication-channels/whatsappConnect.js
///    ([ConnectorsApi.whatsappPairing])
///
///   POST|GET /connectors/{app}/connect     { autopilot_id, service? }
///   GET      /connectors/{app}/status?autopilot_id={id}
///   POST|GET /connectors/{app}/disconnect  { autopilot_id }
///   POST     /connectors/whatsapp/connect  { autopilot_id }
///
/// The API layer does not toast; the web's toasts live in the callers
/// ([startConnect], the panels), which is where a BuildContext is.

/// What both catalogs have in common: enough to ask a provider about a row.
abstract interface class ConnectorRow {
  String get id;
  String get name;
  String get detail;

  /// The `{app}` in /connectors/{app}/…; null on rows with no route.
  String? get provider;

  /// Which part of the provider (Google's gmail / calendar / …); null where
  /// the provider is a single grant.
  String? get service;
}

// ── connectionCatalog.js ─────────────────────────────────────────────────────

/// One App Connections row. `provider` is the `{app}` in the connect route;
/// `service` narrows a Google grant to one product's scopes.
class ChatConnection implements ConnectorRow {
  const ChatConnection({required this.id, required this.name, required this.detail, this.provider, this.service});

  @override
  final String id;
  @override
  final String name;
  @override
  final String detail;
  @override
  final String? provider;
  @override
  final String? service;

  ChatConnection copyWith({String? service}) =>
      ChatConnection(id: id, name: name, detail: detail, provider: provider, service: service ?? this.service);
}

const connections = [
  ChatConnection(id: 'google', name: 'Google', detail: /*tr*/ 'Access Gmail, Drive and Sheets from your app', provider: 'google', service: 'gmail'),
  ChatConnection(id: 'google-calendar', name: 'Google Calendar', detail: /*tr*/ 'Manage schedules and events from your app', provider: 'google', service: 'calendar'),
  ChatConnection(id: 'google-slides', name: 'Google Slides', detail: /*tr*/ 'Generate and manage presentations from your app', provider: 'google', service: 'slides'),
  ChatConnection(id: 'google-docs', name: 'Google Docs', detail: /*tr*/ 'Create and edit documents from your app', provider: 'google', service: 'docs'),
  ChatConnection(id: 'google-analytics', name: 'Google Analytics', detail: /*tr*/ "Track your app's traffic and user behavior", provider: 'google', service: 'analytics'),
  ChatConnection(id: 'outlook', name: 'Outlook', detail: /*tr*/ 'Manage email and calendar from your app', provider: 'outlook'),
  ChatConnection(id: 'notion', name: 'Notion', detail: /*tr*/ 'Sync notes, docs and databases with your app', provider: 'notion'),
  ChatConnection(id: 'linear', name: 'Linear', detail: /*tr*/ 'Manage issues and project cycles from your app', provider: 'linear'),
  ChatConnection(id: 'slack', name: 'Slack', detail: /*tr*/ 'Send messages and read channels from your app', provider: 'slack'),
  ChatConnection(id: 'intercom', name: 'Intercom', detail: /*tr*/ 'Support customers and manage tickets from your app'),
];

/// findConnection: the row for a provider, narrowed by service when given.
ChatConnection? findConnection(String provider, [String? service]) {
  for (final row in connections) {
    if (row.provider == provider && (service == null || service.isEmpty || row.service == service)) return row;
  }
  return null;
}

/// connectionCatalog.promptFor: what the autopilot is asked to do when a row
/// has no connect route (Intercom).
String connectionPromptFor(ChatConnection connection) =>
    'Connect ${connection.name} to this autopilot — ${connection.detail.toLowerCase()}.';

// ── channelCatalog.js ────────────────────────────────────────────────────────

/// One Communication Channels row. `flow: 'code'` answers with a pairing code
/// to show rather than a link to open.
class ChatChannel implements ConnectorRow {
  const ChatChannel({
    required this.id,
    required this.name,
    required this.detail,
    this.provider,
    this.flow,
    this.actionLabel = /*tr*/ 'Connect',
    this.pendingLabel,
    this.href,
    this.comingSoon = false,
  });

  @override
  final String id;
  @override
  final String name;
  @override
  final String detail;
  @override
  final String? provider;

  /// Channels are one grant each — nothing to tell apart.
  @override
  String? get service => null;
  final String? flow;
  final String actionLabel;
  final String? pendingLabel;
  final String? href;
  final bool comingSoon;
}

const channels = [
  ChatChannel(
    id: 'whatsapp',
    name: 'WhatsApp',
    detail: /*tr*/ 'Chat with your agent on WhatsApp. Text a short code to our number to pair this autopilot.',
    provider: 'whatsapp',
    flow: 'code',
    pendingLabel: /*tr*/ 'Getting code',
  ),
  ChatChannel(
    id: 'telegram',
    name: 'Telegram',
    detail: /*tr*/ 'Chat with your agent on Telegram. Opens our bot with a link that pairs it to this autopilot.',
    provider: 'telegram',
  ),
  // iMessage is held back on the web until it has a backend.
  ChatChannel(
    id: 'slack',
    name: 'Slack Bot',
    detail: /*tr*/ 'Add your agent to a Slack workspace. Mention its @handle in a channel and it replies in the thread.',
    provider: 'slack',
  ),
  ChatChannel(
    id: 'chrome',
    name: /*tr*/ 'Browser extension',
    detail: /*tr*/ 'Let your agent use your browser. Install the extension and it can browse sites and fill in forms for you.',
    comingSoon: true,
    actionLabel: /*tr*/ 'Install',
  ),
];

bool isCodeFlow(ChatChannel? channel) => channel?.flow == 'code';

ChatChannel? findChannel(String id) {
  for (final c in channels) {
    if (c.id == id) return c;
  }
  return null;
}

ChatChannel? findChannelByProvider(String? provider) {
  if (provider == null || provider.isEmpty) return null;
  for (final c in channels) {
    if (c.provider == provider) return c;
  }
  return null;
}

/// What the autopilot is asked to do when a channel has nowhere to link to.
String channelPromptFor(ChatChannel channel) => 'Set up ${channel.name} for this autopilot — ${channel.detail}';

// ── connectorsApi.js ─────────────────────────────────────────────────────────

/// Provider → the route that starts its connection. WhatsApp is deliberately
/// absent: it answers with a code, not a link (see [ConnectorsApi.whatsappPairing]).
const connectEndpoints = {
  'google': '/connectors/google/connect',
  'telegram': '/connectors/telegram/connect',
  'notion': '/connectors/notion/connect',
  'outlook': '/connectors/outlook/connect',
  'linear': '/connectors/linear/connect',
  'slack': '/connectors/slack/connect',
};

/// Provider → the verb its connect route accepts. POST unless named here.
const connectMethods = {'outlook': 'GET', 'notion': 'GET', 'linear': 'GET', 'slack': 'GET'};

bool hasConnectEndpoint(String? provider) => connectEndpoints.containsKey(provider);

/// Provider → the route that reports whether it is already connected. One
/// Google call answers for all five Google rows (broken down by service).
const statusEndpoints = {
  'google': '/connectors/google/status',
  'notion': '/connectors/notion/status',
  'outlook': '/connectors/outlook/status',
  'linear': '/connectors/linear/status',
  'slack': '/connectors/slack/status',
};

/// Provider → the route that revokes the grant. Google has none, which is
/// why a connected Google row is a state rather than a toggle.
const disconnectEndpoints = {
  'notion': '/connectors/notion/disconnect',
  'outlook': '/connectors/outlook/disconnect',
  'linear': '/connectors/linear/disconnect',
  'slack': '/connectors/slack/disconnect',
};

bool hasStatusEndpoint(String? provider) => statusEndpoints.containsKey(provider);

bool hasDisconnectEndpoint(String? provider) => disconnectEndpoints.containsKey(provider);

const _urlKeys = [
  'url', 'redirect_url', 'redirectUrl', 'redirect', 'auth_url', 'authUrl', 'authorization_url',
  'authorizationUrl', 'consent_url', 'consentUrl', 'connect_url', 'connectUrl', 'link',
];

String _asUrl(Object? value) {
  final text = value is String ? value.trim().replaceAll('&amp;', '&') : '';
  return RegExp(r'^https?://', caseSensitive: false).hasMatch(text) ? text : '';
}

/// findAuthUrl: the consent URL out of whatever envelope it arrived in. Named
/// keys win over a blind sweep.
String findAuthUrl(Object? payload, [int depth = 0]) {
  final direct = _asUrl(payload);
  if (direct.isNotEmpty) return direct;
  if (payload is! Map || depth > 3) return '';
  for (final key in _urlKeys) {
    final hit = _asUrl(payload[key]);
    if (hit.isNotEmpty) return hit;
  }
  for (final value in payload.values) {
    final hit = findAuthUrl(value, depth + 1);
    if (hit.isNotEmpty) return hit;
  }
  return '';
}

/// Laravel's `{ errors: { field: [msg] } }`, first message.
String firstValidationError(Object? errors) {
  if (errors is! Map || errors.isEmpty) return '';
  final first = errors.values.first;
  return first is List ? (first.isEmpty ? '' : '${first.first}') : '${first ?? ''}';
}

bool _failed(Object? payload) => payload is Map && (payload['status'] == false || payload['success'] == false);

// ── Is it connected already? (fetchConnectStatus) ────────────────────────────

/// One provider's status answer. [services] is the per-service map
/// (`{gmail: false, calendar: true, …}`) or null when the payload had none;
/// [connected] is the account-wide flag.
class ConnectStatus {
  const ConnectStatus({this.services, this.connected = false});

  final Map<String, dynamic>? services;
  final bool connected;

  static const nothing = ConnectStatus();

  /// readServices / readConnected: top level first, then one `data` envelope
  /// down. `status` is deliberately not read — it is the envelope's success
  /// flag, not the connection state.
  factory ConnectStatus.fromPayload(Object? data) {
    if (data is! Map || _failed(data)) return nothing;
    final inner = data['data'];
    Map<String, dynamic>? services;
    if (data['services'] is Map) {
      services = Map<String, dynamic>.from(data['services'] as Map);
    } else if (inner is Map && inner['services'] is Map) {
      services = Map<String, dynamic>.from(inner['services'] as Map);
    }
    bool? connected;
    if (data['connected'] is bool) {
      connected = data['connected'] as bool;
    } else if (inner is Map && inner['connected'] is bool) {
      connected = inner['connected'] as bool;
    }
    return ConnectStatus(services: services, connected: connected == true);
  }
}

/// fetchConnectedIds: the catalog ids in [rows] that are connected for
/// [autopilotId]. One status request per provider the rows actually use
/// (deduped — five Google rows are one question), all in parallel.
///
///  - A row with no `service` *is* the whole provider: the account-wide flag
///    is its answer.
///  - A row with a service reads `services[service] == true`.
///  - No services map: only the row whose id is the provider may take the
///    account-wide flag, never the rest.
///
/// Never throws — [ConnectorsApi.connectStatus] swallows its own failures.
Future<Set<String>> fetchConnectedIds(ConnectorsApi api, {required Object? autopilotId, required List<ConnectorRow> rows}) async {
  if (autopilotId == null || '$autopilotId'.isEmpty) return <String>{};
  final providers = <String>{
    for (final row in rows)
      if (row.provider != null && hasStatusEndpoint(row.provider)) row.provider!,
  }.toList();
  final answers = await Future.wait(providers.map((p) => api.connectStatus(p, autopilotId: autopilotId)));
  return connectedIdsFrom(rows, {for (var i = 0; i < providers.length; i++) providers[i]: answers[i]});
}

/// The pure half of [fetchConnectedIds]: which rows the answers mark connected.
Set<String> connectedIdsFrom(List<ConnectorRow> rows, Map<String, ConnectStatus> answers) {
  final ids = <String>{};
  answers.forEach((provider, answer) {
    for (final row in rows.where((r) => r.provider == provider)) {
      final service = row.service;
      if (service == null || service.isEmpty) {
        if (answer.connected) ids.add(row.id);
        continue;
      }
      final services = answer.services;
      if (services != null) {
        if (services[service] == true) ids.add(row.id);
        continue;
      }
      if (answer.connected && row.id == provider) ids.add(row.id);
    }
  });
  return ids;
}

// ── whatsappConnect.js ───────────────────────────────────────────────────────

/// WHATSAPP_ENDPOINT.
const whatsappEndpoint = '/connectors/whatsapp/connect';

/// A WhatsApp pairing: text [text] to [number] from the phone to connect.
class WhatsappPairing {
  const WhatsappPairing({required this.code, required this.number, required this.text, this.waLink = '', this.instructions = ''});

  final String code;
  final String number;

  /// The whole message (`LINK ABC123`) — what the webhook matches on.
  final String text;
  final String waLink;
  final String instructions;
}

String _field(Object? payload, List<String> keys) {
  Object? at(Object? m, String k) => m is Map ? m[k] : null;
  final scopes = [payload, at(payload, 'connector'), at(payload, 'data'), at(at(payload, 'data'), 'connector')];
  for (final scope in scopes) {
    if (scope is! Map) continue;
    for (final key in keys) {
      final value = scope[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value is num) return '$value';
    }
  }
  return '';
}

/// Reads the pairing out of the connect answer. Throws when the code or the
/// number is missing — there is deliberately no default number.
WhatsappPairing readWhatsappPairing(Object? data) {
  final code = _field(data, const [
    'code', 'link_code', 'linkCode', 'connect_code', 'connectCode', 'activation_code', 'activationCode',
    'pairing_code', 'pairingCode', 'verification_code', 'token',
  ]);
  final message = data is Map && data['message'] is String ? data['message'] as String : null;
  if (code.isEmpty) throw ApiException(message ?? 'WhatsApp did not return a pairing code.'.tr);
  final number = _field(data, const [
    'send_to', 'sendTo', 'number', 'whatsapp_number', 'whatsappNumber', 'sandbox_number', 'sandboxNumber',
    'phone_number', 'phoneNumber', 'phone', 'to', 'sender',
  ]);
  if (number.isEmpty) throw ApiException(message ?? 'WhatsApp did not say which number to text.'.tr);
  final keyword = _field(data, const ['keyword', 'prefix', 'command']);
  final text = '${keyword.isEmpty ? 'LINK' : keyword} $code';
  final connectUrl = _field(data, const ['connect_url', 'connectUrl', 'url', 'link', 'deep_link']);
  final digits = number.replaceAll(RegExp(r'\D'), '');
  return WhatsappPairing(
    code: code,
    number: number,
    text: text,
    waLink: connectUrl.startsWith('http')
        ? connectUrl
        : digits.isEmpty
            ? ''
            : 'https://wa.me/$digits?text=${Uri.encodeComponent(text)}',
    instructions: _field(data, const ['instructions', 'instruction', 'description', 'help', 'message']),
  );
}

// ── The requests ─────────────────────────────────────────────────────────────

class ConnectorsApi {
  ConnectorsApi(this._api);

  final ApiClient _api;

  /// startConnect's request: the link to open for [provider]'s connection
  /// (a consent screen, or Telegram's t.me deep link).
  ///
  /// Unlike the browser, the desktop can read a redirect: a 3xx answer's
  /// `Location` is the consent screen itself, so it is returned rather than
  /// needing the web's unauthenticated probe. A 405 retries with the other verb,
  /// as on the web.
  Future<String> connectUrl(String provider, {required Object autopilotId, String service = '', String? name}) async {
    final endpoint = connectEndpoints[provider];
    final label = name ?? provider;
    if (endpoint == null) throw ApiException('No connect endpoint for this app'.tr);
    final fields = <String, dynamic>{'autopilot_id': autopilotId, if (service.isNotEmpty) 'service': service};
    final options = Options(followRedirects: false, validateStatus: (_) => true);

    Future<Response<dynamic>> send(String method) => method == 'GET'
        ? _api.dio.get(endpoint, queryParameters: fields, options: options)
        : _api.dio.post(endpoint, data: fields, options: options);

    final method = connectMethods[provider] ?? 'POST';
    Response<dynamic> response;
    try {
      response = await send(method);
      if (response.statusCode == 405) response = await send(method == 'GET' ? 'POST' : 'GET');
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: 'Could not connect {name}'.trf({'name': label}));
    }

    final status = response.statusCode ?? 0;
    if (status >= 300 && status < 400) {
      final location = response.headers.value('location') ?? '';
      if (location.isNotEmpty) return location;
      throw ApiException('{name} sign-in could not be opened — the connect endpoint redirects without a link.'.trf({'name': label}));
    }

    final payload = response.data;
    if (status < 200 || status >= 300 || _failed(payload)) {
      final map = payload is Map ? payload : const {};
      final error = firstValidationError(map['errors']);
      throw ApiException(
        error.isNotEmpty
            ? error
            : map['message'] is String
                ? map['message'] as String
                : map['error'] is String
                    ? map['error'] as String
                    : 'Could not start the {name} connection'.trf({'name': label}),
        statusCode: status,
      );
    }

    final url = findAuthUrl(payload);
    if (url.isEmpty) {
      final message = payload is Map ? payload['message'] : null;
      throw ApiException(message is String ? message : '{name} did not return a sign-in link'.trf({'name': label}));
    }
    return url;
  }

  /// startWhatsappPairing's request.
  ///
  /// On `.dio` rather than [ApiClient.post], whose `{status: false}` handling
  /// would read `message` before the field errors the web reads first.
  Future<WhatsappPairing> whatsappPairing(Object autopilotId) async {
    Object? data;
    try {
      data = (await _api.dio.post(whatsappEndpoint, data: {'autopilot_id': autopilotId})).data;
    } on DioException catch (e) {
      final body = e.response?.data;
      final message = body is Map ? body['message'] : null;
      if (message is String && message.isNotEmpty) throw ApiException(message, statusCode: e.response?.statusCode);
      throw ApiException.fromDio(e, fallback: 'Could not connect WhatsApp'.tr);
    }
    if (_failed(data)) {
      final map = data as Map;
      final error = firstValidationError(map['errors']);
      throw ApiException(error.isNotEmpty
          ? error
          : map['message'] is String
              ? map['message'] as String
              : 'Could not start the WhatsApp connection'.tr);
    }
    return readWhatsappPairing(data);
  }

  /// fetchConnectStatus: GET /connectors/{provider}/status?autopilot_id=.
  ///
  /// Never throws: this runs on opening a panel, not on a click, so a check
  /// that cannot answer reports nothing connected (the rows say "Connect").
  Future<ConnectStatus> connectStatus(String provider, {required Object autopilotId}) async {
    final endpoint = statusEndpoints[provider];
    if (endpoint == null || '$autopilotId'.isEmpty) return ConnectStatus.nothing;
    try {
      final response = await _api.dio.get(endpoint, queryParameters: {'autopilot_id': autopilotId});
      return ConnectStatus.fromPayload(response.data);
    } catch (_) {
      return ConnectStatus.nothing;
    }
  }

  /// disconnectApp's request: POST /connectors/{provider}/disconnect
  /// `{ autopilot_id }`, retried as a GET (fields in the query) on a 405.
  /// Throws an [ApiException] carrying the backend's first field error, else
  /// its message, else "Could not disconnect [name]".
  Future<void> disconnect(String provider, {required Object autopilotId, String? name}) async {
    final endpoint = disconnectEndpoints[provider];
    final label = name ?? provider;
    if (endpoint == null) throw ApiException('No disconnect endpoint for this app'.tr);
    final fields = {'autopilot_id': autopilotId};

    String messageOf(Object? payload) {
      final map = payload is Map ? payload : const {};
      final error = firstValidationError(map['errors']);
      if (error.isNotEmpty) return error;
      if (map['message'] is String && (map['message'] as String).isNotEmpty) return map['message'] as String;
      return 'Could not disconnect {name}'.trf({'name': label});
    }

    Object? data;
    try {
      try {
        data = (await _api.dio.post(endpoint, data: fields)).data;
      } on DioException catch (e) {
        if (e.response?.statusCode != 405) rethrow;
        data = (await _api.dio.get(endpoint, queryParameters: fields)).data;
      }
    } on DioException catch (e) {
      if (e.response != null) throw ApiException(messageOf(e.response!.data), statusCode: e.response!.statusCode);
      throw ApiException.fromDio(e, fallback: 'Could not disconnect {name}'.trf({'name': label}));
    }
    if (_failed(data)) throw ApiException(messageOf(data));
  }
}

final connectorsApiProvider = Provider<ConnectorsApi>((ref) => ConnectorsApi(ref.watch(apiClientProvider)));
