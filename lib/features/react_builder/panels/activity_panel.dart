import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;
import '../builder_chrome.dart';
import 'panel_shared.dart';

// ── builder-settings/activitiesRequest.js ───────────────────────────────────

/// Rows per request.
const activitiesPerPage = 20;

/// One timeline row, as the UI renders it.
class ActivityEntry {
  const ActivityEntry({
    required this.id,
    required this.action,
    required this.description,
    required this.subject,
    required this.actorId,
    required this.actorEmail,
    required this.actor,
    required this.actorInitial,
    required this.createdAt,
  });

  final String id;
  final String action;
  final String description;
  final String subject;
  final String actorId;
  final String actorEmail;
  final String actor;
  final String actorInitial;
  final String createdAt;
}

/// One filter chip.
class ActivityContributor {
  const ActivityContributor({required this.id, required this.email, required this.name, required this.initial, required this.count});

  final String id;
  final String email;
  final String name;
  final String initial;
  final int count;
}

class ActivityPage {
  const ActivityPage({
    required this.activities,
    required this.contributors,
    required this.page,
    required this.lastPage,
    required this.total,
    required this.hasMore,
  });

  final List<ActivityEntry> activities;
  final List<ActivityContributor> contributors;
  final int page;
  final int lastPage;
  final int total;
  final bool hasMore;
}

String _text(Object? v) => v == null ? '' : '$v'.trim();

String _firstText(Object? source, List<String> keys) {
  if (source is! Map) return '';
  for (final key in keys) {
    final value = _text(source[key]);
    if (value.isNotEmpty) return value;
  }
  return '';
}

int _num(Object? v, int fallback) => v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? fallback);

const _actionKeys = ['event', 'action', 'type', 'activity_type'];
const _descriptionKeys = ['description', 'message', 'details', 'detail', 'summary'];
const _timeKeys = ['created_at', 'createdAt', 'timestamp', 'occurred_at', 'logged_at'];
const _emailKeys = ['actor_email', 'user_email', 'email'];
const _nameKeys = ['name', 'full_name', 'display_name', 'username'];

/// "axel.woxelo@gmail.com" → "Axel Woxelo".
String _nameFromEmail(String email) {
  final local = email.split('@').first;
  return local
      .split(RegExp(r'[._-]+'))
      .where((p) => p.isNotEmpty)
      .map((p) => p[0].toUpperCase() + p.substring(1))
      .join(' ');
}

ActivityEntry _normalizeActivity(Map item, int index, int page) {
  final action = _firstText(item, _actionKeys);
  final description = _firstText(item, _descriptionKeys);
  final actorEmail = _firstText(item, _emailKeys).isNotEmpty ? _firstText(item, _emailKeys) : _firstText(item['user'], ['email']);
  final actorName = _firstText(item['user'], _nameKeys);
  final id = _text(item['id']).isNotEmpty ? _text(item['id']) : _text(item['uuid']);
  return ActivityEntry(
    id: id.isNotEmpty ? id : 'activity-$page-$index',
    action: action,
    description: description.isNotEmpty && description != action ? description : '',
    subject: _text(item['subject_label']),
    actorId: _text(item['user_id']).isNotEmpty ? _text(item['user_id']) : _text(item['user'] is Map ? (item['user'] as Map)['id'] : null),
    actorEmail: actorEmail,
    actor: actorName.isNotEmpty ? actorName : _nameFromEmail(actorEmail),
    actorInitial: _text(item['actor_initial']),
    createdAt: _firstText(item, _timeKeys),
  );
}

ActivityContributor _normalizeContributor(Map item, int index, List<ActivityEntry> rows) {
  final userId = _text(item['user_id']);
  final email = _firstText(item, _emailKeys);
  final match = rows
      .where((r) => (userId.isNotEmpty && r.actorId == userId) || (email.isNotEmpty && r.actorEmail == email))
      .firstOrNull;
  final fromEmail = _nameFromEmail(email);
  return ActivityContributor(
    id: userId.isNotEmpty ? userId : (email.isNotEmpty ? email : 'contributor-$index'),
    email: email,
    name: (match?.actor ?? '').isNotEmpty ? match!.actor : (fromEmail.isNotEmpty ? fromEmail : (email.isNotEmpty ? email : 'Unknown'.tr)),
    initial: _text(item['actor_initial']).isNotEmpty ? _text(item['actor_initial']) : (match?.actorInitial ?? ''),
    count: _num(item['actions'], 0),
  );
}

