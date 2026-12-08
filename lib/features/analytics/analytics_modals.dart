import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'analytics_api.dart';
import 'analytics_shared.dart';
import 'platform_data.dart' show PlatformTab;

/// analytics/AnalyticsModals.jsx: the three drill-in overlays — visitor
/// details from a metric card, and orders / generic records from a click on
/// the platform chart. All three sit on [ModalShell]: header, a body that is
/// the only part allowed to grow (and scrolls), and a footer, capped at 90% of
/// the window height.
///
/// Open them with `showWoxeloDialog` (react_project_card.dart): a click on the
/// backdrop closes them, as does Esc and the X.

const _mono = 'monospace';

// ─── MODAL SHELL ────────────────────────────────────────────────────────────

class ModalShell extends StatelessWidget {
  const ModalShell({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconBg,
    this.iconColor,
    this.maxWidth = 1024,
    this.scrollBody = true,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconBg;
  final Color? iconColor;

  /// max-w-5xl by default; 7xl is 1280, 3xl is 768.
  final double maxWidth;

  /// Wrap [child] in a vertical scroll view. Off when the child scrolls itself
  /// (the visitor table keeps its header in place).
  final bool scrollBody;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    void close() => Navigator.of(context).maybePop();
    final maxHeight = MediaQuery.sizeOf(context).height * .9 - 32;

    return EscToClose(
      onClose: close,
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        label: title,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight < 200 ? 200 : maxHeight),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: dark ? Tw.gray900 : Tw.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: Tw.shadow2xl,
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // ── Header ──
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray200)),
                ),
                child: Row(children: [
                  if (icon != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
                      child: Icon(icon, size: 20, color: iconColor),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      cellText(title, twText(18, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                      if (subtitle != null)
                        cellText(subtitle!, twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Hoverable(
                    onTap: close,
                    tooltip: 'Close'.tr,
                    builder: (hover) => Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(LucideIcons.x, size: 20, color: dark ? Tw.gray400 : Tw.gray500),
                    ),
                  ),
                ]),
              ),
              // ── Scrollable body ──
              Flexible(child: scrollBody ? SingleChildScrollView(child: child) : child),
              // ── Footer ──
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: dark ? Tw.gray700 : Tw.gray100)),
                ),
                child: Text('Click outside or press Esc to close'.tr,
                    textAlign: TextAlign.center, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A big faded icon over a message, the empty state inside the modals.
Widget _modalEmpty(BuildContext context, IconData icon, String message, {Color? iconColor, double size = 48}) {
  final color = context.isDark ? Tw.gray500 : Tw.gray400;
  final ic = iconColor ?? color;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 64),
    child: Column(children: [
      Icon(icon, size: size, color: ic.withValues(alpha: ic.a * .3)),
      const SizedBox(height: 12),
      Text(message, textAlign: TextAlign.center, style: twText(16, weight: FontWeight.w500, color: color)),
    ]),
  );
}

/// `grid grid-cols-N gap-X`.
Widget _grid(int cols, double gap, List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < children.length; r += cols) ...[
          if (r > 0) SizedBox(height: gap),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var c = 0; c < cols; c++) ...[
              if (c > 0) SizedBox(width: gap),
              Expanded(child: r + c < children.length ? children[r + c] : const SizedBox.shrink()),
            ],
          ]),
        ],
      ],
    );

// ─── VISITOR DETAILS MODAL ──────────────────────────────────────────────────

/// What the visitor modal shows while its request is in flight and after.
@immutable
class DetailsState {
  const DetailsState({this.loading = false, this.visitors = const []});

  final bool loading;
  final List<VisitorRow> visitors;
}

const _visitorColumns = [
  TCol(/*tr*/ 'SESSION KEY', 228),
  TCol(/*tr*/ 'COUNTRY', 150),
  TCol(/*tr*/ 'CODE & FLAG', 140),
  TCol(/*tr*/ 'IP ADDRESS', 170),
  TCol(/*tr*/ 'BROWSER', 150),
  TCol(/*tr*/ 'PAGE', 208),
  TCol(/*tr*/ 'SOURCE', 208),
];

