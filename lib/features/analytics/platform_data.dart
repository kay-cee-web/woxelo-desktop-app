import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;
import 'analytics_api.dart';
import 'analytics_modals.dart' show starRow;
import 'analytics_shared.dart';

/// analytics/PlatformData.jsx: a tabbed table of everything the published
/// site collected (orders, users, reviews, comments, form data) and a line
/// chart of the same tab over time, where clicking a point opens that day's
/// records.
///
/// The web draws the chart with Chart.js from a CDN; here it is painted
/// natively with the same options (tension 0.4, filled, white points with a
/// coloured ring, integer y ticks from zero, x labels rotating up to 30°, a
/// tooltip on hover).

// ─── TABS ───────────────────────────────────────────────────────────────────

class PlatformTab {
  const PlatformTab(this.key, this.label, this.color, this.bg, this.icon);

  final String key;

  /// English; translate where shown (`label.tr`).
  final String label;
  final Color color;
  final Color bg;
  final IconData icon;
}

const platformTabs = [
  PlatformTab('orders', /*tr*/ 'Orders', Color(0xFF1D9E75), Color(0xFFE1F5EE), LucideIcons.shoppingCart),
  PlatformTab('users', /*tr*/ 'Users', Color(0xFF7F77DD), Color(0xFFEEEDFE), LucideIcons.users),
  PlatformTab('reviews', /*tr*/ 'Reviews', Color(0xFFEF9F27), Color(0xFFFAEEDA), LucideIcons.star),
  PlatformTab('comments', /*tr*/ 'Comments', Color(0xFF378ADD), Color(0xFFE6F1FB), LucideIcons.messageSquare),
  PlatformTab('formdata', /*tr*/ 'Form data', Color(0xFFD85A30), Color(0xFFFAECE7), LucideIcons.fileText),
];

PlatformTab tabByKey(String key) => platformTabs.firstWhere((t) => t.key == key, orElse: () => platformTabs[0]);

const _pageSize = 10;

// ─── DELIVERY STATUS DROPDOWN ───────────────────────────────────────────────

class DeliveryStatus {
  const DeliveryStatus(this.value, this.label, this.light, this.dark);

  final String value;

  /// English; translate where shown (`label.tr`).
  final String label;

  /// (text, background, border).
  final (Color, Color, Color) light;
  final (Color, Color, Color) dark;
}

final deliveryStatuses = [
  DeliveryStatus('pending', /*tr*/ 'Pending', (Tw.amber600, Tw.amber50, Tw.amber200),
      (Tw.amber400, Tw.amber900.withValues(alpha: .2), Tw.amber800)),
  DeliveryStatus('processing', /*tr*/ 'Processing', (Ta.blue600, Ta.blue50, Ta.blue200),
      (Ta.blue400, Ta.blue900.withValues(alpha: .2), Ta.blue800)),
  DeliveryStatus('shipped', /*tr*/ 'Shipped', (Ta.indigo600, Ta.indigo50, Ta.indigo200),
      (Ta.indigo400, Ta.indigo900.withValues(alpha: .2), Ta.indigo800)),
  DeliveryStatus('out_for_delivery', /*tr*/ 'Out for Delivery', (Ta.purple600, Ta.purple50, Ta.purple200),
      (Ta.purple400, Ta.purple900.withValues(alpha: .2), Ta.purple800)),
  DeliveryStatus('delivered', /*tr*/ 'Delivered', (Ta.green600, Ta.green50, Ta.green200),
      (Ta.green400, Ta.green900.withValues(alpha: .2), Ta.green800)),
  DeliveryStatus('cancelled', /*tr*/ 'Cancelled', (Tw.red600, Tw.red50, Tw.red200),
      (Tw.red400, Tw.red900.withValues(alpha: .2), Tw.red800)),
];

typedef DeliveryUpdateFn = Future<void> Function(Object? platformUserId, Object? orderId, String status);

/// The pill `<select>` in the orders table. Optimistic: shows the new status
/// at once, reverts if the save fails (the web only logs the failure), and
/// tells [onUpdate] when it sticks.
class DeliveryStatusDropdown extends StatefulWidget {
  const DeliveryStatusDropdown({
    super.key,
    required this.orderId,
    required this.platformUserId,
    required this.currentStatus,
    required this.updateFn,
    this.onUpdate,
  });