Object? _at(Object? m, String key) => m is Map ? m[key] : null;

/// `logs.data` is the documented location; the rest are narrow fallbacks.
/// `contributors` is never a row source.
List? _findRows(Object? result) {
  for (final c in [
    _at(_at(result, 'logs'), 'data'),
    _at(result, 'logs'),
    _at(_at(_at(result, 'data'), 'logs'), 'data'),
    _at(_at(result, 'activities'), 'data'),
    _at(result, 'activities'),
    _at(_at(result, 'data'), 'data'),
    _at(result, 'data'),
    result,
  ]) {
    if (c is List) return c;
  }
  return null;
}

Map _findMeta(Object? result) {
  for (final c in [_at(result, 'logs'), _at(result, 'meta'), _at(_at(result, 'data'), 'logs'), _at(result, 'data'), result]) {
    if (c is Map && (c.containsKey('current_page') || c.containsKey('last_page') || c.containsKey('total'))) return c;
  }
  return const {};
}

/// GET /projects-activity-log/{project}/activity?page&per_page.
/// `{project}` is the numeric project id, not the slug.
class ActivityLogApi {
  ActivityLogApi(this._client);

  final ApiClient _client;

  Future<ActivityPage> load(Object projectId, {int page = 1, int perPage = activitiesPerPage}) async {
    final result = await _client.get(
      '/projects-activity-log/${Uri.encodeComponent('$projectId')}/activity',
      query: {'page': page, 'per_page': perPage},
      fallback: 'Failed to load activity'.tr,
    );
    return parseActivityPage(result, page: page, perPage: perPage);
  }
}

/// loadActivities' reading of one answer.
ActivityPage parseActivityPage(Object? result, {int page = 1, int perPage = activitiesPerPage}) {
  final rows = _findRows(result);
  if (rows == null) {
    return ActivityPage(activities: const [], contributors: const [], page: page, lastPage: 0, total: 0, hasMore: false);
  }
  final activities = [
    for (final (i, item) in rows.indexed)
      if (item is Map) _normalizeActivity(item, i, page),
  ];
  final rawContributors = _at(result, 'contributors');
  final contributors = [
    if (rawContributors is List)
      for (final (i, item) in rawContributors.indexed)
        if (item is Map) _normalizeContributor(item, i, activities),
  ];
  final meta = _findMeta(result);
  final currentPage = _num(meta['current_page'], page);
  final lastPage = _num(meta['last_page'], 0);
  final total = _num(meta['total'], activities.length);
  return ActivityPage(
    activities: activities,
    contributors: contributors,
    page: currentPage,
    lastPage: lastPage,
    total: total,
    hasMore: lastPage > 0 ? currentPage < lastPage : activities.length >= perPage,
  );
}

final activityLogApiProvider = Provider<ActivityLogApi>((ref) => ActivityLogApi(ref.watch(apiClientProvider)));

// ── builder-settings/activityFields.js ──────────────────────────────────────

enum _Tone { green, amber, red, blue, indigo, violet, gray }

/// First match wins: "unpublish" before "publish", generic verbs last.
final _actionStyles = <(RegExp, IconData, _Tone)>[
  (RegExp(r'unpublish|offline|taken?[ _-]?down|revert'), LucideIcons.cloudOff, _Tone.amber),
  (RegExp(r'publish|went[ _-]?live|deploy|release'), LucideIcons.rocket, _Tone.green),
  (RegExp(r'delete|remove|destroy|trash'), LucideIcons.trash2, _Tone.red),
  (RegExp(r'domain|dns|nameserver|ssl'), LucideIcons.globe, _Tone.indigo),
  (RegExp(r'seo|meta|sitemap|tracking|pixel|analytic'), LucideIcons.search, _Tone.violet),
  (RegExp(r'integration|connect|disconnect|webhook|api[ _-]?key'), LucideIcons.workflow, _Tone.violet),
  (RegExp(r'favicon|image|media|logo|upload|gallery'), LucideIcons.image, _Tone.blue),
  (RegExp(r'user|member|invite|role|permission|login|logout|sign[ _-]?in'), LucideIcons.userRound, _Tone.gray),
  (RegExp(r'page|section|content|generate|\bai\b|template'), LucideIcons.fileText, _Tone.blue),
  (RegExp(r'create|add|new|duplicate|clone'), LucideIcons.plus, _Tone.green),
  (RegExp(r'update|edit|change|save|rename|modif'), LucideIcons.pencil, _Tone.blue),
];

