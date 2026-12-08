import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;
import '../../builder_chrome.dart';
import 'funnel_shared.dart';

/// STAT_RANGES.
const funnelStatRanges = [7, 30, 90];

/// react-site/ReactFunnelPanels.jsx → ReactFunnelStatsPanel ("Funnel stats"):
/// a period filter, the totals, visits and revenue per day, and each step.
class ReactFunnelStatsPanel extends StatefulWidget {
  const ReactFunnelStatsPanel({super.key, required this.panel});

  final BuilderPanelContext panel;

  @override
  State<ReactFunnelStatsPanel> createState() => _ReactFunnelStatsPanelState();
}

class _ReactFunnelStatsPanelState extends State<ReactFunnelStatsPanel> {
  var _days = 30;
  Map<String, dynamic>? _stats;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final days = _days;
    try {
      final next = await widget.panel.api.stats(widget.panel.slug, days: days);
      if (mounted && days == _days) setState(() => _stats = next);
    } catch (error) {
      if (!mounted || days != _days) return;
      setState(() => _stats = {});
      widget.panel.notify(funnelErrorMessage(error, 'Could not load the stats.'.tr));
    }
  }

  void _pick(int days) {
    if (days == _days) return;
    // The current numbers stay until the new period's arrive, as on the web.
    setState(() => _days = days);
    _load();
  }

  @override
  Widget build(BuildContext context) => PanelBody(child: _body(context));

  Widget _body(BuildContext context) {
    final stats = _stats;
    if (stats == null) return const FunnelSpinner();
    final dark = context.isDark;

    final totals = stats['totals'] is Map ? Map<String, dynamic>.from(stats['totals'] as Map) : <String, dynamic>{};
    final money = moneyIn(totals['currency']);
    final series = [
      if (stats['series'] is List)
        for (final p in stats['series'] as List)
          if (p is Map) Map<String, dynamic>.from(p),
    ];
    final steps = [
      if (stats['steps'] is List)
        for (final s in stats['steps'] as List)
          if (s is Map) Map<String, dynamic>.from(s),
    ];
    String count(Object? v) => v == null ? '0' : plainValue(v);
    final tiles = [
      ('Visitors'.tr, count(totals['visitors'])),
      ('Customers'.tr, count(totals['customers'])),
      ('Buyers'.tr, count(totals['buyers'])),
      ('Orders'.tr, count(totals['orders'])),
      ('Revenue'.tr, money(totals['revenue'])),
      ('Average order'.tr, money(totals['aov'])),
      ('Conversion'.tr, '${count(totals['conversion_rate'])}%'),
    ];
    final heading = twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900);
    final border = dark ? AppColors.darkBorder : Tw.gray200;
    final columns = MediaQuery.sizeOf(context).width >= 640 ? 3 : 2;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        label: 'Period'.tr,
        child: Wrap(spacing: 4, runSpacing: 4, children: [
          for (final range in funnelStatRanges)
            Semantics(
              selected: _days == range,
              button: true,
              child: TwButton(
                onTap: () => _pick(range),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                color: _days == range ? (dark ? Tw.white : Tw.gray900) : null,
                hoverColor: _days == range ? null : (dark ? Tw.gray800 : Tw.gray100),
                border: _days == range ? null : border,
                child: Text('{n} days'.trf({'n': range}),
                    style: twText(12,
                        weight: FontWeight.w600,
                        color: _days == range ? (dark ? Tw.gray900 : Tw.white) : (dark ? Tw.gray300 : Tw.gray600))),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 24),
      LayoutBuilder(builder: (context, constraints) {
        const gap = 8.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final (label, value) in tiles)
            Container(
              width: width,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Tooltip(
                  message: value,
                  child: Text(value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(18, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                ),
                Text(label, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
              ]),
            ),
        ]);
      }),
      const SizedBox(height: 24),
      // Two measures of different scale, so two charts rather than two axes.
      FunnelDayBars(
        title: 'Visits'.tr,
        series: series,
        valueOf: (p) => numberOf(p['visits']),
        format: (v) => NumberFormat.decimalPattern().format(v),
      ),
      const SizedBox(height: 24),
      FunnelDayBars(title: 'Revenue'.tr, series: series, valueOf: (p) => numberOf(p['revenue']), format: money),
      if (steps.isNotEmpty) ...[
        const SizedBox(height: 24),
        Text('By step'.tr, style: heading),
        const SizedBox(height: 8),
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _StepStats(step: steps[i], index: i, money: money),
        ],
      ],
    ]);
  }
}

class _StepStats extends StatelessWidget {
  const _StepStats({required this.step, required this.index, required this.money});