  final Object? orderId;
  final Object? platformUserId;
  final String currentStatus;
  final DeliveryUpdateFn? updateFn;
  final void Function(Object? orderId, String status)? onUpdate;

  @override
  State<DeliveryStatusDropdown> createState() => _DeliveryStatusDropdownState();
}

class _DeliveryStatusDropdownState extends State<DeliveryStatusDropdown> {
  late String _status = widget.currentStatus.isEmpty ? 'pending' : widget.currentStatus;
  bool _updating = false;

  Future<void> _change(String next) async {
    final prev = _status;
    setState(() {
      _status = next;
      _updating = true;
    });
    try {
      final fn = widget.updateFn;
      if (fn == null) {
        debugPrint('❌ [PlatformData] No delivery-status updater was supplied; change not saved.');
        if (mounted) setState(() => _status = prev);
        return;
      }
      await fn(widget.platformUserId, widget.orderId, next);
      debugPrint('✅ [PlatformData] Delivery status updated: ${widget.orderId} → $next');
      widget.onUpdate?.call(widget.orderId, next);
    } on ApiException catch (e) {
      debugPrint('❌ [PlatformData] Delivery status update rejected: ${e.message}');
      if (mounted) setState(() => _status = prev);
    } catch (e) {
      debugPrint('❌ [PlatformData] Delivery status update failed: $e');
      if (mounted) setState(() => _status = prev);
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final current = deliveryStatuses.firstWhere((s) => s.value == _status, orElse: () => deliveryStatuses[0]);
    final (fg, bg, border) = dark ? current.dark : current.light;

    return Row(mainAxisSize: MainAxisSize.min, children: [
      Popover(
        offset: const Offset(0, 4),
        anchor: (context, toggle, open) => Semantics(
          button: true,
          label: 'Delivery status for order {id}'.trf({'id': jsString(widget.orderId)}),
          child: Hoverable(
            onTap: _updating ? null : toggle,
            builder: (_) => Opacity(
              opacity: _updating ? .6 : 1,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: open ? (dark ? Tw.gray600 : Tw.gray300) : border, width: open ? 2 : 1),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: cellText(current.label.tr, twText(12, weight: FontWeight.w500, color: fg))),
                  const SizedBox(width: 6),
                  Icon(LucideIcons.chevronDown, size: 12, color: fg.withValues(alpha: .6)),
                ]),
              ),
            ),
          ),
        ),
        panel: (context, close) => PopoverCard(
          width: 180,
          radius: 8,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final s in deliveryStatuses)
              TwButton(
                onTap: () {
                  close();
                  if (s.value != _status) _change(s.value);
                },
                radius: 0,
                color: s.value == _status ? (dark ? Tw.gray800 : Tw.gray100) : null,
                hoverColor: dark ? Tw.gray800 : Tw.gray100,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text(s.label.tr, style: twText(14, color: dark ? Tw.white : Tw.gray900)),
              ),
          ]),
        ),
      ),
      SizedBox(
        width: 20,
        child: _updating
            ? const Align(alignment: Alignment.centerRight, child: SpinIcon(size: 14, color: Tw.gray400))
            : null,
      ),
    ]);
  }
}

// ─── PLATFORM DATA TABLE ────────────────────────────────────────────────────

/// (background, text) for the payment status pill.
(Color, Color) paymentStatusColors(Object? status, bool dark) {
  if (status == 'paid') return dark ? (Ta.green900.withValues(alpha: .4), Ta.green300) : (Ta.green100, Ta.green700);
  if (status == 'pending') return dark ? (Tw.amber900.withValues(alpha: .4), Tw.amber300) : (Ta.amber100, Tw.amber700);
  if (status == 'failed' || status == 'cancelled') {
    return dark ? (Tw.red900.withValues(alpha: .4), Tw.red300) : (Ta.red100, Tw.red700);
  }
  return dark ? (Tw.gray700, Tw.gray300) : (Tw.gray100, Tw.gray600);
}

const _formdataSystemKeys = {
  'id', 'created_at', 'updated_at', 'project_id', 'user_id', //
  'temp_name', 'website_url', 'platformuser_id', 'platform_type',
};

