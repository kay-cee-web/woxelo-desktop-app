import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/auth_controller.dart';

/// Everything the frame (sidebar + header + banner) reads, each from the same
/// endpoint its web component uses. All of them reset when the account changes.

// ── Workspaces (WorkspaceContext.jsx) ────────────────────────────────────────

class Workspace {
  const Workspace({required this.id, required this.name, this.icon, this.createdAt});

  final int id;
  final String name;
  final String? icon;
  final DateTime? createdAt;

  factory Workspace.fromJson(Map<String, dynamic> j) => Workspace(
        id: int.tryParse('${j['id']}') ?? 0,
        name: j['name']?.toString() ?? 'Workspace'.tr,
        icon: (j['icon'] is String && (j['icon'] as String).isNotEmpty) ? j['icon'] as String : null,
        createdAt: j['created_at'] == null ? null : DateTime.tryParse('${j['created_at']}'),
      );
}

class WorkspacesState {
  const WorkspacesState({required this.list, this.active});

  final List<Workspace> list;
  final Workspace? active;

  /// primaryWorkspace() in lib/workspaces.js: the earliest-created one.
  int? get firstId {
    Workspace? earliest;
    for (final w in list) {
      if (w.createdAt == null) continue;
      if (earliest == null || w.createdAt!.isBefore(earliest.createdAt!)) earliest = w;
    }
    return earliest?.id;
  }
}

class WorkspacesController extends AsyncNotifier<WorkspacesState> {
  @override
  Future<WorkspacesState> build() async {
    final user = ref.watch(authControllerProvider).value;
    if (user == null) return const WorkspacesState(list: []);
    final data = await ref.read(apiClientProvider).get('/workspaces', fallback: 'Failed to load workspaces.'.tr);
    final raw = data is Map ? (data['workspaces'] ?? data['data']) : null;
    // No list is a failed load, not "no workspaces": that one forces the person
    // to create a workspace (see the header).
    if (raw is! List) throw ApiException('Failed to load workspaces.'.tr);
    final list = raw.whereType<Map>().map((m) => Workspace.fromJson(Map<String, dynamic>.from(m))).toList();
    final activeId = int.tryParse('${user.raw['active_workspace_id']}');
    final active = list.where((w) => w.id == activeId).firstOrNull ?? list.firstOrNull;
    return WorkspacesState(list: list, active: active);
  }

  /// POST /workspaces/{id}/switch. The web app reloads the page afterwards to
  /// drop every workspace-scoped list; here the scoped providers are refreshed.
  Future<void> switchTo(Workspace workspace) async {
    final previous = state.value;
    if (previous == null) return;
    state = AsyncData(WorkspacesState(list: previous.list, active: workspace));
    try {
      await ref.read(apiClientProvider).post('/workspaces/${workspace.id}/switch', fallback: 'Could not switch workspace.'.tr);
    } on ApiException {
      state = AsyncData(previous);
      rethrow;
    }
    await ref.read(authControllerProvider.notifier).refreshUser();
  }

  /// CreateWorkspaceModal.jsx + addWorkspace(): creates one and moves to it.
  /// The web only marks it active in the page; here the switch is saved too,
  /// or the next request would still answer for the old workspace.
  Future<Workspace> create(String name, String description) async {
    final data = await ref.read(apiClientProvider).post(
          '/workspaces',
          body: {'name': name, 'description': description},
          fallback: 'Could not create workspace. Please try again.'.tr,
        );
    final record = data is Map ? (data['workspace'] ?? data['data'] ?? data) : null;
    final created = record is Map ? Workspace.fromJson(Map<String, dynamic>.from(record)) : null;
    if (created == null || created.id == 0) {
      // Made, but the answer doesn't say which: read the list again.
      ref.invalidateSelf();
      return Workspace(id: 0, name: name);
    }
    final previous = state.value ?? const WorkspacesState(list: []);
    state = AsyncData(WorkspacesState(list: [...previous.list, created], active: previous.active));
    try {
      await switchTo(created);
    } on ApiException {
      // It exists and is in the list; the person can switch to it themselves.
    }
    return created;
  }

  /// updateWorkspace() in WorkspaceContext.jsx: merges a rename into the list
  /// and the active workspace, so the header and switcher show it at once.
  /// [id] may be an int or the route's string.
  void updateWorkspace(Object id, {String? name}) {
    final current = state.value;
    if (current == null || name == null) return;
    Workspace merge(Workspace w) =>
        '${w.id}' == '$id' ? Workspace(id: w.id, name: name, icon: w.icon, createdAt: w.createdAt) : w;
    state = AsyncData(WorkspacesState(
      list: current.list.map(merge).toList(),
      active: current.active == null ? null : merge(current.active!),
    ));
  }

