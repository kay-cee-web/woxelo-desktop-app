import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

/// auto-pilot/autopilotApi.js + _shared.jsx: the /autopilots routes and the
/// record → agent / message shapes the screens read.
///
///   GET    /autopilots                     → list (autopilots | data | data.data)
///   POST   /autopilots {}                  → the new record; the backend names it
///   PATCH  /autopilots/{id} {name}
///   DELETE /autopilots/{id}
///   POST   /autopilots/{id}/model {model}
///   GET    /autopilots/{id}/messages       → the transcript
///   POST   /autopilots/{id}/messages {role, content}
///   POST   /autopilots/{id}/chat {message, model?} → {reply, instructions_updated}
///
/// The web toasts every failed call from here; the desktop screens show the
/// [ApiException] message themselves.

/// AGENT_COLORS.
const agentColors = [
  Color(0xFF3669EC),
  Color(0xFF7C3AED),
  Color(0xFF0F766E),
  Color(0xFFB45309),
  Color(0xFFBE123C),
  Color(0xFF0369A1),
  Color(0xFF15803D),
];

/// colorIndexFor: a stable hash of the id, so an autopilot keeps its colour
/// wherever it is shown.
int colorIndexFor(Object? key) {
  final text = '${key ?? ''}';
  var hash = 0;
  for (final unit in text.codeUnits) {
    hash = (hash * 31 + unit) & 0xFFFFFFFF;
  }
  return hash % agentColors.length;
}

Color colorFor(Object? key) => agentColors[colorIndexFor(key)];

/// initialsFor: "Sales Bot" → "SB", "Superly" → "SU", nothing → "??".
String initialsFor(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '??';
  if (words.length == 1) return words.first.substring(0, min(2, words.first.length)).toUpperCase();
  return (words[0][0] + words[1][0]).toUpperCase();
}

String slugify(String name) => name.toLowerCase().replaceAll(RegExp(r'\s+'), '-').replaceAll(RegExp(r'[^a-z0-9-]'), '');

/// idFromSlug: slugs are `${name}-${id}`, so the trailing id survives a rename.
String? idFromSlug(String slug) {
  final last = slug.split('-').last;
  return last.isEmpty ? null : last;
}

/// activeLabel: "Active 3 hours ago".
String activeLabel(Object? value, {DateTime? now}) {
  if (value == null) return '';
  final then = DateTime.tryParse('$value');
  if (then == null) return '';
  final elapsed = (now ?? DateTime.now()).difference(then);
  if (elapsed.inMinutes < 1) return 'Active just now'.tr;
  if (elapsed.inHours < 1) {
    final n = elapsed.inMinutes;
    return n == 1 ? 'Active 1 minute ago'.tr : 'Active {n} minutes ago'.trf({'n': n});
  }
  if (elapsed.inDays < 1) {
    final n = elapsed.inHours;
    return n == 1 ? 'Active 1 hour ago'.tr : 'Active {n} hours ago'.trf({'n': n});
  }
  final n = elapsed.inDays;
  return n == 1 ? 'Active 1 day ago'.tr : 'Active {n} days ago'.trf({'n': n});
}

bool _isText(Object? v) => v is String && v.trim().isNotEmpty;

class Autopilot {
  const Autopilot({
    required this.id,
    required this.slug,
    required this.name,
    this.lastActive = '',
    this.lastMsg = '',
    this.workspaceId,
    this.projectId,
    this.instructions = '',
    this.model,
  });

  final Object id;
  final String slug;
  final String name;
  final String lastActive;
  final String lastMsg;
  final Object? workspaceId;
  final Object? projectId;
  final String instructions;
  final String? model;

  String get initials => initialsFor(name);
  Color get color => colorFor(id);

  /// normalizeAgent.
  static Autopilot? fromJson(Object? raw, {DateTime? now}) {
    if (raw is! Map) return null;
    final id = raw['id'] ?? raw['autopilot_id'] ?? raw['uuid'] ?? raw['_id'];
    if (id == null) return null;
    final name =
        [raw['name'], raw['title'], raw['agent_name']].firstWhere(_isText, orElse: () => 'Autopilot') as String;
    var lastMsg = '';
    for (final c in [raw['last_message'], raw['lastMessage'], raw['last_msg'], raw['lastMsg'], raw['description']]) {
      if (_isText(c)) {
        lastMsg = c as String;
        break;
      }
      if (c is Map) {
        final nested = c['content'] ?? c['message'] ?? c['text'];
        if (_isText(nested)) {
          lastMsg = nested as String;
          break;
        }
      }
    }
    return Autopilot(
      id: id as Object,
      slug: _isText(raw['slug']) ? raw['slug'] as String : '${slugify(name)}-$id',
      name: name,
      lastActive: activeLabel(raw['updated_at'] ?? raw['last_active_at'] ?? raw['created_at'], now: now),
      lastMsg: lastMsg,
      workspaceId: raw['workspace_id'] ?? raw['workspaceId'],
      projectId: raw['project_id'] ?? raw['projectId'],
      instructions: raw['instructions'] is String ? raw['instructions'] as String : '',
      model: raw['model'] is String ? raw['model'] as String : null,
    );
  }
}