class DetailsModal extends StatelessWidget {
  const DetailsModal({super.key, required this.title, required this.state});

  final String title;
  final ValueListenable<DetailsState> state;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DetailsState>(
      valueListenable: state,
      builder: (context, s, _) {
        final n = s.visitors.length;
        return ModalShell(
          title: title,
          subtitle: s.loading ? 'Loading…'.tr : (n == 1 ? '1 record'.tr : '{n} records'.trf({'n': n})),
          maxWidth: 1280,
          scrollBody: s.loading,
          child: s.loading ? const SkeletonRows(height: 48) : _table(context, s.visitors),
        );
      },
    );
  }

  Widget _table(BuildContext context, List<VisitorRow> visitors) {
    final dark = context.isDark;
    final text = twText(14, color: dark ? Tw.gray200 : Tw.gray700);
    final mono = twText(12, color: dark ? Tw.gray200 : Tw.gray700).copyWith(fontFamily: _mono);
    String or(Object? v, [String fallback = '—']) => jsTruthy(v) ? jsString(v) : fallback;

    return AnalyticsTable(
      columns: [for (final c in _visitorColumns) TCol(c.label.tr, c.width)],
      rowCount: visitors.length,
      solidDivider: true,
      headerPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      cellPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      empty: Padding(
        padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 24),
        child: Column(children: [
          Icon(LucideIcons.info, size: 32, color: (dark ? Tw.gray500 : Tw.gray400).withValues(alpha: .4)),
          const SizedBox(height: 8),
          Text('No visitor data found for this time period'.tr,
              textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.gray500 : Tw.gray400)),
        ]),
      ),
      cell: (r, c) {
        final v = visitors[r];
        return switch (c) {
          0 => cellText(or(v.sessionKey), mono),
          1 => cellText(or(v.country), text),
          2 => Row(children: [
              Text(or(v.flag, '🌍'), style: twText(18)),
              const SizedBox(width: 8),
              Flexible(child: cellText(or(v.countryCode), twText(12, color: dark ? Tw.gray400 : Tw.gray500))),
            ]),
          3 => cellText(or(v.ipAddress), mono),
          4 => cellText(or(v.browser), text),
          5 => cellText(or(v.page), text),
          _ => cellText(or(v.trafficSource), text),
        };
      },
    );
  }
}

// ─── ORDER DETAILS MODAL ────────────────────────────────────────────────────

/// (background, foreground) for the order status pill.
(Color, Color) orderStatusColors(Object? status, Object? paymentStatus, bool dark) {
  if (paymentStatus == 'paid' || status == '1' || status == 'completed') {
    return dark ? (Ta.green900.withValues(alpha: .5), Ta.green300) : (Ta.green100, Ta.green800);
  }
  if (status == 'pending' || paymentStatus == 'pending') {
    return dark ? (Tw.amber900.withValues(alpha: .5), Tw.amber300) : (Ta.amber100, Tw.amber800);
  }
  return dark ? (Tw.gray700, Tw.gray300) : (Tw.gray100, Tw.gray700);
}

String orderStatusLabel(Object? status, Object? paymentStatus) {
  if (status == 'completed') return 'Completed'.tr;
  if (paymentStatus == 'paid' || status == '1') return 'Paid'.tr;
  if (status == 'pending') return 'Pending'.tr;
  return jsTruthy(status) ? jsString(status) : '—';
}

/// `o.total ?? o.amount ?? 0`.
Object? orderTotal(Map o) => o['total'] ?? o['amount'] ?? 0;

class OrderDetailsModal extends StatelessWidget {
  const OrderDetailsModal({super.key, required this.date, required this.orders});

  final String date;
  final List<PlatformRecord> orders;