  /// removeWorkspace() in WorkspaceContext.jsx: drops a workspace the user just
  /// left or deleted. When it was the active one, the user moves to their
  /// primary (first-created) workspace, else the first left; that workspace
  /// is returned so the caller can persist it with [switchTo]. Returns null
  /// when the removed one was not active or nothing is left.
  Workspace? removeWorkspace(Object id) {
    final current = state.value;
    if (current == null) return null;
    final remaining = current.list.where((w) => '${w.id}' != '$id').toList();
    final wasActive = current.active != null && '${current.active!.id}' == '$id';
    if (!wasActive) {
      state = AsyncData(WorkspacesState(list: remaining, active: current.active));
      return null;
    }
    final primaryId = WorkspacesState(list: remaining).firstId;
    final movedTo = remaining.where((w) => w.id == primaryId).firstOrNull ?? remaining.firstOrNull;
    state = AsyncData(WorkspacesState(list: remaining, active: movedTo));
    return movedTo;
  }
}

final workspacesProvider = AsyncNotifierProvider<WorkspacesController, WorkspacesState>(WorkspacesController.new);

// ── AI tokens left (useTokenBalance({source: 'catalog'})) ───────────────────

final tokenBalanceProvider = FutureProvider<num?>((ref) async {
  ref.watch(authControllerProvider.select((s) => s.value?.email));
  ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
  try {
    final raw = await ref.read(apiClientProvider).get('/tokens/catalog');
    // tokenPurchaseApi.unwrap(): the payload sits under `data` when that is an object.
    final data = raw is Map && raw['data'] is Map ? raw['data'] : raw;
    final balance = data is Map ? data['balance'] : null;
    final remaining = balance is Map ? balance['remaining'] : null;
    return remaining == null ? null : num.tryParse('$remaining');
  } catch (_) {
    return null;
  }
});

// ── Live chat peek (LiveChatPeek.jsx, polled every 30 s) ────────────────────

class LiveChatMessage {
  const LiveChatMessage(this.raw);
  final Map<String, dynamic> raw;

  int get id => int.tryParse('${raw['id']}') ?? 0;
  int get livechatId => int.tryParse('${raw['livechat_id']}') ?? 0;

  /// Exactly what the backend sends (session_name), no renaming.
  String get visitorName =>
      (raw['session_name'] ?? raw['visitor_id'] ?? raw['session_ref'])?.toString() ?? '(no name)'.tr;
  String get initials {
    final s = visitorName.replaceFirst(RegExp('^V_'), '');
    return s.isEmpty ? '?' : s.substring(0, s.length < 2 ? s.length : 2).toUpperCase();
  }

  String get preview {
    final message = raw['message'];
    if (message is String && message.isNotEmpty) return message;
    final type = raw['message_type'];
    return raw['file'] != null || (type != null && type != 'text') ? '📎 Sent an attachment'.tr : '';
  }

  String? get websiteUrl => raw['website_url'] is String ? raw['website_url'] as String : null;
  DateTime? get createdAt => DateTime.tryParse('${raw['created_at']}');
}

class LiveChatStats {
  const LiveChatStats({this.total = 0, this.unread = 0, this.open = 0, this.latest = const [], this.error});

  final int total;
  final int unread;
  final int open;
  final List<LiveChatMessage> latest;
  final String? error;
}

class LiveChatPeekController extends Notifier<LiveChatStats> {
  static const _pollEvery = Duration(seconds: 30);
  Timer? _timer;

  @override
  LiveChatStats build() {
    final signedIn = ref.watch(authControllerProvider.select((s) => s.value != null));
    ref.onDispose(() => _timer?.cancel());
    if (!signedIn) return const LiveChatStats();
    Future.microtask(poll);
    _timer = Timer.periodic(_pollEvery, (_) => poll());
    return const LiveChatStats();
  }

  Future<void> poll() async {
    try {
      final data = await ref.read(apiClientProvider).get('/user-livechat/messages/count', query: {'limit': 5});
      final body = data is Map ? data['data'] : null;
      if (body is! Map) return;
      int n(Object? v) => int.tryParse('$v') ?? 0;
      state = LiveChatStats(
        total: n(body['total_messages']),
        unread: n(body['unread_messages']),
        open: n(body['open_chats']),
        latest: body['latest'] is List
            ? (body['latest'] as List).whereType<Map>().map((m) => LiveChatMessage(Map<String, dynamic>.from(m))).toList()
            : const [],
      );
    } on ApiException catch (e) {
      state = LiveChatStats(
          total: state.total, unread: state.unread, open: state.open, latest: state.latest, error: e.message);
    }
  }
}

final liveChatPeekProvider = NotifierProvider<LiveChatPeekController, LiveChatStats>(LiveChatPeekController.new);

// ── Announcements (NotificationDropdown.jsx) ─────────────────────────────────

final announcementsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authControllerProvider.select((s) => s.value?.email));
  final data = await ref.read(apiClientProvider).get('/announcements', fallback: 'Failed to load announcements'.tr);
  final list = data is Map ? data['data'] : null;
  return list is List ? list.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];
});

// ── Connect-your-AI banner (ConnectAiBanner.jsx) ─────────────────────────────