class PlatformDataTable extends StatefulWidget {
  const PlatformDataTable({
    super.key,
    required this.data,
    required this.loading,
    required this.activeTab,
    required this.onTabChange,
    this.updateOrderDeliveryStatus,
    this.onDeliveryStatusUpdate,
    this.projectType = '—',
  });

  final PlatformData? data;
  final bool loading;
  final String activeTab;
  final ValueChanged<String> onTabChange;
  final DeliveryUpdateFn? updateOrderDeliveryStatus;
  final void Function(Object? orderId, String status)? onDeliveryStatusUpdate;
  final String projectType;

  @override
  State<PlatformDataTable> createState() => _PlatformDataTableState();
}

class _PlatformDataTableState extends State<PlatformDataTable> {
  int _page = 1;

  @override
  void didUpdateWidget(PlatformDataTable old) {
    super.didUpdateWidget(old);
    // Per-tab page state — back to page 1 when the tab changes.
    if (old.activeTab != widget.activeTab) _page = 1;
  }

  List<PlatformRecord> _rows(String key) => widget.data?[key] ?? const [];

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final tab = tabByKey(widget.activeTab);
    final all = _rows(widget.activeTab);
    final total = all.length;
    final totalPages = (total / _pageSize).ceil();
    final items = all.skip((_page - 1) * _pageSize).take(_pageSize).toList();
    final wide = MediaQuery.sizeOf(context).width >= 640;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.gray800 : Tw.gray100),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Header + tabs
        Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray800 : Tw.gray100))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Platform Data'.tr,
                      style: twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                  const SizedBox(height: 2),
                  cellText('{count} {items} total'.trf({'count': total, 'items': tab.label.tr.toLowerCase()}), twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
                ]),
              ),
              const SizedBox(width: 12),
              Container(width: 8, height: 8, decoration: BoxDecoration(color: tab.color, shape: BoxShape.circle)),
              if (wide) ...[
                const SizedBox(width: 8),
                Text(tab.label.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
              ],
            ]),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final t in platformTabs) ...[
                  _TabButton(
                    tab: t,
                    active: t.key == widget.activeTab,
                    count: _rows(t.key).length,
                    onTap: () => widget.onTabChange(t.key),
                  ),
                  const SizedBox(width: 4),
                ],
              ]),
            ),
          ]),
        ),
        // Table
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480),
          child: widget.loading ? const SingleChildScrollView(child: SkeletonRows(height: 40)) : _table(context, tab, all, items),
        ),
        if (!widget.loading)
          TablePagination(
            currentPage: _page,
            totalPages: totalPages,
            totalItems: total,
            pageSize: _pageSize,
            onPageChange: (p) => setState(() => _page = p),
          ),
      ]),
    );
  }

  Widget _table(BuildContext context, PlatformTab tab, List<PlatformRecord> all, List<PlatformRecord> items) {
    final dark = context.isDark;
    final strong = twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900);
    final text = twText(14, color: dark ? Tw.gray300 : Tw.gray600);
    final date = twText(12, color: dark ? Tw.gray400 : Tw.gray500);
    String or(Object? v) => jsTruthy(v) ? jsString(v) : '—';
    String dateOf(Map r) => jsTruthy(r['created_at']) ? shortDate(r['created_at']) : '—';

    switch (widget.activeTab) {
      case 'orders':
        return AnalyticsTable(
          columns: [
            const TCol('#', 90),
            TCol('Customer'.tr, 170),
            TCol('Email'.tr, 192),
            TCol('Amount'.tr, 130),
            TCol('Payment Method'.tr, 160),
            TCol('Payment Status'.tr, 160),
            TCol('Delivery Status'.tr, 210),
            TCol('Date'.tr, 130),
          ],
          rowCount: items.length,
          empty: AnalyticsEmptyState(icon: LucideIcons.shoppingCart, message: 'No orders yet'.tr),
          cell: (r, c) {
            final o = items[r];
            switch (c) {
              case 0:
                return cellText('#${jsString(o['id'])}',
                    twText(12, color: dark ? Tw.gray400 : Tw.gray500).copyWith(fontFamily: 'monospace'));
              case 1:
                final name = '${o['first_name'] == null ? '' : jsString(o['first_name'])} '
                        '${o['last_name'] == null ? '' : jsString(o['last_name'])}'
                    .trim();
                return cellText(jsString(jsOr([name, o['customer']]) ?? '—'), strong);
              case 2:
                return cellText(or(o['email']), text);
              case 3:
                return cellText('₦${jsLocale(o['total'] ?? 0)}',
                    twText(14, weight: FontWeight.w600, color: dark ? Ta.green400 : Ta.green600));
              case 4:
                return cellText(capitalizeWords(or(o['payment_method'])), text);
              case 5:
                final (bg, fg) = paymentStatusColors(o['payment_status'], dark);
                return Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
                    child: cellText(capitalizeWords(or(o['payment_status'])),
                        twText(12, weight: FontWeight.w500, color: fg)),
                  ),
                );
              case 6:
                return Align(
                  alignment: Alignment.centerLeft,
                  child: DeliveryStatusDropdown(
                    key: ValueKey('delivery-${jsString(o['id'])}'),
                    orderId: o['id'],
                    platformUserId: o['platformuser_id'],
                    currentStatus: jsTruthy(o['delivery_status']) ? jsString(o['delivery_status']) : 'pending',
                    updateFn: widget.updateOrderDeliveryStatus,
                    onUpdate: widget.onDeliveryStatusUpdate,
                  ),
                );
              default:
                return cellText(dateOf(o), date);
            }
          },
        );
      case 'users':
        return AnalyticsTable(
          columns: [
            TCol('Name'.tr, 220),
            TCol('Email'.tr, 240),
            TCol('Phone'.tr, 160),
            TCol('Country'.tr, 150),
            TCol('City'.tr, 150),
            TCol('Joined'.tr, 130),
          ],
          rowCount: items.length,
          empty: AnalyticsEmptyState(icon: LucideIcons.users, message: 'No users yet'.tr),
          cell: (r, c) {
            final u = items[r];
            switch (c) {
              case 0:
                final first = u['first_name'];
                final initial = first is String && first.isNotEmpty ? first[0].toUpperCase() : '?';
                final name = '${u['first_name'] == null ? '' : jsString(u['first_name'])} '
                        '${u['last_name'] == null ? '' : jsString(u['last_name'])}'
                    .trim();
                return Row(children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: tab.bg, shape: BoxShape.circle),
                    child: Text(initial, style: twText(12, weight: FontWeight.w600, color: tab.color)),
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: cellText(name.isEmpty ? '—' : name, strong)),
                ]);
              case 1:
                return cellText(or(u['email']), text);
              case 2:
                return cellText(or(u['phone']), text);
              case 3:
                return cellText(or(u['country']), text);
              case 4:
                return cellText(or(u['city']), text);
              default:
                return cellText(dateOf(u), date);
            }
          },
        );
      case 'reviews':
        return AnalyticsTable(
          columns: [TCol('Name'.tr, 180), TCol('Email'.tr, 220), TCol('Rating'.tr, 150), TCol('Review'.tr, 272), TCol('Date'.tr, 130)],
          rowCount: items.length,
          empty: AnalyticsEmptyState(icon: LucideIcons.star, message: 'No reviews yet'.tr),
          cell: (r, c) {
            final v = items[r];
            switch (c) {
              case 0:
                return cellText(or(v['name']), strong);
              case 1:
                return cellText(or(v['email']), text);
              case 2:
                return Row(children: [
                  starRow(v['review_star'] ?? 0, 14),
                  const SizedBox(width: 4),
                  Flexible(child: cellText(jsString(v['review_star'] ?? 0), twText(12, color: dark ? Tw.gray400 : Tw.gray500))),
                ]);
              case 3:
                return cellText('“${or(v['review'])}”', text.copyWith(fontStyle: FontStyle.italic));
              default:
                return cellText(dateOf(v), date);
            }
          },
        );
      case 'comments':
        return AnalyticsTable(
          columns: [TCol('Author'.tr, 200), TCol('Comment'.tr, 392), TCol('Date'.tr, 130)],
          rowCount: items.length,
          empty: AnalyticsEmptyState(icon: LucideIcons.messageSquare, message: 'No comments yet'.tr),
          cell: (r, c) {
            final v = items[r];
            return switch (c) {
              0 => cellText(jsString(jsOr([v['name'], v['author']]) ?? '—'), strong),
              1 => cellText(jsString(jsOr([v['comment'], v['content'], v['body']]) ?? '—'), text),
              _ => cellText(dateOf(v), date),
            };
          },
        );
      case 'formdata':
        final keys = <String>[];
        for (final item in all) {
          for (final k in item.keys) {
            if (!_formdataSystemKeys.contains(k) && !keys.contains(k)) keys.add(k);
          }
        }
        final cellStyle = twText(14, color: dark ? Tw.gray200 : Tw.gray700);
        return AnalyticsTable(
          columns: [
            const TCol('#', 60),
            TCol('Platform Type'.tr, 160),
            for (final k in keys) TCol(capitalizeWords(k.replaceAll('_', ' ')), k == 'data' ? 352 : 192),
            TCol('Date'.tr, 130),
          ],
          rowCount: items.length,
          empty: AnalyticsEmptyState(icon: LucideIcons.fileText, message: 'No form submissions yet'.tr),
          cell: (r, c) {
            final e = items[r];
            if (c == 0) return cellText('${(_page - 1) * _pageSize + r + 1}', date);
            if (c == 1) return cellText(widget.projectType, cellStyle);
            if (c == keys.length + 2) return cellText(dateOf(e), date);
            final key = keys[c - 2];
            if (key == 'data') return _dataField(context, e[key], cellStyle);
            return cellText(jsString(e[key] ?? '—'), cellStyle);
          },
        );
      default:
        return const SizedBox.shrink();
    }
  }

  /// The `data` column holds a JSON blob of the submitted form — labelled rows.
  Widget _dataField(BuildContext context, Object? raw, TextStyle style) {
    if (!jsTruthy(raw)) return Text('—', style: style);
    Object? parsed;
    if (raw is Map) {
      parsed = raw;
    } else {
      try {
        parsed = jsonDecode(jsString(raw));
      } catch (_) {
        return Text(jsString(raw), style: style);
      }
    }
    final entries = parsed is Map
        ? parsed.entries.where((e) => !['project_id', 'website_id', 'website_url'].contains(e.key)).toList()
        : const <MapEntry>[];
    if (entries.isEmpty) return Text('—', style: style);
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, e) in entries.indexed) ...[
        if (i > 0) const SizedBox(height: 6),
        Text.rich(TextSpan(style: twText(14), children: [
          TextSpan(
            text: '${capitalizeWords('${e.key}'.replaceAll('_', ' '))}: ',
            style: TextStyle(fontWeight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900),
          ),
          TextSpan(text: jsString(e.value ?? '—'), style: TextStyle(color: dark ? Tw.gray400 : Tw.gray500)),
        ])),
      ],
    ]);
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.tab, required this.active, required this.count, required this.onTap});

  final PlatformTab tab;
  final bool active;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) {
        final fg = active
            ? (dark ? Tw.white : Tw.gray900)
            : hover
                ? (dark ? Tw.gray200 : Tw.gray700)
                : (dark ? Tw.gray400 : Tw.gray500);
        final bg = active
            ? (dark ? Tw.gray800 : Tw.gray50)
            : hover
                ? (dark ? Tw.gray800.withValues(alpha: .5) : Tw.gray50)
                : null;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
            border: Border(bottom: BorderSide(color: active ? tab.color : Colors.transparent, width: 2)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(tab.icon, size: 14, color: active ? tab.color : fg),
            const SizedBox(width: 6),
            Text(tab.label.tr, style: twText(12, weight: FontWeight.w500, color: fg)),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: active ? tab.bg : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('$count',
                  style: twText(12, color: active ? tab.color : fg.withValues(alpha: fg.a * .6))),
            ),
          ]),
        );
      },
    );
  }
}