  @override
  Widget build(BuildContext context) {
    final totalRevenue = orders.fold<num>(0, (sum, o) => sum + toNum(orderTotal(o)));
    final n = orders.length;
    return ModalShell(
      icon: LucideIcons.shoppingCart,
      iconBg: const Color(0xFFDCFCE7),
      iconColor: const Color(0xFF16A34A),
      title: 'Orders — {date}'.trf({'date': longDay(date)}),
      subtitle: n == 1
          ? '1 order • {amount} total'.trf({'amount': '₦${jsLocale(totalRevenue)}'})
          : '{n} orders • {amount} total'.trf({'n': n, 'amount': '₦${jsLocale(totalRevenue)}'}),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: orders.isEmpty
            ? _modalEmpty(context, LucideIcons.shoppingCart, 'No orders for this date'.tr)
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, o) in orders.indexed) ...[
                  if (i > 0) const SizedBox(height: 20),
                  _OrderCard(order: o),
                ],
              ]),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final PlatformRecord order;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final o = order;
    final rawItems = o['items'];
    final items = rawItems is List ? [for (final it in rawItems) if (it is Map) it] : const <Map>[];
    final customerName = jsOr([
          o['customer'],
          '${o['first_name'] == null ? '' : jsString(o['first_name'])} ${o['last_name'] == null ? '' : jsString(o['last_name'])}'
              .trim(),
        ]) ??
        '—';
    final (statusBg, statusFg) = orderStatusColors(o['status'], o['payment_status'], dark);
    final border = dark ? Tw.gray700 : Tw.gray200;
    final muted = dark ? Tw.gray400 : Tw.gray500;
    final faint = dark ? Tw.gray500 : Tw.gray400;
    final strong = dark ? Tw.gray200 : Tw.gray800;
    final band = dark ? Tw.gray700.withValues(alpha: .4) : Tw.gray100.withValues(alpha: .6);
    final trackCode = o['track_code'];

    Widget fact(IconData icon, String label, String value) => Row(children: [
          Icon(icon, size: 20, color: faint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              cellText(label, twText(14, color: muted)),
              cellText(value, twText(14, weight: FontWeight.w500, color: strong)),
            ]),
          ),
        ]);

    final address = [o['address'], o['address2'], o['city'], o['country']].where(jsTruthy).map(jsString).join(', ');

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Tw.gray50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                cellText(
                  '#${jsString(o['id'])}${jsTruthy(trackCode) ? ' · ${_slice(jsString(trackCode), 12)}…' : ''}',
                  twText(12, color: faint).copyWith(fontFamily: _mono),
                ),
                const SizedBox(height: 4),
                cellText(jsString(customerName),
                    twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                cellText(o['email'] == null ? '' : jsString(o['email']), twText(14, color: muted)),
              ]),
            ),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('₦${jsLocale(orderTotal(o))}',
                  style: twText(24, weight: FontWeight.w600, color: dark ? Ta.green400 : Ta.green600, lineHeight: 32)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(999)),
                child: Text(orderStatusLabel(o['status'], o['payment_status']),
                    style: twText(12, weight: FontWeight.w500, color: statusFg)),
              ),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: _grid(3, 16, [
            fact(LucideIcons.creditCard, 'Payment'.tr,
                capitalizeWords(jsString(o['paymentMethod'] ?? o['payment_method'] ?? '—'))),
            fact(LucideIcons.activity, 'Payment status'.tr, capitalizeWords(jsString(o['payment_status'] ?? '—'))),
            fact(LucideIcons.calendar, 'Time'.tr, shortTime(jsOr([o['created_at'], o['date']]))),
          ]),
        ),
        if (items.isNotEmpty)
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                color: band,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Text((items.length == 1 ? '1 Item'.tr : '{n} Items'.trf({'n': items.length})).toUpperCase(),
                    style: twText(12, weight: FontWeight.w600, color: muted).copyWith(letterSpacing: .6)),
              ),
              for (final (idx, item) in items.indexed)
                Container(
                  decoration: BoxDecoration(
                    border: idx == 0 ? null : Border(top: BorderSide(color: border)),
                  ),
                  child: _ItemRow(item: item),
                ),
              Container(
                color: band,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Row(children: [
                  Expanded(child: cellText('Order total'.tr, twText(14, color: muted))),
                  Text('₦${jsLocale(orderTotal(o))}',
                      style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                ]),
              ),
            ]),
          ),
        if (jsTruthy(o['address']) || jsTruthy(o['city']) || jsTruthy(o['country']))
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 2), child: Text('📍', style: TextStyle(fontSize: 14))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Shipping address'.tr, style: twText(12, color: muted)),
                  const SizedBox(height: 2),
                  Text(address, style: twText(14, color: strong)),
                  if (jsTruthy(o['phone'])) ...[
                    const SizedBox(height: 2),
                    Text(jsString(o['phone']), style: twText(12, color: muted)),
                  ],
                ]),
              ),
            ]),
          ),
      ]),
    );
  }
}

