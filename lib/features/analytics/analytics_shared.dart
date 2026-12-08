import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;

/// analytics/analyticsShared.jsx: formatting, the 24h/7d/30d ranges,
/// skeletons, the empty state and the table pagination bar, plus the
/// JavaScript coercions the module leans on (`||`, `Number()`, `String()`,
/// `toLocaleString()`, `new Date()`), and the table shell every analytics
/// table shares.

// ── Tailwind colours the analytics module uses beyond [Tw] ──────────────────

abstract final class Ta {
  static const blue50 = Color(0xFFEFF6FF);
  static const blue200 = Color(0xFFBFDBFE);
  static const blue400 = Color(0xFF60A5FA);
  static const blue600 = Color(0xFF2563EB);
  static const blue800 = Color(0xFF1E40AF);
  static const blue900 = Color(0xFF1E3A8A);

  static const green50 = Color(0xFFF0FDF4);
  static const green100 = Color(0xFFDCFCE7);
  static const green200 = Color(0xFFBBF7D0);
  static const green300 = Color(0xFF86EFAC);
  static const green400 = Color(0xFF4ADE80);
  static const green600 = Color(0xFF16A34A);
  static const green700 = Color(0xFF15803D);
  static const green800 = Color(0xFF166534);
  static const green900 = Color(0xFF14532D);

  static const amber100 = Color(0xFFFEF3C7);

  static const red100 = Color(0xFFFEE2E2);

  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo200 = Color(0xFFC7D2FE);
  static const indigo400 = Color(0xFF818CF8);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo800 = Color(0xFF3730A3);
  static const indigo900 = Color(0xFF312E81);

  static const purple50 = Color(0xFFFAF5FF);
  static const purple200 = Color(0xFFE9D5FF);
  static const purple400 = Color(0xFFC084FC);
  static const purple600 = Color(0xFF9333EA);
  static const purple800 = Color(0xFF6B21A8);
  static const purple900 = Color(0xFF581C87);
}

/// `#rrggbb` → Color.
Color hexColor(String hex) {
  final h = hex.replaceFirst('#', '');
  final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
  return v == null ? Tw.gray400 : Color(v);
}

// ── JavaScript coercions ────────────────────────────────────────────────────

/// JS truthiness.
bool jsTruthy(Object? v) =>
    v != null && v != false && v != 0 && v != '' && !(v is double && v.isNaN);

/// `a || b || c` — the first truthy value, else null.
Object? jsOr(List<Object?> values) {
  for (final v in values) {
    if (jsTruthy(v)) return v;
  }
  return null;
}

/// `Number(v)`, with NaN folded to 0 (every caller guards it that way).
num toNum(Object? v) {
  if (v is num) return v.isNaN ? 0 : v;
  if (v is bool) return v ? 1 : 0;
  if (v is String) return v.trim().isEmpty ? 0 : (num.tryParse(v.trim()) ?? 0);
  return 0;
}

/// Whether `Number(v)` is NaN.
bool _isNaN(Object? v) {
  if (v == null) return false;
  if (v is num) return v.isNaN;
  if (v is bool) return false;
  if (v is String) return v.trim().isNotEmpty && num.tryParse(v.trim()) == null;
  return true;
}

/// `String(v)`.
String jsString(Object? v) {
  if (v == null) return 'null';
  if (v is double) return v == v.truncateToDouble() && v.isFinite ? v.toInt().toString() : v.toString();
  if (v is List) return v.map((e) => e == null ? '' : jsString(e)).join(',');
  if (v is Map) return '[object Object]';
  return '$v';
}

final _locale = NumberFormat('#,##0.###', 'en_US');

/// `v.toLocaleString()`: numbers get grouping, strings come back unchanged.
String jsLocale(Object? v) => v is num ? _locale.format(v) : jsString(v);

/// CSS `text-transform: capitalize`.
String capitalizeWords(String s) =>
    s.split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');

// ── FORMATTING ──────────────────────────────────────────────────────────────

/// 999 → "999", 1500 → "1.5k". Null-safe so a missing stat renders "0".
String formatNumber(Object? n) {
  if (n == null || _isNaN(n)) return '0';
  final value = toNum(n);
  return value >= 1000 ? '${(value / 1000).toStringAsFixed(1)}k' : jsString(value.toDouble());
}