// ─── PLATFORM DATA CHART ────────────────────────────────────────────────────

/// Every day any tab has a record on, sorted.
List<String> platformDays(PlatformData? data) {
  final all = <String>{};
  for (final t in platformTabs) {
    for (final item in data?[t.key] ?? const <PlatformRecord>[]) {
      final d = dateKey(item['created_at'] ?? '');
      if (d.isNotEmpty) all.add(d);
    }
  }
  return all.toList()..sort();
}

class PlatformDataChart extends StatefulWidget {
  const PlatformDataChart({
    super.key,
    required this.data,
    required this.loading,
    required this.activeTab,
    this.onPointClick,
  });

  final PlatformData? data;
  final bool loading;
  final String activeTab;
  final void Function(PlatformTab tab, String day)? onPointClick;

  @override
  State<PlatformDataChart> createState() => _PlatformDataChartState();
}

class _PlatformDataChartState extends State<PlatformDataChart> {
  int? _hover;

  @override
  void didUpdateWidget(PlatformDataChart old) {
    super.didUpdateWidget(old);
    if (old.activeTab != widget.activeTab || old.data != widget.data) _hover = null;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) return const Skeleton(height: 340);
    final dark = context.isDark;
    final data = widget.data;
    final tab = tabByKey(widget.activeTab);
    final days = platformDays(data);
    final rows = data?[widget.activeTab] ?? const <PlatformRecord>[];
    final counts = <String, int>{};
    for (final item in rows) {
      final k = dateKey(item['created_at'] ?? '');
      if (k.isNotEmpty) counts[k] = (counts[k] ?? 0) + 1;
    }
    final values = [for (final d in days) counts[d] ?? 0];
    final labels = [for (final d in days) chartDay(d)];