(IconData, _Tone) _styleOf(ActivityEntry a) {
  final haystack = [a.action, a.subject, a.description].where((s) => s.isNotEmpty).join(' ').toLowerCase();
  for (final (match, icon, tone) in _actionStyles) {
    if (match.hasMatch(haystack)) return (icon, tone);
  }
  return (LucideIcons.activity, _Tone.gray);
}

/// TONE_CLASSES: (background, border, icon) for light or dark.
(Color, Color, Color) _toneColors(_Tone tone, bool dark) {
  (Color, Color, Color) ramp(int c50, int c100, int c600, int c400, int c900) => dark
      ? (Color(c900).withValues(alpha: .2), Color(c900).withValues(alpha: .4), Color(c400))
      : (Color(c50), Color(c100), Color(c600));
  return switch (tone) {
    _Tone.green => ramp(0xFFF0FDF4, 0xFFDCFCE7, 0xFF16A34A, 0xFF4ADE80, 0xFF14532D),
    _Tone.amber => ramp(0xFFFFFBEB, 0xFFFEF3C7, 0xFFD97706, 0xFFFBBF24, 0xFF78350F),
    _Tone.red => ramp(0xFFFEF2F2, 0xFFFEE2E2, 0xFFDC2626, 0xFFF87171, 0xFF7F1D1D),
    _Tone.blue => ramp(0xFFEFF6FF, 0xFFDBEAFE, 0xFF2563EB, 0xFF60A5FA, 0xFF1E3A8A),
    _Tone.indigo => ramp(0xFFEEF2FF, 0xFFE0E7FF, 0xFF4F46E5, 0xFF818CF8, 0xFF312E81),
    _Tone.violet => ramp(0xFFF5F3FF, 0xFFEDE9FE, 0xFF7C3AED, 0xFFA78BFA, 0xFF4C1D95),
    _Tone.gray => dark ? (Tw.gray800, Tw.gray700, Tw.gray400) : (Tw.gray50, Tw.gray200, Tw.gray500),
  };
}

String _sentenceCase(String v) {
  final t = v.trim();
  return t.isEmpty ? '' : t[0].toUpperCase() + t.substring(1);
}

/// `website_published` → `Website published`.
String humanizeAction(String action) => _sentenceCase(action.replaceAll(RegExp(r'[._-]+'), ' ').replaceAll(RegExp(r'\s+'), ' '));

/// describeActivity: the API's prose description is the headline; without
/// one, the humanised event with the subject under it.
({String title, String detail}) describeActivity(ActivityEntry a) {
  final description = _sentenceCase(a.description);
  if (description.isNotEmpty) return (title: description, detail: '');
  final action = humanizeAction(a.action);
  if (action.isNotEmpty) return (title: action, detail: _sentenceCase(a.subject));
  return (title: 'Activity recorded'.tr, detail: '');
}

/// `Intl.RelativeTimeFormat(undefined, { numeric: 'auto' })`.
String formatRelativeTime(String value, {DateTime? now}) {
  final date = parsePanelDate(value);
  if (date == null) return '';
  final diff = date.difference(now ?? DateTime.now()).inMilliseconds;
  final distance = diff.abs();
  if (distance < 45000) return 'just now'.tr;
  const units = [
    ('year', 31536000000),
    ('month', 2592000000),
    ('week', 604800000),
    ('day', 86400000),
    ('hour', 3600000),
    ('minute', 60000),
  ];
  for (final (unit, step) in units) {
    if (distance >= step) {
      final n = (diff / step).round();
      if (unit == 'day' && n == -1) return 'yesterday'.tr;
      if (unit == 'day' && n == 1) return 'tomorrow'.tr;
      if (n == -1 && unit != 'hour' && unit != 'minute') return _lastOrNext(unit, last: true);
      if (n == 1 && unit != 'hour' && unit != 'minute') return _lastOrNext(unit, last: false);
      return _relativeCount(unit, n.abs(), past: n < 0);
    }
  }
  return 'just now'.tr;
}