final _dateOnly = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// `new Date(v)`; null when it would be an Invalid Date. Date-only strings
/// are UTC midnight, like JavaScript.
DateTime? jsDate(Object? v) {
  if (v is DateTime) return v;
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
  if (v is! String || v.trim().isEmpty) return null;
  final s = v.trim();
  if (_dateOnly.hasMatch(s)) {
    final d = DateTime.tryParse(s);
    return d == null ? null : DateTime.utc(d.year, d.month, d.day);
  }
  return DateTime.tryParse(s);
}

/// ISO timestamp → "YYYY-MM-DD" (UTC), the key the platform chart and its
/// click-through modal group rows by. '' for anything unparseable.
String dateKey(Object? iso) {
  if (!jsTruthy(iso)) return '';
  final parsed = jsDate(iso);
  if (parsed == null) {
    debugPrint('⚠️ [analytics] Unparseable date on a record: $iso');
    return '';
  }
  return DateFormat('yyyy-MM-dd').format(parsed.toUtc());
}

/// A "YYYY-MM-DD" key as a calendar date.
DateTime? dayOf(String key) {
  final d = DateTime.tryParse(key);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

String _fmt(Object? v, String pattern) {
  final d = jsDate(v);
  return d == null ? 'Invalid Date'.tr : DateFormat(pattern).format(d.toLocal());
}

/// `toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })`.
String shortDate(Object? v) => _fmt(v, 'MMM d, y');

/// `toLocaleDateString()` in en-US.
String numericDate(Object? v) => _fmt(v, 'M/d/y');

/// `toLocaleTimeString('en-US', { hour: '2-digit', minute: '2-digit' })`.
String shortTime(Object? v) => _fmt(v, 'hh:mm a');

/// A day key as "Friday, November 20" (modal titles).
String longDay(String key) {
  final d = dayOf(key);
  return d == null ? 'Invalid Date'.tr : DateFormat('EEEE, MMMM d').format(d);
}

/// A day key as "Nov 20" (chart labels).
String chartDay(String key) {
  final d = dayOf(key);
  return d == null ? 'Invalid Date'.tr : DateFormat('MMM d').format(d);
}

// ── DATE RANGES ─────────────────────────────────────────────────────────────

/// The 24h / 7d / 30d switch. `statsKey` is how project-statistics keys its
/// buckets; `detailsRange` is the `time_range` the details endpoint expects.
class DateRange {
  const DateRange(this.value, this.label, this.statsKey, this.detailsRange, this.caption);

  final String value;

  /// English; translate where shown (`label.tr`), as with [caption].
  final String label;
  final String statsKey;
  final String detailsRange;
  final String caption;
}

const dateRanges = [
  DateRange('24h', /*tr*/ '24h', 'today', 'today', /*tr*/ 'Today'),
  DateRange('7d', /*tr*/ '7d', 'week', 'week', /*tr*/ 'This Week'),
  DateRange('30d', /*tr*/ '30d', 'month', 'month', /*tr*/ 'This Month'),
];

DateRange rangeByValue(String value) => dateRanges.firstWhere((r) => r.value == value, orElse: () => dateRanges[2]);

// ── SKELETON / EMPTY ────────────────────────────────────────────────────────

/// `animate-pulse bg-gray-200 dark:bg-gray-700 rounded-xl`.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height, this.radius = 12, this.light = false});

  final double? height;
  final double radius;

  /// `bg-gray-100 dark:bg-gray-800` (the table and modal row placeholders).
  final bool light;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
  late final _opacity = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: .5).chain(CurveTween(curve: const Cubic(.4, 0, .6, 1))), weight: 1),
    TweenSequenceItem(tween: Tween(begin: .5, end: 1.0).chain(CurveTween(curve: const Cubic(.4, 0, .6, 1))), weight: 1),
  ]).animate(_controller);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final color = widget.light ? (dark ? Tw.gray800 : Tw.gray100) : (dark ? Tw.gray700 : Tw.gray200);
    return FadeTransition(
      opacity: _opacity,
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(widget.radius)),
      ),
    );
  }
}

