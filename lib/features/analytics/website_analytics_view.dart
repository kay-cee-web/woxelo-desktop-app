import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, showWoxeloDialog, twText;
import 'analytics_api.dart';
import 'analytics_metric_card.dart';
import 'analytics_modals.dart';
import 'analytics_shared.dart';
import 'platform_data.dart';

/// analytics/WebsiteAnalyticsView.jsx: the whole analytics screen for one
/// project — four metric cards over a 24h/7d/30d range switch, then the
/// platform data table and its activity chart.
///
/// Data comes from project-statistics (the four headline numbers, every range
/// bucket in one response, so the range switch never refetches) and
/// platform-data (orders / users / reviews / …), plus project-statistic-details
/// on demand when a card is drilled into.
///
/// [drawer] is the web's `variant="drawer"` (Site Settings → Website Analytics
/// in the AI editor): a caption instead of the title and at most two columns.

/// Maps a card (plus the selected range) onto the details endpoint's
/// arguments. `label` is the modal heading (English; translated when shown).
const cardConfig = {
  'visitors_today': (label: /*tr*/ 'Total Visitors — Today', dataType: 'visitor', timeRange: 'today'),
  'visitors_week': (label: /*tr*/ 'Total Visitors — This Week', dataType: 'visitor', timeRange: 'week'),
  'visitors_month': (label: /*tr*/ 'Total Visitors — This Month', dataType: 'visitor', timeRange: 'month'),
  'online': (label: /*tr*/ 'Online Visitors', dataType: 'online', timeRange: 'today'),
  'pageviews_today': (label: /*tr*/ 'Page Views — Today', dataType: 'page_view', timeRange: 'today'),
  'pageviews_week': (label: /*tr*/ 'Page Views — This Week', dataType: 'page_view', timeRange: 'week'),
  'pageviews_month': (label: /*tr*/ 'Page Views — This Month', dataType: 'page_view', timeRange: 'month'),
  'traffic': (label: /*tr*/ 'Traffic Sources', dataType: 'traffic_source', timeRange: 'month'),
};

typedef AnalyticsToast = void Function(String message, {bool error});

class WebsiteAnalyticsView extends ConsumerStatefulWidget {
  const WebsiteAnalyticsView({
    super.key,
    required this.projectId,
    this.projectType = '—',
    this.drawer = false,
    this.onToast,
  });

  /// Nothing loads without it.
  final String? projectId;

  /// Shown in the form-data table's "Platform Type" column.
  final String projectType;
  final bool drawer;
  final AnalyticsToast? onToast;

  @override
  ConsumerState<WebsiteAnalyticsView> createState() => _WebsiteAnalyticsViewState();
}

class _WebsiteAnalyticsViewState extends ConsumerState<WebsiteAnalyticsView> {
  ProjectStats? _stats;
  PlatformData? _platform;
  // Start loading: showing zeroes before the first response would read as
  // "no traffic".
  bool _statsLoading = true;
  bool _platformLoading = true;
  int _generation = 0;

  String _dateRange = '30d';
  String _activeTab = 'orders';

  /// Only one modal is ever open at a time.
  bool _modalOpen = false;