    final paidOrders =
        widget.activeTab == 'orders' ? (data?['orders'] ?? const <PlatformRecord>[]).where((o) => o['payment_status'] == 'paid').toList() : null;
    final reviews = data?['reviews'] ?? const <PlatformRecord>[];
    final avgRating = widget.activeTab == 'reviews' && reviews.isNotEmpty
        ? (reviews.fold<num>(0, (s, r) => s + toNum(jsOr([r['review_star']]) ?? 0)) / reviews.length).toStringAsFixed(1)
        : null;

    final tiles = <(String, String)>[
      ('Total'.tr, '${rows.length}'),
      if (paidOrders != null) ('Paid'.tr, '${paidOrders.length}'),
      if (paidOrders != null)
        ('Revenue'.tr, '₦${jsLocale(paidOrders.fold<num>(0, (s, o) => s + toNum(jsOr([o['total']]) ?? 0)))}'),
      if (avgRating != null) ('Avg Rating'.tr, '$avgRating ★'),
    ];

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.gray800 : Tw.gray100),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Activity Over Time'.tr, style: twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              cellText('{items} trend across all dates'.trf({'items': tab.label.tr}), twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
            ]),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: [
              for (final (label, value) in tiles)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: tab.bg, borderRadius: BorderRadius.circular(12)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(label, style: twText(12, color: tab.color)),
                    const SizedBox(height: 2),
                    Text(value, style: twText(18, weight: FontWeight.w600, color: tab.color, lineHeight: 18)),
                  ]),
                ),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        if (days.isEmpty)
          AnalyticsEmptyState(icon: LucideIcons.activity, message: 'No {items} data yet'.trf({'items': tab.label.tr.toLowerCase()}))
        else
          SizedBox(
            height: 240,
            child: LayoutBuilder(builder: (context, c) {
              final g = ChartGeometry.layout(Size(c.maxWidth, c.maxHeight), labels, values);
              return Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _LineChartPainter(
                      geometry: g,
                      color: tab.color,
                      dark: dark,
                      hover: _hover,
                      tooltipBody: _hover == null ? '' : '{count} {items}'.trf({'count': values[_hover!], 'items': tab.label.tr.toLowerCase()}),
                    ),
                  ),
                ),
                for (final (i, p) in g.points.indexed)
                  Positioned(
                    left: p.dx - 10,
                    top: p.dy - 10,
                    width: 20,
                    height: 20,
                    child: MouseRegion(
                      cursor: widget.onPointClick == null ? MouseCursor.defer : SystemMouseCursors.click,
                      onEnter: (_) => setState(() => _hover = i),
                      onExit: (_) => setState(() => _hover = _hover == i ? null : _hover),
                      child: GestureDetector(
                        key: ValueKey('chart-point-${days[i]}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onPointClick?.call(tab, days[i]),
                        child: Semantics(button: true, label: '{date}: {count} {items}'.trf({'date': labels[i], 'count': values[i], 'items': tab.label.tr.toLowerCase()})),
                      ),
                    ),
                  ),
                if (MediaQuery.sizeOf(context).width >= 640)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (dark ? Tw.gray800 : Tw.white).withValues(alpha: .9),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: dark ? Tw.gray600 : Tw.gray200),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(LucideIcons.mousePointer, size: 12, color: dark ? Tw.gray300 : Tw.gray600),
                          const SizedBox(width: 6),
                          Text('Click a point for details'.tr, style: twText(12, color: dark ? Tw.gray300 : Tw.gray600)),
                        ]),
                      ),
                    ),
                  ),
              ]);
            }),
          ),
      ]),
    );
  }
}