/// Number of connected integrations; the banner shows only when it is 0.
final integrationsCountProvider = FutureProvider<int?>((ref) async {
  ref.watch(authControllerProvider.select((s) => s.value?.email));
  try {
    final data = await ref.read(apiClientProvider).get('/integrations');
    final list = data is Map ? data['integrations'] : null;
    return list is List ? list.length : null;
  } catch (_) {
    return null;
  }
});

/// Dismissed for this run of the app (the web keeps it in sessionStorage).
class BannerDismissed extends Notifier<bool> {
  @override
  bool build() => false;
  void dismiss() => state = true;
}

final bannerDismissedProvider = NotifierProvider<BannerDismissed, bool>(BannerDismissed.new);

// ── Recent designs (useRecentProjects.js, limit 3) ───────────────────────────

class RecentDesign {
  const RecentDesign({required this.name, required this.type, required this.webPath, this.touched});

  final String name;

  /// Raw project type: react_site, mobile_app, legal_page, …
  final String type;

  /// Where getAIEditUrl() would send it.
  final String webPath;
  final DateTime? touched;

  bool get isMobile => type == 'react_app' || type == 'mobile_app' || type == 'react_app_converter' ||
      type == 'website_to_mobileapp' || type == 'website_to_mobile';
}

String _aiEditUrl(String type, String slug, Object? id) => switch (type) {
      'react_site' => '/react-site-builder/$slug',
      'react_app' => '/react-app-builder/$slug',
      'react_funnel' => '/react-funnel-builder/$slug',
      'react_app_converter' => '/react-app-converter/$slug',
      'legal_page' => '/legal-page-builder/$slug?type=legal_page',
      'mobile_app' => '/ai-mobile-app-builder/chat/$slug?appId=$id&type=$type',
      'website_to_mobileapp' => '/ai-website-to-app-converter/chat/$slug',
      _ => '/website-builder-mode?type=$type&slug=$slug',
    };

final recentDesignsProvider = FutureProvider<List<RecentDesign>>((ref) async {
  ref.watch(authControllerProvider.select((s) => s.value?.email));
  ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
  final api = ref.read(apiClientProvider);

  DateTime? when(Map j) => DateTime.tryParse('${j['updated_at'] ?? j['created_at'] ?? ''}');

  // REACT_LISTS in useRecentProjects.js: (root, list key, project type).
  const reactLists = [
    ('/react-sites', 'sites', 'react_site'),
    ('/react-apps', 'sites', 'react_app'),
    ('/react-funnels', 'funnels', 'react_funnel'),
    ('/app-converters', 'apps', 'react_app_converter'),
  ];
  final react = await Future.wait(reactLists.map((list) async {
    final (root, key, type) = list;
    try {
      final data = await api.get(root);
      final rows = data is Map ? data[key] : null;
      return rows is List
          ? rows.whereType<Map>().map((r) => (
                id: '${r['project_id'] ?? '$type:${r['slug']}'}',
                design: RecentDesign(
                  name: r['name']?.toString() ?? 'Untitled Project'.tr,
                  type: type,
                  webPath: _aiEditUrl(type, '${r['slug']}', r['project_id']),
                  touched: when(r),
                ),
              ))
          : const <({String id, RecentDesign design})>[];
    } catch (_) {
      return const <({String id, RecentDesign design})>[];
    }
  }));

  final reactRows = react.expand((r) => r).toList();
  final reactIds = reactRows.map((r) => r.id).toSet();

  final data = await api.get('/projects',
      query: {'page': 1, 'per_page': 40, '_t': DateTime.now().millisecondsSinceEpoch},
      fallback: 'Could not load recent projects.'.tr);
  final list = data is Map ? (data['projects'] ?? (data['data'] is Map ? data['data']['data'] : data['data'])) : null;
  final older = <RecentDesign>[];
  if (list is List) {
    for (final row in list.whereType<Map>()) {
      if (reactIds.contains('${row['id']}')) continue;
      final item = row['item'] is Map ? row['item'] as Map : const {};
      final type = '${row['type'] ?? ''}'.toLowerCase().trim();
      final slug = '${item['slug'] ?? row['slug'] ?? row['id']}';
      final candidates = type == 'legal_page' ? [item['title'], item['name'], row['name']] : [row['name'], item['name']];
      final name = candidates.whereType<String>().map((s) => s.trim()).firstWhere((s) => s.isNotEmpty,
          orElse: () => 'Untitled Project'.tr);
      older.add(RecentDesign(
        name: name,
        type: type,
        webPath: _aiEditUrl(type, slug, row['id']),
        touched: DateTime.tryParse('${item['updated_at'] ?? row['updated_at'] ?? item['created_at'] ?? row['created_at'] ?? ''}'),
      ));
    }
  }

  final all = [...reactRows.map((r) => r.design), ...older]
    ..sort((a, b) => (b.touched ?? DateTime(0)).compareTo(a.touched ?? DateTime(0)));
  return all.take(3).toList();
});