  final Map<String, dynamic> step;
  final int index;
  final String Function(Object?) money;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final name = '${step['name'] ?? ''}';
    final a = step['a'] is Map ? Map<String, dynamic>.from(step['a'] as Map) : null;
    final b = step['b'] is Map ? Map<String, dynamic>.from(step['b'] as Map) : null;
    final ab = step['ab'] == true || step['ab'] == 1;
    return FunnelCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tooltip(
          message: name,
          child: Text('${index + 1}. $name',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        ),
        const SizedBox(height: 2),
        Text(stepTypeLabel(step['type']), style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
        _StepNumbers(numbers: step, money: money),
        if (ab && a != null && b != null)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (label, numbers) in [('A', a), ('B', b)]) ...[
                if (label == 'B') const SizedBox(height: 6),
                Text(
                    step['ab_winner'] == label.toLowerCase()
                        ? 'Version {version} · winner'.trf({'version': label})
                        : 'Version {version}'.trf({'version': label}),
                    style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
                _StepNumbers(numbers: numbers, money: money),
              ],
            ]),
          ),
      ]),
    );
  }
}

/// counted: `3 visits`, `1 conversion`.
String _visits(Object? count) =>
    count == 1 ? '1 visit'.tr : '{n} visits'.trf({'n': count == null ? 0 : plainValue(count)});

String _conversions(Object? count) =>
    count == 1 ? '1 conversion'.tr : '{n} conversions'.trf({'n': count == null ? 0 : plainValue(count)});

class _StepNumbers extends StatelessWidget {
  const _StepNumbers({required this.numbers, required this.money});

  final Map<String, dynamic> numbers;
  final String Function(Object?) money;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      '${_visits(numbers['visits'])} · ${_conversions(numbers['conversions'])} · ${money(numbers['revenue'])}'
      '${numbers.containsKey('rate') ? ' · ${plainValue(numbers['rate'])}%' : ''}',
      style: twText(12, color: context.isDark ? Tw.gray300 : Tw.gray600),
    ),
  );
}

/// DayBars: one measure over time, one hue, one axis, and the exact number on
/// hover (the latest day otherwise).
class FunnelDayBars extends StatefulWidget {
  const FunnelDayBars({super.key, required this.title, required this.series, required this.valueOf, required this.format});

  final String title;
  final List<Map<String, dynamic>> series;
  final num Function(Map<String, dynamic> point) valueOf;
  final String Function(num value) format;

  @override
  State<FunnelDayBars> createState() => _FunnelDayBarsState();
}

/// formatDay: `Nov 30`.
String formatFunnelDay(Object? day) {
  final date = DateTime.tryParse('${day ?? ''}T00:00:00') ?? DateTime.tryParse('${day ?? ''}');
  return date == null ? '$day' : DateFormat.MMMd().format(date);
}

class _FunnelDayBarsState extends State<FunnelDayBars> {
  int? _active;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final series = widget.series;
    final values = [for (final p in series) widget.valueOf(p)];
    final peak = values.fold<num>(0, (a, b) => b > a ? b : a);
    final shownIndex = _active != null && _active! < series.length ? _active : (series.isEmpty ? null : series.length - 1);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Text(widget.title, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        ),
        if (peak > 0 && shownIndex != null) ...[
          const SizedBox(width: 12),
          Flexible(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${formatFunnelDay(series[shownIndex]['day'])}: '),
                TextSpan(
                  text: widget.format(values[shownIndex]),
                  style: TextStyle(fontWeight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900),
                ),
              ]),
              textAlign: TextAlign.right,
              style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
            ),
          ),
        ],
      ]),
      const SizedBox(height: 8),
      if (peak > 0)
        Semantics(
          image: true,
          label: '{title} per day. Peak {peak}.'.trf({'title': widget.title, 'peak': widget.format(peak)}),
          child: MouseRegion(
            onExit: (_) => setState(() => _active = null),
            child: Container(
              height: 96,
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var i = 0; i < series.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    child: MouseRegion(
                      onEnter: (_) => setState(() => _active = i),
                      child: ColoredBox(
                        color: _active == i ? (dark ? Tw.gray800 : Tw.gray100) : const Color(0x00000000),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            widthFactor: 1,
                            heightFactor: (values[i] / peak).clamp(0, 1).toDouble(),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: dark ? Tw.primary400 : Tw.primary600,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        )
      else
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          decoration: BoxDecoration(
            color: dark ? const Color(0x991F2937) : Tw.gray50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text('None in this period.'.tr,
              textAlign: TextAlign.center, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
        ),
    ]);
  }
}
