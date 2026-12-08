import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;

/// The pieces the Quick Actions panels share: react-site/ReactSitePanels.jsx
/// (FIELD_CLASS, formatDate, the spinner and the submit button) and
/// reactSiteApi.js (reactSiteErrorMessage).

/// reactSiteErrorMessage: the backend's own words for a failed request — its
/// field errors, else its message, else the body as it came. [fallback] is for
/// a request that got no answer, or an empty one.
String panelErrorMessage(Object error, String fallback) {
  if (error is! ApiException) return fallback;
  // No response at all: the client's own words (timeout, offline…).
  if (error.statusCode == null) return error.message.isEmpty ? fallback : error.message;
  if (error.fieldErrors.isNotEmpty) return error.fieldErrors.values.expand((m) => m).join(' ');
  final body = error.body;
  if (body == null || (body is String && body.trim().isEmpty)) return fallback;
  if (body is! Map) return '$body';
  final message = body['message'];
  if (message is String && message.isNotEmpty) return message;
  if (body['error'] != null) return '${body['error']}';
  final rest = {
    for (final e in body.entries)
      if (!const {'site', 'funnel', 'app', 'trace'}.contains(e.key)) '${e.key}': e.value,
  };
  try {
    return jsonEncode(rest);
  } catch (_) {
    return fallback;
  }
}

/// `error.response.data.errors` of a failed save.
Map<String, List<String>> panelFieldErrors(Object error) => error is ApiException ? error.fieldErrors : const {};

DateTime? _parse(Object? value) {
  if (value == null) return null;
  if (value is num) return DateTime.fromMillisecondsSinceEpoch(value.toInt()).toLocal();
  final raw = '$value'.trim();
  final iso = RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}').hasMatch(raw) ? raw.replaceFirst(' ', 'T') : raw;
  return DateTime.tryParse(iso)?.toLocal();
}

/// `toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' })`.
final _medium = DateFormat('MMM d, y, h:mm a');

/// ReactSitePanels.jsx formatDate: an unreadable value is shown as it came.
String formatPanelDate(Object? value) {
  final date = _parse(value);
  return date == null ? (value == null ? '' : '$value') : _medium.format(date);
}

/// ReactAppPanels.jsx formatDate: an unreadable value shows nothing.
String formatPanelDateOrBlank(Object? value) {
  final date = _parse(value);
  return date == null ? '' : _medium.format(date);
}

/// activityFields.js toDate.
DateTime? parsePanelDate(Object? value) => _parse(value);

/// FIELD_CLASS: rounded-lg, gray-200 border, white (dark-bg) fill, text-sm,
/// a primary ring on focus.
InputDecoration panelFieldDecoration(BuildContext context, {String? hint, bool error = false}) {
  final dark = context.isDark;
  OutlineInputBorder b(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
  final border = error ? (dark ? Tw.red800 : Tw.red300) : (dark ? AppColors.darkBorder : Tw.gray200);
  return InputDecoration(
    hintText: hint,
    isDense: true,
    filled: true,
    fillColor: dark ? AppColors.darkPage : Tw.white,
    hintStyle: twText(14, color: Tw.gray400),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    counterText: '',
    border: b(border),
    enabledBorder: b(border),
    disabledBorder: b(border),
    focusedBorder: b(Tw.primary600.withValues(alpha: .5), 2),
  );
}

TextStyle panelFieldText(BuildContext context, {bool mono = false, double size = 14}) => twText(
  size,
  color: context.isDark ? Tw.white : Tw.gray900,
).copyWith(fontFamily: mono ? 'monospace' : null, fontFamilyFallback: mono ? const ['Consolas', 'Courier New'] : null);

/// `mt-1 text-xs text-red-600`: a field's messages from a 422.
class PanelFieldError extends StatelessWidget {
  const PanelFieldError(this.messages, {super.key});

  final List<String>? messages;

  @override
  Widget build(BuildContext context) {
    final list = messages;
    if (list == null || list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(list.join(' '), style: twText(12, color: context.isDark ? Tw.red400 : Tw.red600)),
    );
  }
}

/// `text-xs text-gray-500` helper line.
class PanelHint extends StatelessWidget {
  const PanelHint(this.text, {super.key, this.top = 4});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: Text(text, style: twText(12, color: context.isDark ? Tw.gray400 : Tw.gray500)),
  );
}

/// `mx-auto mt-8 w-5 h-5 animate-spin text-gray-400`.
class PanelSpinner extends StatelessWidget {
  const PanelSpinner({super.key, this.top = 32});

  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: const Center(child: SpinIcon(size: 20, color: Tw.gray400)),
  );
}

/// The solid primary submit button (`rounded-md bg-primary-600 px-4 py-2`).
class PanelSubmitButton extends StatelessWidget {
  const PanelSubmitButton({
    super.key,
    required this.label,
    required this.onTap,
    this.saving = false,
    this.tooltip,
    this.small = false,
    this.icon,
  });

  final String label;

  /// Null disables it.
  final VoidCallback? onTap;
  final bool saving;
  final String? tooltip;

  /// `px-3 py-1.5 text-xs` (the payment cards).
  final bool small;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => TwButton(
    onTap: onTap,
    tooltip: tooltip,
    radius: small ? 8 : 6,
    color: Tw.primary600,
    hoverColor: Tw.primary700,
    disabledOpacity: .6,
    shadow: small ? Tw.shadowSm : null,
    padding: small ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6) : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      if (saving) ...[
        SpinIcon(size: small ? 14 : 16, color: Tw.white),
        const SizedBox(width: 8),
      ] else if (icon != null) ...[
        Icon(icon, size: 16, color: Tw.white),
        const SizedBox(width: 8),
      ],
      Flexible(child: Text(label, style: twText(small ? 12 : 14, weight: FontWeight.w600, color: Tw.white))),
    ]),
  );
}

/// The light outlined button (`rounded-lg border border-gray-300 bg-white … shadow-sm`).
class PanelOutlineButton extends StatelessWidget {
  const PanelOutlineButton({
    super.key,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    this.textSize = 12,
    this.weight = FontWeight.w600,
  });

  final String label;
  final VoidCallback? onTap;
  final bool danger;
  final EdgeInsets padding;
  final double textSize;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return TwButton(
      onTap: onTap,
      padding: padding,
      color: dark ? Tw.gray800 : Tw.white,
      border: dark ? Tw.gray600 : Tw.gray300,
      hoverColor: danger
          ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50)
          : (dark ? Tw.gray700 : Tw.gray100),
      shadow: Tw.shadowSm,
      disabledOpacity: .6,
      child: Text(
        label,
        style: twText(textSize,
            weight: weight,
            color: danger ? (dark ? Tw.red400 : Tw.red600) : (dark ? Tw.gray200 : Tw.gray700)),
      ),
    );
  }
}
