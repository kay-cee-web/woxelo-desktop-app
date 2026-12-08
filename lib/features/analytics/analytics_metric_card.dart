import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'analytics_shared.dart';

/// analytics/AnalyticsMetricCard.jsx: one headline number with a sparkline
/// under it. Icon + label on the left, "View Details" top-right, the value
/// beneath, and a fixed-height chart block pinned to the bottom so cards in a
/// row line up.
///
/// The chart is either [series] (buckets drawn as a smooth trend line, with
/// [activeSeriesKey] marking the bucket in view) or [chart] (any widget, e.g.
/// [AnalyticsLiveIndicator]); [chart] wins if both are given.

/// Every chart block is this tall, so the four cards' baselines agree.
const _chartBlock = 74.0;

/// One bucket of a card's mini chart.
class SeriesPoint {
  const SeriesPoint({required this.key, required this.label, required this.value});

  final String key;
  final String label;
  final Object? value;
}

class AnalyticsMetricCard extends StatelessWidget {
  const AnalyticsMetricCard({
    super.key,
    this.icon,
    this.iconBg = const Color(0xFFF3F4F6),
    this.iconColor = const Color(0xFF4B5563),
    this.accentColor,
    required this.label,
    required this.value,
    this.caption = '',
    this.loading = false,
    this.onViewDetails,
    this.viewDetailsLabel,
    this.series,
    this.activeSeriesKey,
    this.chart,
    this.emptyChartLabel,
  });

  final IconData? icon;
  final Color iconBg;
  final Color iconColor;
  final Color? accentColor;
  final String label;
  final String value;
  final String caption;
  final bool loading;
  final VoidCallback? onViewDetails;
  /// Defaults to "View Details"; pass an already translated label.
  final String? viewDetailsLabel;
  final List<SeriesPoint>? series;
  final String? activeSeriesKey;
  final Widget? chart;
  /// Defaults to "No data yet"; pass an already translated label.
  final String? emptyChartLabel;

  @override
  Widget build(BuildContext context) {
    if (loading) return const Skeleton(height: 196);
    final dark = context.isDark;
    final chartAccent = accentColor ?? iconColor;
    // The words are noise on a narrow card (below lg) — the arrow carries it.
    final showWords = MediaQuery.sizeOf(context).width >= 1024;
    final viewDetailsLabel = this.viewDetailsLabel ?? 'View Details'.tr;

    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: dark ? Tw.gray800 : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: hover ? (dark ? Tw.gray600 : Tw.gray200) : (dark ? Tw.gray700 : Tw.gray100)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // ── Header: identity left, drill-in right ──
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Row(children: [
                if (icon != null) ...[
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(8)),
                    child: Icon(icon, size: 18, color: iconColor),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    cellText(label,
                        twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900, lineHeight: 17.5)),
                    const SizedBox(height: 2),
                    cellText(caption, twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                  ]),
                ),
              ]),
            ),
            if (onViewDetails != null) ...[
              const SizedBox(width: 8),
              Hoverable(
                onTap: onViewDetails,
                tooltip: viewDetailsLabel,
                builder: (hover) {
                  final color = dark
                      ? (hover ? Tw.primary300 : Tw.primary400)
                      : (hover ? Tw.primary700 : Tw.primary600);
                  return Semantics(
                    button: true,
                    label: viewDetailsLabel,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (showWords) Text(viewDetailsLabel, style: twText(12, weight: FontWeight.w600, color: color)),
                      const SizedBox(width: 2),
                      Icon(LucideIcons.arrowUpRight, size: 14, color: color),
                    ]),
                  );
                },
              ),
            ],
          ]),
          const SizedBox(height: 14),
          // ── Headline number ──
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 32,
              height: 1,
              fontWeight: FontWeight.w700,
              color: dark ? Tw.white : Tw.gray900,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 14),
          // ── Chart, pinned to the bottom ──
          chart ??
              MiniTrendChart(
                series: series,
                activeKey: activeSeriesKey,
                accentColor: chartAccent,
                emptyLabel: emptyChartLabel ?? 'No data yet'.tr,
              ),
        ]),
      ),
    );
  }
}

// ── MiniTrendChart ──────────────────────────────────────────────────────────

/// Insets inside the 0–100 square, so the stroke and marker are not clipped.
const _xInset = 3.0;
const _yTop = 18.0;
const _yBottom = 82.0;

/// Curve tightness, low enough that the line can't overshoot the insets.
const _tension = 0.18;

/// Sparkline across the buckets. The line is drawn in a 0–100 square stretched
/// to the card with an even stroke; only the bucket in view gets a marker.
class MiniTrendChart extends StatelessWidget {
  const MiniTrendChart({
    super.key,
    required this.series,
    required this.activeKey,
    required this.accentColor,
    required this.emptyLabel,
  });

