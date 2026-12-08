import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;

/// Pieces shared by the React app builder's panels
/// (weviy src/app/(components)/react-site/ReactAppPanels.jsx).

/// reactSiteErrorMessage (reactSiteApi.js): the backend's own words for a failed
/// request (its field errors, else its message), or [fallback] when it sent none.
String appPanelError(Object error, String fallback) {
  if (error is! ApiException) return fallback;
  // No response at all: the connection's own message.
  if (error.statusCode == null) return error.message.isEmpty ? fallback : error.message;
  final body = error.body;
  if (body == null) return fallback;
  if (body is String) return body.trim().isEmpty ? fallback : body;
  if (body is Map) {
    if (error.fieldErrors.isNotEmpty) return error.fieldErrors.values.expand((m) => m).join(' ');
    final message = body['message'] ?? body['error'];
    if (message != null && '$message'.isNotEmpty) return '$message';
  }
  return fallback;
}

/// formatDate: `dateStyle: 'medium', timeStyle: 'short'`, or '' when unreadable.
String appPanelDate(Object? value) {
  if (value == null || '$value'.isEmpty) return '';
  final date = DateTime.tryParse('$value');
  return date == null ? '' : DateFormat('MMM d, y, h:mm a').format(date.toLocal());
}

/// SECTION_LABEL_CLASS: the small uppercase headings.
class AppSectionLabel extends StatelessWidget {
  const AppSectionLabel(this.text, {super.key, this.top = 0});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 10),
    child: Text(
      text.toUpperCase(),
      style: twText(11.5, weight: FontWeight.w800, color: context.isDark ? Tw.gray400 : Tw.gray500).copyWith(letterSpacing: .6),
    ),
  );
}

/// The rounded tinted notes (`rounded-[10px] px-3 py-2.5 text-[13px]`).
enum AppNoteTone { amber, primary, red }

class AppNote extends StatelessWidget {
  const AppNote({super.key, required this.child, this.tone = AppNoteTone.amber});

  final Widget child;
  final AppNoteTone tone;

  static Color foreground(BuildContext context, AppNoteTone tone) {
    final dark = context.isDark;
    return switch (tone) {
      AppNoteTone.amber => dark ? Tw.amber300 : Tw.amber800,
      AppNoteTone.primary => dark ? const Color(0xFFDDD6FE) : const Color(0xFF5B21B6),
      AppNoteTone.red => dark ? Tw.red400 : Tw.red600,
    };
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final bg = switch (tone) {
      AppNoteTone.amber => dark ? const Color(0x3378350F) : Tw.amber50,
      AppNoteTone.primary => dark ? const Color(0x334C1D95) : Tw.primary50,
      AppNoteTone.red => dark ? const Color(0x337F1D1D) : Tw.red50,
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: DefaultTextStyle.merge(style: twText(13, color: foreground(context, tone), lineHeight: 19.5), child: child),
    );
  }
}

/// OUTLINE_SM: the small white bordered button.
class AppOutlineButton extends StatelessWidget {
  const AppOutlineButton({super.key, required this.label, required this.onTap, this.icon, this.height = 32, this.fontSize = 12, this.tooltip});

  final String label;
  final VoidCallback? onTap;
  final Widget? icon;
  final double height;
  final double fontSize;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return TwButton(
      onTap: onTap,
      tooltip: tooltip,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: dark ? Tw.gray800 : Tw.white,
      hoverColor: dark ? Tw.gray700 : Tw.gray50,
      border: dark ? Tw.gray600 : Tw.gray300,
      shadow: Tw.shadowSm,
      alignment: Alignment.center,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[icon!, const SizedBox(width: 6)],
        Text(label, style: twText(fontSize, weight: FontWeight.w700, color: dark ? Tw.gray200 : Tw.gray800)),
      ]),
    );
  }
}

/// PLAY_BTN: Google Play's green.
class PlayButton extends StatelessWidget {
  const PlayButton({super.key, required this.child, required this.onTap, this.height = 32, this.tooltip});

  final Widget child;
  final VoidCallback? onTap;
  final double height;
  final String? tooltip;

  static const green = Color(0xFF01875F);

  @override
  Widget build(BuildContext context) => TwButton(
    onTap: onTap,
    tooltip: tooltip,
    height: height,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    color: green,
    hoverColor: const Color(0xFF016E4E),
    border: green,
    alignment: Alignment.center,
    child: DefaultTextStyle.merge(style: twText(12, weight: FontWeight.w700, color: Tw.white), child: child),
  );
}

/// A rounded pill (`rounded-full px-2.5 py-1 text-[11.5px] font-bold`).
class AppPill extends StatelessWidget {
  const AppPill({super.key, required this.label, required this.background, required this.foreground, this.leading});

  final String label;
  final Color background;
  final Color foreground;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      if (leading != null) ...[leading!, const SizedBox(width: 6)],
      Flexible(child: Text(label, style: twText(11.5, weight: FontWeight.w700, color: foreground))),
    ]),
  );
}

/// PlayIcon: Google Play's four-colour triangle, the same artwork the backend uses.
class PlayIcon extends StatelessWidget {
  const PlayIcon({super.key, this.size = 22});

  final double size;

  static const _svg = '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">'
      '<path fill="#00D7FE" d="M3.6 2.2 13.4 12l-9.8 9.8c-.4-.2-.6-.6-.6-1.1V3.3c0-.5.2-.9.6-1.1z"/>'
      '<path fill="#FFCE00" d="m16.7 15.3-3.3-3.3 3.3-3.3 3.8 2.2c1.1.6 1.1 1.6 0 2.2z"/>'
      '<path fill="#FF3A44" d="M16.7 15.3 13.4 12l-9.8 9.8c.4.4 1 .4 1.7 0z"/>'
      '<path fill="#00F076" d="M16.7 8.7 5.3 2.2c-.7-.4-1.3-.4-1.7 0l9.8 9.8z"/>'
      '</svg>';

  @override
  Widget build(BuildContext context) => SvgPicture.string(_svg, width: size, height: size);
}

/// AppleGlyph: the Apple logo on the iOS build card.
class AppleGlyph extends StatelessWidget {
  const AppleGlyph({super.key, required this.color});

  final Color color;

  static const _svg = '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path fill="#000" d="M16.4 12.6c0-2.6 2.1-3.8 '
      '2.2-3.9-1.2-1.8-3.1-2-3.7-2-1.6-.2-3.1.9-3.9.9s-2-.9-3.4-.9c-1.7 0-3.3 1-4.2 2.6-1.8 3.1-.5 7.7 1.3 10.2.9 1.2 1.9 2.6 3.2 '
      '2.6 1.3-.1 1.8-.8 3.3-.8s2 .8 3.4.8c1.4 0 2.3-1.3 3.1-2.5 1-1.4 1.4-2.8 1.4-2.9-.1 0-2.7-1-2.7-4.1zM13.9 5c.7-.9 1.2-2 '
      '1.1-3.2-1 0-2.3.7-3 1.6-.7.8-1.3 2-1.1 3.1 1.1.1 2.3-.6 3-1.5z"/></svg>';

  @override
  Widget build(BuildContext context) =>
      SvgPicture.string(_svg, width: 20, height: 20, colorFilter: ColorFilter.mode(color, BlendMode.srcIn));
}