class AutopilotMessage {
  const AutopilotMessage({
    required this.role,
    required this.content,
    this.id,
    this.createdAt,
    this.images = const [],
    this.isQuotaError = false,
  });

  /// 'user' | 'assistant'.
  final String role;
  final String content;
  final Object? id;
  final String? createdAt;

  /// Images sent with a user message in this session.
  final List<String> images;

  /// An out-of-tokens failure shown in the thread as the top-up card.
  final bool isQuotaError;

  bool get isUser => role == 'user';

  static const _userRoles = {'user', 'human', 'me', 'customer'};

  /// normalizeMessage.
  static AutopilotMessage? fromJson(Object? raw) {
    if (raw is String) return raw.trim().isEmpty ? null : AutopilotMessage(role: 'assistant', content: raw);
    if (raw is! Map) return null;
    final content = raw['content'] ?? raw['message'] ?? raw['text'] ?? raw['body'] ?? raw['reply'];
    if (!_isText(content)) return null;
    final role = '${raw['role'] ?? raw['sender'] ?? raw['from'] ?? raw['type'] ?? ''}'.toLowerCase();
    return AutopilotMessage(
      id: raw['id'],
      role: _userRoles.contains(role) ? 'user' : 'assistant',
      content: content as String,
      createdAt: (raw['created_at'] ?? raw['createdAt'])?.toString(),
    );
  }
}

class AutopilotReply {
  const AutopilotReply({this.reply, this.instructionsUpdated = false});

  final String? reply;
  final bool instructionsUpdated;
}

class AutopilotApi {
  AutopilotApi(this._api);

  final ApiClient _api;

  /// assertOk: a 200 carrying `status: false` is a failure.
  static void _assertOk(Object? data, String fallback) {
    if (data is Map && data['status'] == false) {
      final message = data['message'] ?? data['error'];
      throw ApiException(_isText(message) ? message as String : fallback);
    }
  }

  static List<Object?> _list(Object? data, List<Object?> Function(Map) extra) {
    if (data is List) return data;
    if (data is! Map) return const [];
    for (final c in [...extra(data), data['data'], data['data'] is Map ? (data['data'] as Map)['data'] : null]) {
      if (c is List) return c;
    }
    return const [];
  }

  static Map? _record(Object? data) {
    if (data is! Map) return null;
    final inner = data['data'];
    for (final c in [data['autopilot'], inner is Map ? inner['autopilot'] : null, inner, data]) {
      if (c is Map) return c;
    }
    return null;
  }

  Future<List<Autopilot>> fetchAll() async {
    final fallback = 'Could not load your autopilots.'.tr;
    final data = await _api.get('/autopilots', fallback: fallback);
    _assertOk(data, fallback);
    return _list(data, (m) => [m['autopilots']]).map(Autopilot.fromJson).whereType<Autopilot>().toList();
  }

  Future<Autopilot?> create() async {
    final fallback = 'Could not create the autopilot.'.tr;
    final data = await _api.post('/autopilots', body: {}, fallback: fallback);
    _assertOk(data, fallback);
    return Autopilot.fromJson(_record(data));
  }