/// Five `animate-pulse` bars (`p-6 space-y-3`), the table and modal loaders.
class SkeletonRows extends StatelessWidget {
  const SkeletonRows({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          for (var i = 0; i < 5; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            Skeleton(height: height, radius: 8, light: true),
          ],
        ]),
      );
}

class AnalyticsEmptyState extends StatelessWidget {
  const AnalyticsEmptyState({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final color = context.isDark ? Tw.gray500 : Tw.gray400;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 40, color: color.withValues(alpha: color.a * .3)),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center, style: twText(14, color: color)),
      ]),
    );
  }
}

// ── MODAL BEHAVIOUR ─────────────────────────────────────────────────────────

/// useLockedModal: Esc closes. The scroll lock is implicit — a dialog route
/// already keeps the wheel off the page behind it.
class EscToClose extends StatelessWidget {
  const EscToClose({super.key, required this.onClose, required this.child});

  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
        child: Focus(autofocus: true, child: child),
      );
}

// ── TABLE PAGINATION ────────────────────────────────────────────────────────

class TablePagination extends StatelessWidget {
  const TablePagination({
    super.key,
    required this.currentPage,
    required this.totalPages,
    required this.totalItems,
    required this.pageSize,
    required this.onPageChange,
  });

  final int currentPage;
  final int totalPages;
  final int totalItems;
  final int pageSize;
  final ValueChanged<int> onPageChange;

  /// Page numbers with ellipsis (null), so a 40-page table never overflows.
  static List<int?> pagesFor(int currentPage, int totalPages) {
    if (totalPages <= 7) return [for (var i = 1; i <= totalPages; i++) i];
    if (currentPage <= 4) return [1, 2, 3, 4, 5, null, totalPages];
    if (currentPage >= totalPages - 3) {
      return [1, null, totalPages - 4, totalPages - 3, totalPages - 2, totalPages - 1, totalPages];
    }
    return [1, null, currentPage - 1, currentPage, currentPage + 1, null, totalPages];
  }

  @override
  Widget build(BuildContext context) {
    if (totalPages <= 1) return const SizedBox.shrink();
    final dark = context.isDark;
    final start = (currentPage - 1) * pageSize + 1;
    final end = math.min(currentPage * pageSize, totalItems);
    final muted = dark ? Tw.gray400 : Tw.gray500;
    final strong = TextStyle(fontWeight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700);

    Widget arrow(IconData icon, String label, bool enabled, int to) => Hoverable(
          tooltip: label,
          onTap: enabled ? () => onPageChange(to) : null,
          builder: (hover) => Opacity(
            opacity: enabled ? 1 : .4,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: hover && enabled ? (dark ? Tw.gray800 : Tw.gray100) : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: muted),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        border: Border(top: BorderSide(color: dark ? Tw.gray700.withValues(alpha: .6) : Tw.gray100)),
      ),
      child: Row(children: [
        Expanded(
          child: Text.rich(
            TextSpan(style: twText(12, color: muted), children: [
              // One whole sentence for translators; the two numbers stay bold.
              for (final part in 'Showing {range} of {total}'.tr.split(RegExp(r'(?=\{range\}|\{total\})|(?<=\{range\}|\{total\})')))
                switch (part) {
                  '{range}' => TextSpan(text: '$start–$end', style: strong),
                  '{total}' => TextSpan(text: '$totalItems', style: strong),
                  _ => TextSpan(text: part),
                },
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 12),
        arrow(LucideIcons.chevronLeft, 'Previous page'.tr, currentPage != 1, currentPage - 1),
        const SizedBox(width: 4),
        for (final (i, p) in pagesFor(currentPage, totalPages).indexed) ...[
          if (p == null)
            Padding(
              key: ValueKey('ellipsis-$i'),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('…', style: twText(14, color: dark ? Tw.gray500 : Tw.gray400)),
            )
          else
            Hoverable(
              onTap: () => onPageChange(p),
              builder: (hover) {
                final active = p == currentPage;
                return Container(
                  constraints: const BoxConstraints(minWidth: 32),
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active ? Ta.blue600 : (hover ? (dark ? Tw.gray800 : Tw.gray100) : null),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: active ? Tw.shadowSm : null,
                  ),
                  child: Text('$p',
                      style: twText(12,
                          weight: FontWeight.w500, color: active ? Tw.white : (dark ? Tw.gray300 : Tw.gray600))),
                );
              },
            ),
          const SizedBox(width: 4),
        ],
        arrow(LucideIcons.chevronRight, 'Next page'.tr, currentPage != totalPages, currentPage + 1),
      ]),
    );
  }
}

// ── TABLE SHELL ─────────────────────────────────────────────────────────────

/// A column: header label and the width it gets before the table stretches
/// to fill (`w-full`). Wider tables scroll sideways (`overflow-x-auto`).
class TCol {
  const TCol(this.label, this.width);

