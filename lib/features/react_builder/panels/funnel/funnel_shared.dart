import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;
import '../../react_builder_api.dart';

/// Shared pieces of react-site/ReactFunnelPanels.jsx (and the helpers it
/// imports from ReactSitePanels.jsx and reactSiteApi.js).

const _genericFailure = 'Something went wrong. Please try again.';

/// reactSiteErrorMessage: the backend's own words, else [fallback].
String funnelErrorMessage(Object error, String fallback) {
  if (error is ApiException) {
    final message = error.message.trim();
    return message.isEmpty || message == _genericFailure ? fallback : message;
  }
  return fallback;
}

/// The field errors of a 422 (`steps.0.name` → messages), or none.
Map<String, List<String>> funnelFieldErrors(Object error) => error is ApiException ? error.fieldErrors : const {};

/// fieldLabel: `total_spent` → `total spent`.
String fieldLabel(String key) => key.replaceAll('_', ' ');

/// CSS `capitalize`: each word's first letter in upper case.
String capitalizeWords(String text) =>
    text.split(' ').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');

/// A number as JavaScript prints it (12, not 12.0).
String plainValue(Object? value) {
  if (value is double && value == value.truncateToDouble() && value.isFinite) return value.toInt().toString();
  return '$value';
}

/// fieldValue: objects as JSON, anything else as text.
String fieldValue(Object? value) => value is Map || value is List ? jsonEncode(value) : plainValue(value);

/// hasValue.
bool hasValue(Object? value) => value != null && value != '';

/// `Number(value) || 0`.
num numberOf(Object? value) {
  if (value is num) return value.isNaN ? 0 : value;
  if (value is bool) return value ? 1 : 0;
  return num.tryParse('${value ?? ''}'.trim()) ?? 0;
}

/// moneyIn(currency): Intl currency, or the plain value and code when the
/// currency is missing or not a code.
String Function(Object? value) moneyIn(Object? currency) {
  final code = currency is String ? currency.trim().toUpperCase() : '';
  return (value) {
    if (RegExp(r'^[A-Z]{3}$').hasMatch(code)) {
      try {
        return NumberFormat.simpleCurrency(name: code).format(numberOf(value));
      } catch (_) {}
    }
    return '${value == null ? 0 : plainValue(value)} ${currency is String ? currency : ''}'.trim();
  };
}

/// formatDate (ReactSitePanels.jsx): medium date, short time.
String formatFunnelDate(Object? value) {
  final date = DateTime.tryParse('${value ?? ''}');
  return date == null ? '${value ?? ''}' : DateFormat.yMMMd().add_jm().format(date.toLocal());
}

/// STEP_TYPE_LABELS.
const stepTypeLabels = {
  'optin': /*tr*/ 'Opt-in',
  'sales': /*tr*/ 'Sales page',
  'checkout': /*tr*/ 'Checkout',
  'upsell': /*tr*/ 'Upsell',
  'downsell': /*tr*/ 'Downsell',
  'thankyou': /*tr*/ 'Thank you',
};

String stepTypeLabel(Object? type) {
  final known = stepTypeLabels['$type'];
  if (known != null) return known.tr;
  final raw = type == null || type == '' ? 'Step'.tr : '$type';
  return fieldLabel(raw);
}

/// Spinner: a centred spinning loader.
class FunnelSpinner extends StatelessWidget {
  const FunnelSpinner({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 32),
    child: Center(child: SpinIcon(size: 20, color: Tw.gray400)),
  );
}

/// Empty: a centred grey line.
class FunnelEmpty extends StatelessWidget {
  const FunnelEmpty(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Text(text, textAlign: TextAlign.center, style: twText(14, color: context.isDark ? Tw.gray400 : Tw.gray500)),
  );
}

/// `rounded-lg border p-3`: one row of a list.
class FunnelCard extends StatelessWidget {
  const FunnelCard({super.key, required this.child, this.padding = const EdgeInsets.all(12)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: context.isDark ? AppColors.darkBorder : Tw.gray200),
    ),
    child: child,
  );
}

