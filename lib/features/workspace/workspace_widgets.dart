import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;

/// The colours workspace/[id]/page.jsx uses over and over.
class WsTone {
  WsTone(BuildContext context) : dark = context.isDark;

  final bool dark;

  /// border-gray-200 dark:border-dark-border
  Color get border => dark ? Tw.darkBorder : Tw.gray200;

  /// border-gray-100 (table rows)
  Color get rowBorder => dark ? Tw.darkBorder : Tw.gray100;

  /// text-gray-900 dark:text-white
  Color get strong => dark ? Tw.white : Tw.gray900;

  /// text-gray-500 dark:text-gray-400
  Color get muted => dark ? Tw.gray400 : Tw.gray500;

  /// text-gray-400 dark:text-gray-500
  Color get faint => dark ? Tw.gray500 : Tw.gray400;

  /// bg-white dark:bg-dark-card (modals)
  Color get card => dark ? Tw.darkCard : Tw.white;

  /// bg-white dark:bg-dark-bg (inputs)
  Color get input => dark ? Tw.darkBg : Tw.white;

  /// hover:bg-gray-50 dark:hover:bg-dark-border
  Color get hover => dark ? Tw.darkBorder : Tw.gray50;
}

/// SectionCard: `rounded-xl border p-6`, no fill.
class WsCard extends StatelessWidget {
  const WsCard({super.key, required this.child, this.padding = const EdgeInsets.all(24)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: WsTone(context).border),
        ),
        child: child,
      );
}

/// StatCard: label + icon, a big value, a muted sub line.
class WsStatCard extends StatelessWidget {
  const WsStatCard({super.key, required this.label, required this.value, this.icon, this.sub});

  final String label;
  final String value;
  final IconData? icon;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 180),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: t.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(child: Text(label, style: twText(14, color: t.muted))),
          if (icon != null) Icon(icon, size: 16, color: t.faint),
        ]),
        const SizedBox(height: 12),
        Text(value, style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: t.strong)),
        if (sub != null) ...[
          const SizedBox(height: 4),
          Text(sub!, style: twText(14, color: t.faint)),
        ],
      ]),
    );
  }
}

/// The red "Could not load …  Try again" banner.
class WsErrorBanner extends StatelessWidget {
  const WsErrorBanner({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final color = dark ? Tw.red400 : Tw.red600;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.red800 : Tw.red200),
      ),
      child: Row(children: [
        Expanded(child: Text(message, style: twText(14, color: color))),
        const SizedBox(width: 12),
        Hoverable(
          onTap: onRetry,
          builder: (hover) => Text('Try again'.tr,
              style: twText(14,
                  weight: FontWeight.w500, color: color, decoration: hover ? TextDecoration.underline : null)),
        ),
      ]),
    );
  }
}

/// `flex items-center justify-center py-16 text-gray-400 gap-2` + Loader2.
class WsLoading extends StatelessWidget {
  const WsLoading(this.label, {super.key, this.vertical = 64});

  final String label;
  final double vertical;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(vertical: vertical),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const SpinIcon(size: 20, color: Tw.gray400),
          const SizedBox(width: 8),
          Flexible(child: Text(label, style: twText(16, color: Tw.gray400))),
        ]),
      );
}

/// The primary-600 button with an optional leading spinner.
class WsPrimaryButton extends StatelessWidget {
  const WsPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.busy = false,
    this.icon,
    this.expand = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    this.weight = FontWeight.w500,
  });

  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final IconData? icon;
  final bool expand;
  final EdgeInsetsGeometry padding;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) => TwButton(
        onTap: busy ? null : onTap,
        color: Tw.primary600,
        hoverColor: Tw.primary700,
        disabledOpacity: .6,
        padding: padding,
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy) ...[
              const SpinIcon(size: 16, color: Tw.white),
              const SizedBox(width: 8),
            ] else if (icon != null) ...[
              Icon(icon, size: 16, color: Tw.white),
              const SizedBox(width: 8),
            ],
            Flexible(child: Text(label, style: twText(14, weight: weight, color: Tw.white))),
          ],
        ),
      );
}

/// A bordered icon-only button (`p-2.5 rounded-lg border`).
class WsIconButton extends StatelessWidget {
  const WsIconButton({super.key, required this.icon, required this.tooltip, this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    return Hoverable(
      onTap: onTap ?? () {},
      tooltip: tooltip,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: hover ? t.hover : null,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: t.border),
        ),
        child: Icon(icon, size: 16, color: t.muted),
      ),
    );
  }
}

/// The page's text inputs: `px-4 py-3 rounded-lg border` with the
/// primary-500 focus ring.
InputDecoration wsInputDecoration(BuildContext context, {String? hint, Widget? suffix, bool dense = false}) {
  final t = WsTone(context);
  OutlineInputBorder outline(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
  return InputDecoration(
    hintText: hint,
    hintStyle: twText(dense ? 14 : 16, color: t.faint),
    isDense: true,
    filled: true,
    fillColor: t.input,
    contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: dense ? 10 : 12),
    suffixIcon: suffix,
    suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 20),
    border: outline(t.border),
    enabledBorder: outline(t.border),
    focusedBorder: outline(Tw.primary500, 2),
  );
}

/// The modal close button: X in a small rounded hover square.
class WsCloseButton extends StatelessWidget {
  const WsCloseButton({super.key, required this.onTap, this.circle = false});

  final VoidCallback? onTap;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    return Hoverable(
      onTap: onTap,
      tooltip: 'Close'.tr,
      builder: (hover) => Opacity(
        opacity: onTap == null ? .6 : 1,
        child: Container(
          padding: EdgeInsets.all(circle ? 6 : 4),
          decoration: BoxDecoration(
            color: circle ? (t.dark ? Tw.darkBg : Tw.white).withValues(alpha: hover ? 1 : .9) : (hover ? t.hover : null),
            shape: circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: circle ? null : BorderRadius.circular(6),
            border: circle ? Border.all(color: t.border) : null,
          ),
          child: Icon(LucideIcons.x, size: 16, color: circle ? t.muted : Tw.gray400),
        ),
      ),
    );
  }
}

/// CSS `text-transform: capitalize`: the first letter of every word.
String capitalizeWords(String s) =>
    s.split(' ').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');