  final String label;
  final double width;
}

/// One line, ellipsis — `truncate` / `whitespace-nowrap`.
Widget cellText(String text, TextStyle style) =>
    Text(text, style: style, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis);

/// The `<table>` every analytics view uses: a header row on gray-50 that stays
/// put (`sticky top-0`) while the rows scroll, divided rows with a hover tint,
/// and an empty row spanning every column. Needs a bounded height above it.
class AnalyticsTable extends StatefulWidget {
  const AnalyticsTable({
    super.key,
    required this.columns,
    required this.rowCount,
    required this.cell,
    required this.empty,
    this.cellPadding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.headerPadding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.solidDivider = false,
  });

  final List<TCol> columns;
  final int rowCount;
  final Widget Function(int row, int col) cell;
  final Widget empty;
  final EdgeInsets cellPadding;
  final EdgeInsets headerPadding;

  /// `divide-gray-700` rather than `divide-gray-700/60` in dark mode.
  final bool solidDivider;

  @override
  State<AnalyticsTable> createState() => _AnalyticsTableState();
}

class _AnalyticsTableState extends State<AnalyticsTable> {
  final _h = ScrollController();
  final _v = ScrollController();

  @override
  void dispose() {
    _h.dispose();
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LayoutBuilder(builder: (context, constraints) {
      final natural = widget.columns.fold<double>(0, (s, c) => s + c.width);
      final available = constraints.maxWidth.isFinite ? constraints.maxWidth : natural;
      final scale = available > natural ? available / natural : 1.0;
      final widths = [for (final c in widget.columns) c.width * scale];
      final tableWidth = math.max(natural, available);

      final header = Container(
        color: dark ? Tw.gray800 : Tw.gray50,
        child: Row(children: [
          for (final (i, c) in widget.columns.indexed)
            SizedBox(
              width: widths[i],
              child: Padding(
                padding: widget.headerPadding,
                child: cellText(
                  c.label,
                  twText(12, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray600)
                      .copyWith(letterSpacing: .6),
                ),
              ),
            ),
        ]),
      );

      final divider = dark ? (widget.solidDivider ? Tw.gray700 : Tw.gray700.withValues(alpha: .6)) : Tw.gray100;
      final hoverBg = dark ? (widget.solidDivider ? Tw.gray800.withValues(alpha: .6) : Tw.gray800.withValues(alpha: .5)) : Tw.gray50;

      final Widget body = widget.rowCount == 0
          ? widget.empty
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var r = 0; r < widget.rowCount; r++)
                Hoverable(
                  builder: (hover) => AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    decoration: BoxDecoration(
                      color: hover ? hoverBg : null,
                      border: r == 0 ? null : Border(top: BorderSide(color: divider)),
                    ),
                    child: Row(children: [
                      for (var c = 0; c < widths.length; c++)
                        SizedBox(width: widths[c], child: Padding(padding: widget.cellPadding, child: widget.cell(r, c))),
                    ]),
                  ),
                ),
            ]);

      final table = SizedBox(
        width: tableWidth,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          header,
          Flexible(
            child: Scrollbar(
              controller: _v,
              child: SingleChildScrollView(controller: _v, child: body),
            ),
          ),
        ]),
      );

      if (tableWidth <= available) return table;
      return SingleChildScrollView(controller: _h, scrollDirection: Axis.horizontal, child: table);
    });
  }
}