  Future<Autopilot?> rename(Object id, String name) async {
    final fallback = 'Could not rename the autopilot.'.tr;
    // ApiClient has no PATCH helper; same error mapping as its others.
    final Object? data;
    try {
      data = (await _api.dio.patch<dynamic>('/autopilots/$id', data: {'name': name})).data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: fallback);
    }
    _assertOk(data, fallback);
    return Autopilot.fromJson(_record(data));
  }

  /// Returns the server's message, if any.
  Future<String?> delete(Object id) async {
    final fallback = 'Could not delete the autopilot.'.tr;
    final data = await _api.delete('/autopilots/$id', fallback: fallback);
    _assertOk(data, fallback);
    return data is Map && data['message'] is String ? data['message'] as String : null;
  }

  /// updateAutopilotModel: true when saved.
  Future<bool> updateModel(Object id, String model) async {
    final fallback = 'Could not save the model.'.tr;
    final data = await _api.post('/autopilots/$id/model', body: {'model': model}, fallback: fallback);
    _assertOk(data, fallback);
    return true;
  }

  Future<List<AutopilotMessage>> fetchMessages(Object id) async {
    final fallback = 'Could not load this conversation.'.tr;
    final data = await _api.get('/autopilots/$id/messages', fallback: fallback);
    _assertOk(data, fallback);
    return _list(
      data,
      (m) => [m['messages'], m['data'] is Map ? (m['data'] as Map)['messages'] : null, m['conversation']],
    ).map(AutopilotMessage.fromJson).whereType<AutopilotMessage>().toList();
  }

  /// storeAutopilotMessage: never throws; false when not stored.
  Future<bool> storeMessage(Object id, String role, String content) async {
    final text = content.trim();
    if (text.isEmpty) return false;
    try {
      final data = await _api.post('/autopilots/$id/messages', body: {'role': role, 'content': text});
      return !(data is Map && data['status'] == false);
    } on ApiException {
      return false;
    }
  }

  /// sendAutopilotMessage: the reply is the first non-empty of reply,
  /// response, message on the body or its `data`.
  Future<AutopilotReply> send(Object id, String message, {String? model}) async {
    final fallback = 'Could not reach the autopilot.'.tr;
    final data = await _api.post(
      '/autopilots/$id/chat',
      body: {'message': message, if (model != null && model.isNotEmpty) 'model': model},
      fallback: fallback,
    );
    _assertOk(data, 'The autopilot could not answer.'.tr);
    String? reply;
    for (final root in [data, data is Map ? data['data'] : null]) {
      if (root is! Map || reply != null) continue;
      for (final key in ['reply', 'response', 'message']) {
        if (_isText(root[key])) {
          reply = root[key] as String;
          break;
        }
      }
    }
    return AutopilotReply(reply: reply, instructionsUpdated: data is Map && data['instructions_updated'] == true);
  }
}

final autopilotApiProvider = Provider<AutopilotApi>((ref) => AutopilotApi(ref.watch(apiClientProvider)));

// ── greetings.js ─────────────────────────────────────────────────────────────

String _firstName(String? name) => (name ?? '').trim().split(RegExp(r'\s+')).first;
String _hello(String name) => name.isNotEmpty
    ? 'Hey there — great to meet you, {name}!'.trf({'name': name})
    : 'Hey there — great to meet you!'.tr;

final List<String Function(String name, String agent)> _newAutopilot = [
  (name, agent) =>
      '{hello}\n\nI can be your own AI agent for a real role — a *chief of staff* to run your day, '
      'a *research assistant* that digs into anything you need, or an *inbox manager* that keeps you on top of things.'
      '\n\nOr we can just start chatting and figure out the right agent for you as we go.\n\n'
      'So — what can I take off your plate?'.trf({'hello': _hello(name)}),
  (name, agent) =>
      "{hello} I'm **{agent}**.\n\nThink of me as someone you'd hire rather than a tool you'd open. "
      'I can run point on your inbox, keep your calendar honest, chase down research before a meeting, or draft the '
      "things you keep putting off.\n\nNot sure which yet? Tell me about your week and I'll suggest where I'd be most use."
      "\n\nWhat's first?".trf({'hello': _hello(name), 'agent': agent}),
  (name, agent) =>
      "{hello}\n\nHere's what I'm good for: *keeping track of things* so you don't have to, "
      "*finding things out* properly rather than guessing, and *writing the first draft* of whatever you're avoiding."
      "\n\nGive me a job and I'll take it from there — or describe the mess and we'll work out what to do with it "
      "together.\n\nWhat's on your plate today?".trf({'hello': _hello(name)}),
  (name, agent) =>
      '{hello} **{agent}**, at your service.\n\nYou can point me at a role — *chief of staff*, '
      '*research assistant*, *inbox manager*, *project wrangler* — or just start talking and I\'ll shape myself around '
      'what you actually need.\n\nThe more you tell me about how you work, the better I get at it.\n\n'
      'So: what would you like handled?'.trf({'hello': _hello(name), 'agent': agent}),
];

final List<String Function(String name, String agent)> _returning = [
  (name, agent) =>
      "Hi again, my friend — **{agent}** here.\n\nWe haven't properly started yet. Give me something to "
      "work on and I'll pick it up from there.".trf({'agent': agent}),
  (name, agent) => name.isNotEmpty
      ? "Good to see you again, {name}.\n\nNothing in our history yet, so we're "
            'starting clean. What would you like to get moving?'.trf({'name': name})
      : "Good to see you again.\n\nNothing in our history yet, so we're "
            'starting clean. What would you like to get moving?'.tr,
  (name, agent) =>
      "**{agent}**, ready when you are.\n\nNo thread here yet — tell me what you need and we'll begin.".trf({
        'agent': agent,
      }),
];

/// openingMessage: a random welcome for a new autopilot, or a returning line
/// for one with no history.
String openingMessage({bool isNew = false, String? agentName, String? userName, Random? random}) {
  final list = isNew ? _newAutopilot : _returning;
  final agent = (agentName ?? '').isEmpty ? 'your agent'.tr : agentName!;
  return list[(random ?? Random()).nextInt(list.length)](_firstName(userName), agent);
}