  WebsiteStatisticsApi get _api => ref.read(websiteStatisticsApiProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(WebsiteAnalyticsView old) {
    super.didUpdateWidget(old);
    if (old.projectId != widget.projectId) _load();
  }

  void _notify(String message, {bool error = true}) => widget.onToast?.call(message, error: error);

  // ── Loaders ───────────────────────────────────────────────────────────────
  void _load() {
    final id = widget.projectId;
    if (id == null || id.isEmpty) return;
    final gen = ++_generation;
    _loadStats(id, gen);
    _loadPlatform(id, gen);
  }

  Future<void> _loadStats(String id, int gen) async {
    debugPrint('📡 [Analytics] Loading project statistics for $id');
    try {
      final stats = await _api.fetchProjectStats(id);
      if (!mounted || gen != _generation) return;
      setState(() => _stats = stats);
    } on ApiException catch (e) {
      if (!mounted || gen != _generation) return;
      _notify(e.message.isNotEmpty ? e.message : 'Failed to load statistics.'.tr);
    } catch (e) {
      if (!mounted || gen != _generation) return;
      debugPrint('❌ [Analytics] Statistics request threw: $e');
      _notify('Network error loading statistics.'.tr);
    } finally {
      if (mounted && gen == _generation) setState(() => _statsLoading = false);
    }
  }

  Future<void> _loadPlatform(String id, int gen) async {
    debugPrint('📡 [Analytics] Loading platform data for $id');
    try {
      final data = await _api.fetchPlatformData(id);
      if (!mounted || gen != _generation) return;
      setState(() => _platform = data);
    } on ApiException catch (e) {
      if (!mounted || gen != _generation) return;
      _notify(e.message.isNotEmpty ? e.message : 'Failed to load platform data.'.tr);
    } catch (e) {
      if (!mounted || gen != _generation) return;
      debugPrint('❌ [Analytics] Platform data request threw: $e');
      _notify('Network error loading platform data.'.tr);
    } finally {
      if (mounted && gen == _generation) setState(() => _platformLoading = false);
    }
  }

  // ── Modals ────────────────────────────────────────────────────────────────
  Future<void> _show(WidgetBuilder builder) async {
    if (_modalOpen) return;
    _modalOpen = true;
    await showWoxeloDialog<void>(context, barrierColor: const Color(0xB3000000), builder: builder);
    _modalOpen = false;
  }

  Future<void> _openModal(String cardKey) async {
    final config = cardConfig[cardKey];
    if (config == null) {
      debugPrint('❌ [Analytics] Unknown card key: $cardKey');
      return;
    }
    final id = widget.projectId;
    if (id == null || id.isEmpty) {
      _notify('Project ID not available.'.tr);
      return;
    }
    if (_modalOpen) return;

    final state = ValueNotifier(const DetailsState(loading: true));
    final dialog = _show((_) => DetailsModal(title: config.label.tr, state: state));
    Future<void> fetch() async {
      try {
        final rows = await _api.fetchStatisticDetails(
            projectId: id, dataType: config.dataType, timeRange: config.timeRange);
        state.value = DetailsState(visitors: rows);
      } on ApiException catch (e) {
        _notify(e.message.isNotEmpty ? e.message : 'Failed to load details.'.tr);
        state.value = const DetailsState();
      } catch (e) {
        debugPrint('❌ [Analytics] Details request threw: $e');
        _notify('Network error loading details.'.tr);
        state.value = const DetailsState();
      }
    }

    await Future.wait([dialog, fetch()]);
    state.dispose();
  }

  void _onPointClick(PlatformTab tab, String day) {
    final rows = (_platform?[tab.key] ?? const <PlatformRecord>[])
        .where((item) => dateKey(item['created_at']) == day)
        .toList();
    if (tab.key == 'orders') {
      _show((_) => OrderDetailsModal(date: day, orders: rows));
    } else {
      _show((_) => PointDetailsModal(tab: tab, date: day, items: rows));
    }
  }

  void _onDeliveryStatusUpdate(Object? orderId, String status) {
    final p = _platform;
    if (p == null) return;
    setState(() {
      _platform = {
        ...p,
        'orders': [
          for (final o in p['orders'] ?? const <PlatformRecord>[])
            o['id'] == orderId ? {...o, 'delivery_status': status} : o,
        ],
      };
    });
    _notify('Delivery status updated successfully'.tr, error: false);
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final ov = _stats ?? ProjectStats.empty;
    final range = rangeByValue(_dateRange);
    final visitorBuckets = {'today': ov.visitorsToday ?? 0, 'week': ov.visitorsThisWeek ?? 0, 'month': ov.visitorsThisMonth ?? 0};
    final pageviewBuckets = {'today': ov.pageviewsToday ?? 0, 'week': ov.pageviewsThisWeek ?? 0, 'month': ov.pageviewsThisMonth ?? 0};
    List<SeriesPoint> buckets(Map<String, Object> byKey) =>
        [for (final r in dateRanges) SeriesPoint(key: r.statsKey, label: r.label.tr, value: byKey[r.statsKey] ?? 0)];

    // Only channels that actually saw traffic count as "active"; the top 4
    // keep the bars legible on a narrow card.
    final active = ov.trafficSources.where((s) => s.visitors > 0).toList();
    final sorted = [...active]..sort((a, b) => b.visitors.compareTo(a.visitors));
    final trafficSeries = [
      for (final s in sorted.take(4)) SeriesPoint(key: s.source, label: s.source, value: s.visitors),
    ];

    final cards = [
      AnalyticsMetricCard(
        icon: LucideIcons.users,
        iconBg: const Color(0xFFDCFCE7),
        iconColor: const Color(0xFF16A34A),
        label: 'Total Visitors'.tr,
        caption: range.caption.tr,
        value: _statsLoading ? '—' : formatNumber(visitorBuckets[range.statsKey]),
        loading: _statsLoading,
        series: buckets(visitorBuckets),
        activeSeriesKey: range.statsKey,
        emptyChartLabel: 'No visitors yet'.tr,
        onViewDetails: () => _openModal('visitors_${range.statsKey}'),
      ),
      AnalyticsMetricCard(
        icon: LucideIcons.eye,
        iconBg: const Color(0xFFE0F2FE),
        iconColor: const Color(0xFF0284C7),
        label: 'Online Visitors'.tr,
        caption: 'Right now'.tr,
        value: _statsLoading ? '—' : formatNumber(ov.onlineVisitors ?? 0),
        loading: _statsLoading,
        chart: AnalyticsLiveIndicator(count: ov.onlineVisitors ?? 0, accentColor: const Color(0xFF0284C7)),
        onViewDetails: () => _openModal('online'),
      ),
      AnalyticsMetricCard(
        icon: LucideIcons.eye,
        iconBg: const Color(0xFFFEE2E2),
        iconColor: const Color(0xFFDC2626),
        label: 'Page Views'.tr,
        caption: range.caption.tr,
        value: _statsLoading ? '—' : formatNumber(pageviewBuckets[range.statsKey]),
        loading: _statsLoading,
        series: buckets(pageviewBuckets),
        activeSeriesKey: range.statsKey,
        emptyChartLabel: 'No page views yet'.tr,
        onViewDetails: () => _openModal('pageviews_${range.statsKey}'),
      ),
      AnalyticsMetricCard(
        icon: LucideIcons.share2,
        iconBg: const Color(0xFFFFF7ED),
        iconColor: const Color(0xFFEA580C),
        label: 'Traffic Sources'.tr,
        caption: active.length == 1 ? '1 active channel'.tr : '{n} active channels'.trf({'n': active.length}),
        value: _statsLoading ? '—' : formatNumber(active.length),
        loading: _statsLoading,
        series: trafficSeries,
        // Channels aren't a range, so every bar stays lit.
        activeSeriesKey: null,
        emptyChartLabel: 'No channels yet'.tr,
        onViewDetails: () => _openModal('traffic'),
      ),
    ];

    final width = MediaQuery.sizeOf(context).width;
    final cols = widget.drawer ? (width >= 640 ? 2 : 1) : (width >= 1280 ? 4 : (width >= 768 ? 2 : 1));
    final gap = widget.drawer ? 16.0 : (width >= 640 ? 20.0 : 16.0);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // ── Header: title (page only) + range switch ──
      Row(children: [
        Expanded(
          child: widget.drawer
              ? Text('Everything this site has collected.'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500))
              : Text('Analytics'.tr,
                  style: twText(width >= 640 ? 30 : 24,
                      weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: width >= 640 ? 36 : 32)),
        ),
        const SizedBox(width: 12),
        _RangeSwitch(value: _dateRange, onChanged: (v) => setState(() => _dateRange = v)),
      ]),
      const SizedBox(height: 20),
      // ── Metric cards ──
      for (var r = 0; r < cards.length; r += cols) ...[
        if (r > 0) SizedBox(height: gap),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var c = 0; c < cols; c++) ...[
            if (c > 0) SizedBox(width: gap),
            Expanded(child: r + c < cards.length ? cards[r + c] : const SizedBox.shrink()),
          ],
        ]),
      ],
      const SizedBox(height: 24),
      // ── Platform data ──
      PlatformDataTable(
        data: _platform,
        loading: _platformLoading,
        activeTab: _activeTab,
        onTabChange: (t) => setState(() => _activeTab = t),
        updateOrderDeliveryStatus: (userId, orderId, status) => _api.updateOrderDeliveryStatus(userId, orderId, status),
        onDeliveryStatusUpdate: _onDeliveryStatusUpdate,
        projectType: widget.projectType,
      ),
      const SizedBox(height: 16),
      PlatformDataChart(
        data: _platform,
        loading: _platformLoading,
        activeTab: _activeTab,
        onPointClick: _onPointClick,
      ),
    ]);
  }
}

/// The `role="group" aria-label="Date range"` 24h / 7d / 30d switch.
class _RangeSwitch extends StatelessWidget {
  const _RangeSwitch({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final wide = MediaQuery.sizeOf(context).width >= 640;
    return Semantics(
      container: true,
      label: 'Date range'.tr,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: dark ? Tw.gray900 : Tw.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final r in dateRanges)
            Semantics(
              button: true,
              selected: r.value == value,
              child: Hoverable(
                onTap: () => onChanged(r.value),
                builder: (hover) {
                  final active = r.value == value;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: EdgeInsets.symmetric(horizontal: wide ? 20 : 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: active ? Ta.blue600 : (hover ? (dark ? Tw.gray800 : Tw.gray100) : null),
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: active ? Tw.shadow : null,
                    ),
                    child: Text(r.label.tr,
                        style: twText(14,
                            weight: FontWeight.w500, color: active ? Tw.white : (dark ? Tw.gray300 : Tw.gray600))),
                  );
                },
              ),
            ),
        ]),
      ),
    );
  }
}