/// "last week" / "next week", one whole string per unit.
String _lastOrNext(String unit, {required bool last}) => switch (unit) {
  'year' => last ? 'last year'.tr : 'next year'.tr,
  'month' => last ? 'last month'.tr : 'next month'.tr,
  'week' => last ? 'last week'.tr : 'next week'.tr,
  _ => last ? 'yesterday'.tr : 'tomorrow'.tr,
};

/// "3 hours ago" / "in 3 hours", one whole string per unit and number.
String _relativeCount(String unit, int n, {required bool past}) {
  final v = {'n': n};
  final one = n == 1;
  return switch (unit) {
    'year' => past
        ? (one ? '1 year ago'.tr : '{n} years ago'.trf(v))
        : (one ? 'in 1 year'.tr : 'in {n} years'.trf(v)),
    'month' => past
        ? (one ? '1 month ago'.tr : '{n} months ago'.trf(v))
        : (one ? 'in 1 month'.tr : 'in {n} months'.trf(v)),
    'week' => past
        ? (one ? '1 week ago'.tr : '{n} weeks ago'.trf(v))
        : (one ? 'in 1 week'.tr : 'in {n} weeks'.trf(v)),
    'day' => past
        ? (one ? '1 day ago'.tr : '{n} days ago'.trf(v))
        : (one ? 'in 1 day'.tr : 'in {n} days'.trf(v)),
    'hour' => past
        ? (one ? '1 hour ago'.tr : '{n} hours ago'.trf(v))
        : (one ? 'in 1 hour'.tr : 'in {n} hours'.trf(v)),
    _ => past
        ? (one ? '1 minute ago'.tr : '{n} minutes ago'.trf(v))
        : (one ? 'in 1 minute'.tr : 'in {n} minutes'.trf(v)),
  };
}

String formatClockTime(String value) {
  final date = parsePanelDate(value);
  return date == null ? '' : DateFormat.jm().format(date);
}

/// "Today", "Yesterday", or "Tue, Jul 28" (with the year when not this one).
/// Rows with no usable time collect under "Earlier".
String formatDayLabel(String value, {DateTime? now}) {
  final date = parsePanelDate(value);
  if (date == null) return 'Earlier'.tr;
  final today = now ?? DateTime.now();
  final days = DateTime(today.year, today.month, today.day).difference(DateTime(date.year, date.month, date.day)).inHours / 24;
  if (days.round() == 0) return 'Today'.tr;
  if (days.round() == 1) return 'Yesterday'.tr;
  return DateFormat(date.year == today.year ? 'EEE, MMM d' : 'EEE, MMM d, y').format(date);
}

/// Day buckets in arrival order (the feed is newest first).
List<({String label, List<ActivityEntry> items})> groupActivitiesByDay(List<ActivityEntry> activities) {
  final groups = <({String label, List<ActivityEntry> items})>[];
  for (final a in activities) {
    final label = formatDayLabel(a.createdAt);
    final group = groups.where((g) => g.label == label).firstOrNull;
    if (group == null) {
      groups.add((label: label, items: [a]));
    } else {
      group.items.add(a);
    }
  }
  return groups;
}

/// ui/Avatar.jsx initialsFrom.
String initialsFrom(String name, String email) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.length >= 2) return (words[0][0] + words[1][0]).toUpperCase();
  if (words.length == 1) return words[0][0].toUpperCase();
  final address = email.trim();
  return address.isNotEmpty ? address[0].toUpperCase() : 'U';
}

// ── ActivityLogsSection.jsx + useSiteActivities.js ──────────────────────────

/// react-site/ReactBuilderHeader.jsx ReactActivityPanel →
/// builder-settings/ActivityLogsSection.jsx: a newest-first timeline of
/// everything that happened to the project, grouped by day, 20 at a time,
/// optionally narrowed (on the client) to one contributor. Keyed by the
/// project id, not the slug.
class ReactActivityPanel extends ConsumerStatefulWidget {
  const ReactActivityPanel({super.key, required this.panel, this.projectId});

