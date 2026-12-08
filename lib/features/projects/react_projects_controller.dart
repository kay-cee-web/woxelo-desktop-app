import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../auth/auth_controller.dart';
import '../shell/data/shell_data.dart';
import 'widgets/react_project_card.dart';

/// The data behind react-projects/page.jsx: websites, mobile apps, funnels and
/// converted apps, each from its own backend so one failing still shows the
/// rest.
class ReactProjectsLoad {
  const ReactProjectsLoad({required this.cards, this.errors = const []});

  final List<CardProject> cards;
  final List<String> errors;
}

class ReactProjectsController extends AsyncNotifier<ReactProjectsLoad> {
  /// POLL_MS: stays current while something is building.
  static const _pollEvery = Duration(seconds: 5);
  Timer? _poll;

  ApiClient get _api => ref.read(apiClientProvider);

  @override
  Future<ReactProjectsLoad> build() async {
    ref.watch(authControllerProvider.select((s) => s.value?.email));
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    ref.onDispose(() => _poll?.cancel());
    final load = await _load();
    _schedulePoll(load);
    return load;
  }

  Future<ReactProjectsLoad> _load() async {
    Future<List<CardProject>> list(String root, String key, CardProject Function(Map) toCard) async {
      final data = await _api.get(root, fallback: 'Could not load your React projects.'.tr);
      final body = data is Map && data[key] == null && data['data'] is Map ? data['data'] : data;
      final rows = body is Map ? body[key] : null;
      return rows is List ? rows.whereType<Map>().map(toCard).toList() : const [];
    }

    Future<({List<CardProject> cards, String? error})> settle(Future<List<CardProject>> job) async {
      try {
        return (cards: await job, error: null);
      } on ApiException catch (e) {
        return (cards: const <CardProject>[], error: e.message);
      }
    }

    final results = await Future.wait([
      settle(list('/react-sites', 'sites', (j) => CardProject.reactWeb(reactSiteType, j))),
      settle(list('/react-apps', 'sites', CardProject.reactApp)),
      settle(list('/react-funnels', 'funnels', (j) => CardProject.reactWeb(reactFunnelType, j))),
      settle(list('/app-converters', 'apps', CardProject.reactConverter)),
    ]);
    return ReactProjectsLoad(
      cards: [for (final r in results) ...r.cards],
      errors: [for (final r in results) if (r.error != null) r.error!],
    );
  }

  /// Refresh: returns the error messages so the page can toast them.
  Future<List<String>> refresh() async {
    final load = await _load();
    state = AsyncData(load);
    _schedulePoll(load);
    return load.errors;
  }

  void _schedulePoll(ReactProjectsLoad load) {
    _poll?.cancel();
    if (!load.cards.any((c) => cardStatusOf(c) == CardStatus.building)) return;
    // A dropped poll is not a failure worth reporting: the next one retries.
    _poll = Timer(_pollEvery, () async {
      try {
        final next = await _load();
        state = AsyncData(next);
        _schedulePoll(next);
      } catch (_) {
        _schedulePoll(load);
      }
    });
  }

  void removed(CardProject project) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(ReactProjectsLoad(
      cards: current.cards.where((c) => !(c.type == project.type && c.slug == project.slug)).toList(),
      errors: current.errors,
    ));
  }
}

final reactProjectsProvider =
    AsyncNotifierProvider<ReactProjectsController, ReactProjectsLoad>(ReactProjectsController.new);

/// REVENUE_DAYS.
const revenueDays = 30;

/// funnelRevenue(): each funnel's /stats over 30 days, one total per currency.
/// Keyed by the funnel slugs, so it is only re-read when the set changes.
final funnelRevenueProvider = FutureProvider.family<String, String>((ref, slugsKey) async {
  final api = ref.read(apiClientProvider);
  final slugs = slugsKey.isEmpty ? const <String>[] : slugsKey.split(',');
  final byCurrency = <String, num>{};
  await Future.wait(slugs.map((slug) async {
    try {
      final data = await api.get('/react-funnels/${Uri.encodeComponent(slug)}/stats', query: {'days': revenueDays});
      final totals = data is Map ? data['totals'] : null;
      if (totals is! Map) return;
      final currency = '${totals['currency'] ?? 'USD'}';
      byCurrency[currency] = (byCurrency[currency] ?? 0) + (num.tryParse('${totals['revenue']}') ?? 0);
    } catch (_) {}
  }));
  if (byCurrency.isEmpty) return money(0, 'USD');
  return byCurrency.entries.map((e) => money(e.value, e.key)).join(' · ');
});

/// "$0" and "$120", but "$19.50".
String money(num amount, String currency) {
  try {
    final whole = amount == amount.roundToDouble();
    return NumberFormat.simpleCurrency(name: currency, decimalDigits: whole ? 0 : 2).format(amount);
  } catch (_) {
    return '$amount $currency';
  }
}