const _tickFont = 11.0;
const _tickLine = _tickFont * 1.2;

TextPainter _label(String text, Color color, {FontWeight? weight, double size = _tickFont}) => TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: size, color: color, fontWeight: weight, height: 1.2)),
      textDirection: TextDirection.ltr,
    )..layout();

/// Where everything on the activity chart goes: the plot area, the y ticks
/// (integers from zero), the x labels (rotated up to 30° and thinned when
/// crowded) and each point.
class ChartGeometry {
  ChartGeometry._(this.plot, this.yTicks, this.yMax, this.labels, this.points, this.rotate, this.skip);

  final Rect plot;
  final List<int> yTicks;
  final int yMax;
  final List<String> labels;
  final List<Offset> points;
  final bool rotate;
  final int skip;

  static (int, int) _scale(int max) {
    if (max <= 0) return (1, 1);
    // stepSize 1, unless that would mean more than ten ticks.
    var step = 1;
    const nice = [1, 2, 5];
    var mag = 1;
    var i = 0;
    while (max / step > 10) {
      i++;
      if (i % 3 == 0) mag *= 10;
      step = nice[i % 3] * mag;
    }
    return ((max / step).ceil() * step, step);
  }

  factory ChartGeometry.layout(Size size, List<String> labels, List<num> values) {
    final max = values.fold<num>(0, (a, b) => b > a ? b : a).ceil();
    final (yMax, step) = _scale(max);
    final ticks = [for (var t = 0; t <= yMax; t += step) t];
    final tickW = ticks.map((t) => _label('$t', Tw.gray500).width).fold<double>(0, math.max);
    final labelW = labels.map((l) => _label(l, Tw.gray500).width).fold<double>(0, math.max);

    const top = 10.0;
    const right = 10.0;
    final left = tickW + 14;
    final plotW = math.max(1.0, size.width - left - right);
    final n = labels.length;
    final spacing = n > 1 ? plotW / (n - 1) : plotW;
    final rotate = labelW + 8 > spacing;
    final sin30 = math.sin(math.pi / 6);
    final cos30 = math.cos(math.pi / 6);
    final skip = rotate ? math.max(1, ((_tickLine + 4) / sin30 / spacing).ceil()) : 1;
    final bottom = rotate ? labelW * sin30 + _tickLine * cos30 + 10 : _tickLine + 10;
    final plot = Rect.fromLTRB(left, top, left + plotW, math.max(top + 1, size.height - bottom));
    final points = [
      for (final (i, v) in values.indexed)
        Offset(
          n == 1 ? plot.center.dx : plot.left + i * spacing,
          plot.bottom - plot.height * (v / yMax),
        ),
    ];
    return ChartGeometry._(plot, ticks, yMax, labels, points, rotate, skip);
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter({
    required this.geometry,
    required this.color,
    required this.dark,
    required this.hover,
    required this.tooltipBody,
  });

  final ChartGeometry geometry;
  final Color color;
  final bool dark;
  final int? hover;
  final String tooltipBody;

  /// Chart.js splineCurve (tension 0.4), control points kept inside the plot.
  Path _curve(List<Offset> pts, Rect area) {
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    if (pts.length == 1) return path;
    const t = 0.4;
    final cpPrev = <Offset>[];
    final cpNext = <Offset>[];
    for (var i = 0; i < pts.length; i++) {
      final prev = i == 0 ? pts[i] : pts[i - 1];
      final curr = pts[i];
      final next = i == pts.length - 1 ? pts[i] : pts[i + 1];
      final d01 = (curr - prev).distance;
      final d12 = (next - curr).distance;
      var s01 = d01 / (d01 + d12);
      var s12 = d12 / (d01 + d12);
      if (s01.isNaN) s01 = 0;
      if (s12.isNaN) s12 = 0;
      Offset cap(Offset p) =>
          Offset(p.dx.clamp(area.left, area.right).toDouble(), p.dy.clamp(area.top, area.bottom).toDouble());
      cpPrev.add(cap(curr - (next - prev) * (t * s01)));
      cpNext.add(cap(curr + (next - prev) * (t * s12)));
    }
    for (var i = 1; i < pts.length; i++) {
      path.cubicTo(cpNext[i - 1].dx, cpNext[i - 1].dy, cpPrev[i].dx, cpPrev[i].dy, pts[i].dx, pts[i].dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    final plot = g.plot;
    final gridColor = dark ? const Color(0x14FFFFFF) : const Color(0x0F000000);
    final textColor = dark ? const Color(0xFFD1D5DB) : const Color(0xFF6B7280);

    // y grid + ticks
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final t in g.yTicks) {
      final y = plot.bottom - plot.height * (t / g.yMax);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final tp = _label('$t', textColor);
      tp.paint(canvas, Offset(plot.left - 8 - tp.width, y - tp.height / 2));
    }

    // x labels
    for (var i = 0; i < g.labels.length; i += g.skip) {
      final x = g.points[i].dx;
      final tp = _label(g.labels[i], textColor);
      if (g.rotate) {
        canvas.save();
        canvas.translate(x, plot.bottom + 8);
        canvas.rotate(-math.pi / 6);
        tp.paint(canvas, Offset(-tp.width, -tp.height / 2));
        canvas.restore();
      } else {
        tp.paint(canvas, Offset(x - tp.width / 2, plot.bottom + 8));
      }
    }

    // area + line
    final line = _curve(g.points, plot);
    final area = Path.from(line)
      ..lineTo(g.points.last.dx, plot.bottom)
      ..lineTo(g.points.first.dx, plot.bottom)
      ..close();
    canvas.drawPath(area, Paint()..color = color.withAlpha(0x22));
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );

    // points
    for (final (i, p) in g.points.indexed) {
      final r = i == hover ? 8.0 : 5.0;
      canvas.drawCircle(p, r, Paint()..color = Colors.white);
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    // tooltip
    final h = hover;
    if (h != null && h < g.points.length) {
      final title = _label(g.labels[h], dark ? const Color(0xFFF9FAFB) : const Color(0xFF111827),
          weight: FontWeight.w700, size: 12);
      final body = _label(tooltipBody, dark ? const Color(0xFFD1D5DB) : const Color(0xFF374151), size: 12);
      const pad = 12.0;
      const caret = 5.0;
      final w = math.max(title.width, body.width) + pad * 2;
      final hgt = title.height + 6 + body.height + pad * 2;
      final p = g.points[h];
      final toRight = p.dx + caret + 8 + w <= size.width;
      final left = toRight ? p.dx + caret + 8 : p.dx - caret - 8 - w;
      final top = (p.dy - hgt / 2).clamp(0.0, math.max(0.0, size.height - hgt)).toDouble();
      final box = RRect.fromRectAndRadius(Rect.fromLTWH(left, top, w, hgt), const Radius.circular(6));
      final edge = toRight ? left : left + w;
      final tip = toRight ? edge - caret : edge + caret;
      final cy = p.dy.clamp(top + 8, top + hgt - 8).toDouble();
      final arrow = Path()
        ..moveTo(edge, cy - caret)
        ..lineTo(tip, cy)
        ..lineTo(edge, cy + caret)
        ..close();
      final fill = Paint()..color = dark ? const Color(0xFF1F2937) : Colors.white;
      final stroke = Paint()
        ..color = dark ? const Color(0xFF374151) : const Color(0xFFE5E7EB)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      canvas.drawRRect(box, fill);
      canvas.drawRRect(box, stroke);
      canvas.drawPath(arrow, fill);
      title.paint(canvas, Offset(left + pad, top + pad));
      body.paint(canvas, Offset(left + pad, top + pad + title.height + 6));
    }
  }

  @override
  bool shouldRepaint(_LineChartPainter old) =>
      old.geometry != geometry || old.color != color || old.dark != dark || old.hover != hover || old.tooltipBody != tooltipBody;
}