  final BuilderPanelContext panel;

  /// Defaults to the record's `project_id`.
  final Object? projectId;

  @override
  ConsumerState<ReactActivityPanel> createState() => _ReactActivityPanelState();
}

class _ReactActivityPanelState extends ConsumerState<ReactActivityPanel> {
  List<ActivityEntry> _activities = [];
  bool _loading = true;
  bool _loadingMore = false;
  String _loadError = '';
  int _page = 1;
  bool _hasMore = false;
  int _total = 0;
  List<ActivityContributor> _contributors = [];

  /// '' = everyone.
  String _active = '';
  int _loadToken = 0;

  Object? get _projectId {
    final id = widget.projectId ?? widget.panel.site.projectId;
    return id == null || '$id'.isEmpty ? null : id;
  }

  @override
  void initState() {
    super.initState();
    _loadFirst();
  }

  static String _message(Object e, String fallback) {
    final m = panelErrorMessage(e, fallback);
    return m.isEmpty ? fallback : m;
  }

  Future<void> _loadFirst() async {
    final token = ++_loadToken;
    setState(() {
      _loading = true;
      _loadError = '';
    });
    final projectId = _projectId;
    if (projectId == null) {
      setState(() {
        _loadError = 'This site isn’t linked to a project yet. Reload the site and try again.'.tr;
        _activities = [];
        _contributors = [];
        _loading = false;
      });
      return;
    }
    try {
      final result = await ref.read(activityLogApiProvider).load(projectId, page: 1);
      if (!mounted || token != _loadToken) return;
      setState(() {
        _activities = result.activities;
        _contributors = result.contributors;
        _page = result.page < 1 ? 1 : result.page;
        _hasMore = result.hasMore;
        _total = result.total;
        _loading = false;
        _dropStaleChip();
      });
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _loadError = _message(e, 'Could not load this site’s activity.'.tr);
        _activities = [];
        _contributors = [];
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final projectId = _projectId;
    if (_loading || _loadingMore || !_hasMore || projectId == null) return;
    setState(() {
      _loadingMore = true;
      _loadError = '';
    });
    try {
      final result = await ref.read(activityLogApiProvider).load(projectId, page: _page + 1);
      if (!mounted) return;
      // An endpoint that ignores `page` would otherwise re-append page 1 forever.
      final seen = {for (final a in _activities) a.id};
      final fresh = result.activities.where((a) => !seen.contains(a.id)).toList();
      setState(() {
        _loadingMore = false;
        _activities = [..._activities, ...fresh];
        _page = _page + 1 > result.page ? _page + 1 : result.page;
        _hasMore = fresh.isNotEmpty && result.hasMore;
        if (result.total > 0) _total = result.total;
        if (result.contributors.isNotEmpty) _contributors = result.contributors;
        _dropStaleChip();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _loadError = _message(e, 'Could not load more activity.'.tr);
      });
    }
  }

  void _refresh() {
    _page = 1;
    _hasMore = false;
    _loadFirst();
  }

  /// A chip no longer in the summary would filter every row away.
  void _dropStaleChip() {
    if (_active.isEmpty || _contributors.isEmpty) return;
    if (!_contributors.any((p) => p.id == _active)) _active = '';
  }

  ActivityContributor? get _selected => _active.isEmpty ? null : _contributors.where((p) => p.id == _active).firstOrNull;

  List<ActivityEntry> get _visible {
    if (_active.isEmpty) return _activities;
    final key = _active.toLowerCase();
    return _activities.where((a) => a.actorId.toLowerCase() == key || a.actorEmail.toLowerCase() == key).toList();
  }

  String _summary(int visible) {
    if (_loading) return 'Loading activity…'.tr;
    final s = _selected;
    if (s != null) {
      if (s.count > visible) {
        return 'Showing {visible} of {count} by {name}'.trf({'visible': visible, 'count': s.count, 'name': s.name});
      }
      return visible == 1
          ? '1 entry by {name}'.trf({'name': s.name})
          : '{n} entries by {name}'.trf({'n': visible, 'name': s.name});
    }
    final loaded = _activities.length;
    if (_total > loaded) return 'Showing {loaded} of {total}'.trf({'loaded': loaded, 'total': _total});
    return loaded == 1 ? '1 entry'.tr : '{n} entries'.trf({'n': loaded});
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final visible = _visible;
    final groups = groupActivitiesByDay(visible);
    final isEmpty = !_loading && _loadError.isEmpty && visible.isEmpty;
    final controlsOff = _loading || _loadingMore;

    return PanelBody(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Activity'.tr.toUpperCase(), style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500).copyWith(letterSpacing: .6)),
        const SizedBox(height: 4),
        Text('Everything that has happened to this project, newest first.'.tr,
            style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
        const SizedBox(height: 16),

        // ── Toolbar ──
        Row(children: [
          Expanded(child: Text(_summary(visible.length), style: twText(12, color: dark ? Tw.gray500 : Tw.gray400))),
          const SizedBox(width: 12),
          TwButton(
            onTap: controlsOff ? null : _refresh,
            tooltip: 'Reload activity'.tr,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            border: dark ? Tw.gray700 : Tw.gray200,
            hoverColor: dark ? Tw.gray800 : Tw.gray50,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _loading
                  ? SpinIcon(icon: LucideIcons.refreshCw, size: 14, color: dark ? Tw.gray300 : Tw.gray600)
                  : Icon(LucideIcons.refreshCw, size: 14, color: dark ? Tw.gray300 : Tw.gray600),
              const SizedBox(width: 6),
              Text('Refresh'.tr, style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
            ]),
          ),
        ]),
        const SizedBox(height: 20),

        if (_contributors.isNotEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _Chip(label: 'Everyone'.tr, active: _active.isEmpty, onTap: controlsOff ? null : () => setState(() => _active = '')),
              for (final person in _contributors) ...[
                const SizedBox(width: 8),
                _Chip(
                  label: person.name,
                  tooltip: person.email.isNotEmpty ? person.email : person.name,
                  initial: person.initial.isNotEmpty ? person.initial : initialsFrom(person.name, person.email),
                  count: person.count,
                  active: _active == person.id,
                  onTap: controlsOff ? null : () => setState(() => _active = person.id),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 20),
        ],

        if (_loadError.isNotEmpty) ...[
          _ErrorBox(message: _loadError, onRetry: _refresh),
          const SizedBox(height: 20),
        ],

        if (_loading) const _Skeleton(),

        if (isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Column(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: dark ? Tw.gray800.withValues(alpha: .6) : Tw.gray50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
                ),
                child: Icon(LucideIcons.history, size: 24, color: dark ? Tw.gray500 : Tw.gray400),
              ),
              const SizedBox(height: 16),
              Text(_active.isNotEmpty ? 'Nothing from this person yet'.tr : 'No activity yet'.tr,
                  textAlign: TextAlign.center,
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  _active.isNotEmpty
                      ? (_hasMore
                          ? 'None of their entries are on the pages loaded so far. Load more below, or pick “Everyone” for the full timeline.'.tr
                          : 'They have not made any changes to this project yet. Pick “Everyone” to see the full timeline.'.tr)
                      : 'Changes to this project — publishing, page edits, domain and SEO updates — will appear here as they happen.'.tr,
                  textAlign: TextAlign.center,
                  style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5),
                ),
              ),
            ]),
          ),

        if (!_loading && groups.isNotEmpty)
          for (final (gi, group) in groups.indexed) ...[
            if (gi > 0) const SizedBox(height: 24),
            Text(group.label.toUpperCase(),
                style: twText(11, weight: FontWeight.w600, color: dark ? Tw.gray500 : Tw.gray400).copyWith(letterSpacing: .8)),
            const SizedBox(height: 12),
            for (final (i, a) in group.items.indexed) _ActivityRow(activity: a, last: i == group.items.length - 1),
          ],

        if (!_loading && _hasMore) ...[
          const SizedBox(height: 8),
          TwButton(
            onTap: _loadingMore ? null : _loadMore,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            alignment: Alignment.center,
            border: dark ? Tw.gray800 : Tw.gray200,
            hoverColor: dark ? Tw.gray800.withValues(alpha: .5) : Tw.gray50,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_loadingMore) ...[
                SpinIcon(size: 16, color: dark ? Tw.gray300 : Tw.gray600),
                const SizedBox(width: 8),
              ],
              Text(_loadingMore ? 'Loading…'.tr : 'Load more'.tr,
                  style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.active, required this.onTap, this.initial, this.count = 0, this.tooltip});

  final String label;
  final bool active;
  final VoidCallback? onTap;
  final String? initial;
  final int count;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = active ? (dark ? Tw.blue300 : Tw.blue700) : (dark ? Tw.gray300 : Tw.gray600);
    return TwButton(
      onTap: onTap,
      tooltip: tooltip,
      radius: 999,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: active ? (dark ? Tw.blue900.withValues(alpha: .2) : Tw.blue50) : (dark ? Tw.gray900 : Tw.white),
      border: active ? (dark ? Tw.blue900.withValues(alpha: .5) : const Color(0xFFBFDBFE)) : (dark ? Tw.gray700 : Tw.gray200),
      hoverColor: active ? null : (dark ? Tw.gray800 : Tw.gray50),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (initial != null) ...[
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: Tw.primary600, shape: BoxShape.circle),
            child: Text(initial!, style: twText(10, weight: FontWeight.w600, color: Tw.white, lineHeight: 12)),
          ),
          const SizedBox(width: 6),
        ],
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 144),
          child: Text(label, overflow: TextOverflow.ellipsis, style: twText(12, weight: FontWeight.w500, color: fg)),
        ),
        if (count > 0) ...[
          const SizedBox(width: 6),
          Text('$count', style: twText(10, color: fg.withValues(alpha: .6))),
        ],
      ]),
    );
  }
}