  final List<SeriesPoint>? series;
  final String? activeKey;
  final Color accentColor;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final s = series;
    if (s == null || s.isEmpty) {
      return CustomPaint(
        painter: _DashedBox(color: dark ? Tw.gray700 : Tw.gray200),
        child: Container(
          height: _chartBlock,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: dark ? Tw.gray800.withValues(alpha: .5) : Tw.gray50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(emptyLabel, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
        ),
      );
    }

    final values = [for (final b in s) toNum(b.value)];
    final max = values.reduce((a, b) => a > b ? a : b);
    final points = <Offset>[
      for (final (i, v) in values.indexed)
        Offset(
          s.length == 1 ? 50 : _xInset + i * ((100 - _xInset * 2) / (s.length - 1)),
          max > 0 ? _yBottom - (v / max) * (_yBottom - _yTop) : (_yTop + _yBottom) / 2,
        ),
    ];
    bool isActive(int i) => activeKey == null || s[i].key == activeKey;
    final summary = s.map((b) => '${b.label}: ${jsString(b.value)}').join(', ');

    return SizedBox(
      height: _chartBlock,
      child: Column(children: [
        Expanded(
          child: Semantics(
            label: summary,
            child: LayoutBuilder(builder: (context, c) {
              final size = Size(c.maxWidth, c.maxHeight);
              return Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(child: CustomPaint(painter: _TrendPainter(points, accentColor))),
                for (final (i, p) in points.indexed)
                  if (isActive(i))
                    Positioned(
                      left: p.dx / 100 * size.width - 4,
                      top: p.dy / 100 * size.height - 4,
                      child: Tooltip(
                        message: '${s[i].label}: ${formatNumber(values[i])}',
                        child: Container(
                          key: ValueKey('trend-marker-${s[i].key}'),
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: accentColor,
                            shape: BoxShape.circle,
                            // ring-2 ring-white dark:ring-gray-800 sits outside the dot.
                            boxShadow: [BoxShadow(color: dark ? Tw.gray800 : Tw.white, spreadRadius: 2)],
                          ),
                        ),
                      ),
                    ),
              ]);
            }),
          ),
        ),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final (i, b) in s.indexed)
            Flexible(
              child: Text(
                b.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(10,
                    lineHeight: 16,
                    weight: isActive(i) ? FontWeight.w600 : FontWeight.w400,
                    color: isActive(i) ? (dark ? Tw.gray300 : Tw.gray600) : (dark ? Tw.gray600 : Tw.gray300)),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.points, this.color);

  /// In the 0–100 square.
  final List<Offset> points;
  final Color color;

  /// Catmull-Rom through the points as cubic beziers; end points duplicate
  /// their neighbour so the curve starts and finishes cleanly.
  Path _line(Size size) {
    Offset px(Offset p) => Offset(p.dx / 100 * size.width, p.dy / 100 * size.height);
    final path = Path()..moveTo(px(points[0]).dx, px(points[0]).dy);
    for (var i = 0; i < points.length - 1; i++) {
      final prev = i > 0 ? points[i - 1] : points[i];
      final curr = points[i];
      final next = points[i + 1];
      final after = i + 2 < points.length ? points[i + 2] : next;
      final cp1 = px(curr + (next - prev) * _tension);
      final cp2 = px(next - (after - curr) * _tension);
      final end = px(next);
      path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, end.dx, end.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = _line(size);
    final area = Path.from(line)
      ..lineTo(points.last.dx / 100 * size.width, size.height)
      ..lineTo(points.first.dx / 100 * size.width, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .24), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.color != color || old.points.toString() != points.toString();
}

/// `border border-dashed` around the empty chart block.
class _DashedBox extends CustomPainter {
  _DashedBox({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.5), const Radius.circular(8)));
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 6) {
        canvas.drawPath(metric.extractPath(d, d + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBox old) => old.color != color;
}

// ── AnalyticsLiveIndicator ──────────────────────────────────────────────────

/// Stand-in chart for a live count: a pinging dot when anyone is on the site,
/// a flat grey state when nobody is.
class AnalyticsLiveIndicator extends StatelessWidget {
  const AnalyticsLiveIndicator({super.key, this.count = 0, this.accentColor = const Color(0xFF16A34A)});

  final Object? count;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final isLive = toNum(count) > 0;
    return Container(
      height: _chartBlock,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: dark ? Tw.gray800.withValues(alpha: .5) : Tw.gray50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray100),
      ),
      child: Row(children: [
        SizedBox(
          width: 10,
          height: 10,
          child: Stack(clipBehavior: Clip.none, children: [
            if (isLive) Positioned.fill(child: _Ping(color: accentColor)),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(color: isLive ? accentColor : const Color(0xFF9CA3AF), shape: BoxShape.circle),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            cellText(isLive ? '{count} on the site now'.trf({'count': formatNumber(count)}) : 'Nobody on the site'.tr,
                twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900, lineHeight: 17.5)),
            cellText(isLive ? 'Updated on each refresh'.tr : 'Live count, not tied to the range'.tr,
                twText(11, color: dark ? Tw.gray400 : Tw.gray500)),
          ]),
        ),
      ]),
    );
  }
}

/// `animate-ping`: scale to 2× and fade out, once a second.
class _Ping extends StatefulWidget {
  const _Ping({required this.color});

  final Color color;

  @override
  State<_Ping> createState() => _PingState();
}

class _PingState extends State<_Ping> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = const Cubic(0, 0, .2, 1).transform(_controller.value);
          return Transform.scale(
            scale: 1 + t,
            child: Opacity(
              opacity: .6 * (1 - t),
              child: DecoratedBox(decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle)),
            ),
          );
        },
      );
}