/// Fields: every filled field of [row] as a label and its value.
class FunnelFields extends StatelessWidget {
  const FunnelFields({super.key, required this.row, this.skip = const []});

  final Map<String, dynamic> row;
  final List<String> skip;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final entries = row.entries.where((e) => hasValue(e.value) && !skip.contains(e.key)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < entries.length; i++)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(capitalizeWords(fieldLabel(entries[i].key)), style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(fieldValue(entries[i].value), style: twText(12, color: dark ? Tw.gray100 : Tw.gray900)),
            ),
          ]),
        ),
    ]);
  }
}

/// OUTLINE_SMALL_BUTTON_CLASS: a small outlined button with an icon.
class FunnelOutlineButton extends StatelessWidget {
  const FunnelOutlineButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.leading,
    this.tooltip,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Widget? leading;
  final String? tooltip;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = danger ? (dark ? Tw.red400 : Tw.red600) : (dark ? Tw.gray200 : Tw.gray700);
    return TwButton(
      onTap: onTap,
      tooltip: tooltip,
      disabledOpacity: .6,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: dark ? Tw.gray800 : Tw.white,
      hoverColor: dark ? Tw.gray700 : Tw.gray100,
      border: dark ? Tw.gray600 : Tw.gray300,
      shadow: Tw.shadowSm,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (leading != null) leading! else if (icon != null) Icon(icon, size: 14, color: fg),
        if (leading != null || icon != null) const SizedBox(width: 6),
        Flexible(child: Text(label, style: twText(12, weight: FontWeight.w600, color: fg))),
      ]),
    );
  }
}

/// PagedRows: the first page, then "Load more" until the last.
class FunnelPagedRows extends StatefulWidget {
  const FunnelPagedRows({
    super.key,
    required this.load,
    required this.emptyText,
    required this.errorText,
    required this.onNotify,
    required this.rowBuilder,
    this.header,
  });

  final Future<ReactPage> Function(int page) load;
  final String emptyText;
  final String errorText;
  final void Function(String message) onNotify;
  final Widget Function(BuildContext context, Map<String, dynamic> row) rowBuilder;
  final Widget? header;

  @override
  State<FunnelPagedRows> createState() => _FunnelPagedRowsState();
}

class _FunnelPagedRowsState extends State<FunnelPagedRows> {
  List<Map<String, dynamic>>? _items;
  var _currentPage = 0;
  var _lastPage = 1;
  var _total = 0;
  var _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _loadPage(1);
  }

  Future<void> _loadPage(int page) async {
    try {
      final result = await widget.load(page);
      if (!mounted) return;
      setState(() {
        _items = page == 1 ? [...result.items] : [...?_items, ...result.items];
        _currentPage = result.currentPage;
        _lastPage = result.lastPage;
        _total = result.total;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _items ??= []);
      widget.onNotify(funnelErrorMessage(error, widget.errorText));
    }
  }

  Future<void> _more() async {
    setState(() => _loadingMore = true);
    await _loadPage(_currentPage + 1);
    if (mounted) setState(() => _loadingMore = false);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) return const FunnelSpinner();
    final dark = context.isDark;
    final gap = <Widget>[];
    void add(Widget w) => gap.addAll([if (gap.isNotEmpty) const SizedBox(height: 12), w]);

    if (widget.header != null) add(widget.header!);
    if (items.isEmpty) {
      add(FunnelEmpty(widget.emptyText));
    } else {
      add(Text('{total} total'.trf({'total': _total}), style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)));
      for (final row in items) {
        add(widget.rowBuilder(context, row));
      }
      if (_currentPage < _lastPage) {
        add(TwButton(
          onTap: _loadingMore ? null : _more,
          disabledOpacity: .6,
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          radius: 6,
          border: dark ? AppColors.darkBorder : Tw.gray200,
          hoverColor: dark ? Tw.gray800 : Tw.gray100,
          child: Text(_loadingMore ? 'Loading…'.tr : 'Load more'.tr,
              style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700)),
        ));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: gap);
  }
}