/// SettingsUI.jsx ErrorBox with its Try again link.
class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = dark ? Tw.red300 : Tw.red700;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.red900.withValues(alpha: .4) : Tw.red200),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(LucideIcons.circleAlert, size: 16, color: dark ? Tw.red400 : Tw.red500),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('$message ', style: twText(12, color: fg)),
            TwButton(
              onTap: onRetry,
              child: Text('Try again'.tr,
                  style: twText(12, weight: FontWeight.w600, color: fg, decoration: TextDecoration.underline)),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Placeholder rows shaped like the timeline.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final fill = context.isDark ? Tw.gray800 : Tw.gray100;
    Widget bar(double f) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: f,
      child: Container(height: 10, decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(4))),
    );
    return Column(children: [
      for (var i = 0; i < 5; i++)
        Padding(
          padding: EdgeInsets.only(bottom: i < 4 ? 16 : 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 32, height: 32, decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(8))),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Column(children: [bar(.4), const SizedBox(height: 8), bar(.8)]),
              ),
            ),
          ]),
        ),
    ]);
  }
}

/// One timeline entry, with the rail to the next.
class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.activity, required this.last});

  final ActivityEntry activity;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (icon, tone) = _styleOf(activity);
    final (bg, edge, fg) = _toneColors(tone, dark);
    final (:title, :detail) = describeActivity(activity);
    final clock = formatClockTime(activity.createdAt);
    final relative = formatRelativeTime(activity.createdAt);
    final faint = dark ? Tw.gray500 : Tw.gray400;

    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 32,
          child: Column(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: edge)),
              child: Icon(icon, size: 16, color: fg),
            ),
            if (!last) Expanded(child: Container(width: 1, margin: const EdgeInsets.only(top: 4), color: dark ? Tw.gray800 : Tw.gray200)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: 2, bottom: last ? 0 : 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(title, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900))),
                if (clock.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Tooltip(
                    message: formatPanelDateOrBlank(activity.createdAt),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(clock, style: twText(11, color: faint)),
                    ),
                  ),
                ],
              ]),
              if (detail.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(detail, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5)),
                ),
              if (activity.actor.isNotEmpty || relative.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (activity.actor.isNotEmpty)
                      Tooltip(
                        message: activity.actorEmail.isEmpty ? activity.actor : activity.actorEmail,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(LucideIcons.userRound, size: 12, color: faint),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(activity.actor, overflow: TextOverflow.ellipsis, style: twText(11, color: faint)),
                          ),
                        ]),
                      ),
                    if (activity.actor.isNotEmpty && relative.isNotEmpty) Text('·', style: twText(11, color: faint)),
                    if (relative.isNotEmpty) Text(relative, style: twText(11, color: faint)),
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
