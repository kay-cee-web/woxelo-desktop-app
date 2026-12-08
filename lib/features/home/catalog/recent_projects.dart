import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../auth/auth_controller.dart';
import '../../projects/widgets/react_project_card.dart';
import '../../shell/data/shell_data.dart';

/// cards/useRecentProjects.js and the `history.fetch` half of
/// builder-launcher/builderCatalog.js, for the four React builder modes.

/// CONTINUE_PROJECT_COUNT in HomeView: how many projects the "continue where
/// you left off" card can switch between.
const continueProjectCount = 5;

/// HISTORY_LIMIT in useBuilderCatalog: 3 rows of 3.
const historyLimit = 9;

/// How many /projects rows to rank before slicing — the endpoint has no sort.
const _candidateRows = 40;

/// REACT_LISTS in useRecentProjects: each React kind's own list, since
/// /projects lists them with no slug, no preview and a wrong type.
const _reactLists = [
  (root: '/react-sites', key: 'sites', type: reactSiteType),
  (root: '/react-apps', key: 'sites', type: reactAppType),
  (root: '/react-funnels', key: 'funnels', type: reactFunnelType),
  (root: '/app-converters', key: 'apps', type: reactConverterType),
];

List<Map> _rows(Object? data, String key) {
  final rows = data is Map ? data[key] : null;
  return rows is List ? rows.whereType<Map>().toList() : const [];
}

/// fetchRecentProjects(limit): React lists plus /projects, kind-blind, newest
/// touched first. A React list failing on its own only leaves that kind as
/// /projects described it.
Future<List<CardProject>> fetchRecentProjects(ApiClient api, int limit) async {
  final data = await api.get('/projects',
      query: {'page': 1, 'per_page': _candidateRows, '_t': DateTime.now().millisecondsSinceEpoch},
      fallback: 'Could not load recent projects.'.tr);
  Object? list;
  if (data is Map) {
    final inner = data['data'];
    list = data['projects'] ?? (inner is Map ? inner['data'] : inner);
  }
  final rows = (list is List ? list.whereType<Map>() : const <Map>[]).map(CardProject.fromProjectsRow).toList();

  // The converter's list sends no preview and the web reads each app for one;
  // the desktop cannot draw a preview yet, so that per-app read is skipped.
  final react = await Future.wait(_reactLists.map((l) async {
    try {
      return _rows(await api.get(l.root), l.key).map((r) => CardProject.recentReact(l.type, r)).toList();
    } catch (_) {
      return const <CardProject>[];
    }
  }));
  final reactRows = react.expand((r) => r).toList();
  final reactIds = reactRows.map((r) => r.id).toSet();

  int touched(CardProject p) => p.touched?.millisecondsSinceEpoch ?? 0;
  final all = [...reactRows, ...rows.where((r) => !reactIds.contains(r.id))]
    ..sort((a, b) => touched(b).compareTo(touched(a)));
  return all.take(limit).toList();
}

/// useRecentProjects({limit}). Reloads when the account or the active
/// workspace changes. A failure reads as "nothing to continue", as on the web.
final recentProjectsProvider = FutureProvider.family<List<CardProject>, int>(
  (ref, limit) async {
    ref.watch(authControllerProvider.select((s) => s.value?.email));
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    try {
      return await fetchRecentProjects(ref.read(apiClientProvider), limit);
    } catch (_) {
      return const [];
    }
  },
  retry: (_, _) => null,
);

/// A mode's "Recent Project" rows — catalogFor(mode).history.fetch + toCard,
/// sliced to [historyLimit]. Throws the web's message on failure.
Future<List<CardProject>> fetchModeHistory(ApiClient api, String mode) async {
  try {
    final rows = switch (mode) {
      'reactMobile' => _rows(await api.get('/react-apps'), 'sites').map(CardProject.reactApp),
      'funnel' => _rows(await api.get('/react-funnels'), 'funnels').map((r) => CardProject.reactWeb(reactFunnelType, r)),
      'reactConverter' => _rows(await api.get('/app-converters'), 'apps').map(CardProject.reactConverter),
      _ => _rows(await api.get('/react-sites'), 'sites').map((r) => CardProject.reactWeb(reactSiteType, r)),
    };
    return rows.take(historyLimit).toList();
  } catch (_) {
    throw const HistoryLoadError();
  }
}

class HistoryLoadError implements Exception {
  const HistoryLoadError();

  @override
  String toString() => 'Failed to load projects. Please try again.'.tr;
}

/// useBuilderCatalog(mode)'s history stream. `ref.invalidate` it to reload
/// (Refresh, Retry, after a delete).
final modeHistoryProvider = FutureProvider.family<List<CardProject>, String>(
  (ref, mode) {
    ref.watch(authControllerProvider.select((s) => s.value?.email));
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    return fetchModeHistory(ref.read(apiClientProvider), mode);
  },
  retry: (_, _) => null,
);

/// The `emptyHistory` line each React mode declares in builderCatalog.js.
String emptyHistoryFor(String mode) => switch (mode) {
      'reactMobile' => 'Your recently created React mobile apps will appear here.'.tr,
      'funnel' => 'Your recently created funnels will appear here.'.tr,
      'reactConverter' => 'Websites you convert into apps will appear here.'.tr,
      _ => 'Your recently created React websites will appear here.'.tr,
    };