String _slice(String s, int n) => s.length <= n ? s : s.substring(0, n);

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});

  final Map item;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final currency = jsString(item['currency'] ?? 'NGN');
    final symbol = currency == 'USD' ? r'$' : '₦';
    final lineTotal = toNum(item['price'] ?? 0) * toNum(item['quantity'] ?? 1);
    final image = item['image'];
    final hasImage = image is String && image.isNotEmpty && !image.startsWith('/tmp');
    final placeholder = Icon(LucideIcons.shoppingCart, size: 20, color: dark ? Tw.gray500 : Tw.gray400);
    final status = item['status'];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: dark ? Tw.gray600 : Tw.gray200, borderRadius: BorderRadius.circular(12)),
          child: hasImage
              ? Image.network(image,
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                  // onError hides the <img>, leaving the grey box.
                  errorBuilder: (_, _, _) => const SizedBox.shrink())
              : placeholder,
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            cellText(jsString(item['name'] ?? '—'),
                twText(16, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 2),
            Wrap(spacing: 12, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('$symbol${jsLocale(item['price'] ?? 0)} × ${jsString(item['quantity'] ?? 1)}',
                  style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
              if (jsTruthy(item['track_code']))
                Text(jsString(item['track_code']),
                    style: twText(12, color: dark ? Tw.gray500 : Tw.gray400).copyWith(fontFamily: _mono)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(status == 1 || status == '1' ? 'Active'.tr : 'Inactive'.tr,
                    style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
              ),
            ]),
          ]),
        ),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$symbol${jsLocale(lineTotal)}',
              style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          const SizedBox(height: 2),
          Text(currency, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
        ]),
      ]),
    );
  }
}

// ─── GENERIC POINT DETAILS MODAL ────────────────────────────────────────────

/// Fields that are plumbing rather than form answers, hidden from the card.
const _formdataSystemKeys = ['id', 'created_at', 'updated_at', 'project_id', 'user_id', 'temp_name', 'website_url'];

/// Lucide's star outline, filled amber when lit (`fill-amber-400`).
class AnalyticsStar extends StatelessWidget {
  const AnalyticsStar({super.key, required this.filled, this.size = 16});

  final bool filled;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _StarPainter(filled ? Tw.amber400 : (context.isDark ? Tw.gray600 : Tw.gray300), filled),
      );
}

class _StarPainter extends CustomPainter {
  _StarPainter(this.color, this.filled);

  final Color color;
  final bool filled;

  static const _pts = [
    12.0, 2.0, 15.09, 8.26, 22.0, 9.27, 17.0, 14.14, 18.18, 21.02, //
    12.0, 17.77, 5.82, 21.02, 7.0, 14.14, 2.0, 9.27, 8.91, 8.26,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final path = Path()..moveTo(_pts[0] * s, _pts[1] * s);
    for (var i = 2; i < _pts.length; i += 2) {
      path.lineTo(_pts[i] * s, _pts[i + 1] * s);
    }
    path.close();
    if (filled) canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * s
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.color != color || old.filled != filled;
}

/// Five stars, the first [stars] lit.
Widget starRow(Object? stars, double size) {
  final n = toNum(stars);
  return Row(mainAxisSize: MainAxisSize.min, children: [
    for (var i = 0; i < 5; i++) ...[
      if (i > 0) const SizedBox(width: 2),
      AnalyticsStar(filled: i < n, size: size),
    ],
  ]);
}

class PointDetailsModal extends StatelessWidget {
  const PointDetailsModal({super.key, required this.tab, required this.date, required this.items});

  final PlatformTab tab;
  final String date;
  final List<PlatformRecord> items;

  @override
  Widget build(BuildContext context) {
    final label = tab.label.tr.toLowerCase();
    return ModalShell(
      icon: tab.icon,
      iconBg: tab.bg,
      iconColor: tab.color,
      title: '{items} — {date}'.trf({'items': tab.label.tr, 'date': longDay(date)}),
      subtitle: '{count} {items} on this day'.trf({'count': items.length, 'items': label}),
      maxWidth: 768,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: items.isEmpty
            ? _modalEmpty(context, tab.icon, 'No {items} for this date'.trf({'items': label}), iconColor: tab.color)
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, item) in items.indexed) ...[
                  if (i > 0) const SizedBox(height: 16),
                  _item(context, item, i),
                ],
              ]),
      ),
    );
  }

  Widget _item(BuildContext context, PlatformRecord item, int index) {
    final dark = context.isDark;
    final title = twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900);
    final sub = twText(14, color: dark ? Tw.gray400 : Tw.gray500);
    final label = twText(12, color: dark ? Tw.gray400 : Tw.gray500);
    final value = twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray800);
    final body = twText(14, color: dark ? Tw.gray300 : Tw.gray700);
    String or(Object? v) => v == null ? '—' : jsString(v);

    Widget fieldBox(String l, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          cellText(l, label),
          cellText(v, value),
        ]);

    final Widget content;
    switch (tab.key) {
      case 'users':
        final first = item['first_name'];
        final initial = first is String && first.isNotEmpty ? first[0].toUpperCase() : '?';
        final name = '${item['first_name'] == null ? '' : jsString(item['first_name'])} '
                '${item['last_name'] == null ? '' : jsString(item['last_name'])}'
            .trim();
        content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tab.bg, shape: BoxShape.circle),
              child: Text(initial, style: twText(14, weight: FontWeight.w600, color: tab.color)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                cellText(name.isEmpty ? '—' : name, title),
                cellText(or(item['email']), sub),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          _grid(2, 12, [
            fieldBox('Country'.tr, or(item['country'])),
            fieldBox('City'.tr, or(item['city'])),
            fieldBox('Phone'.tr, or(item['phone'])),
            fieldBox('Joined'.tr, jsTruthy(item['created_at']) ? numericDate(item['created_at']) : '—'),
          ]),
        ]);
      case 'reviews':
        content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                cellText(or(item['name']), title),
                cellText(or(item['email']), sub),
              ]),
            ),
            const SizedBox(width: 12),
            starRow(item['review_star'] ?? 0, 16),
          ]),
          const SizedBox(height: 16),
          Text('“${or(item['review'])}”', style: body.copyWith(fontStyle: FontStyle.italic)),
        ]);
      case 'comments':
        content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: cellText(or(item['name'] ?? item['author']), title)),
            const SizedBox(width: 12),
            Text(jsTruthy(item['created_at']) ? shortTime(item['created_at']) : '—', style: label),
          ]),
          const SizedBox(height: 8),
          Text(or(item['comment'] ?? item['content'] ?? item['body']), style: body),
        ]);
      case 'formdata':
        final fields = item.entries.where((e) => !_formdataSystemKeys.contains(e.key)).toList();
        content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(jsTruthy(item['created_at']) ? shortTime(item['created_at']) : 'Entry #{n}'.trf({'n': index + 1}), style: label),
          const SizedBox(height: 12),
          _grid(2, 12, [
            for (final e in fields) fieldBox(capitalizeWords(e.key.replaceAll('_', ' ')), or(e.value)),
          ]),
        ]);
      default:
        return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Tw.gray50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
      ),
      child: content,
    );
  }
}
