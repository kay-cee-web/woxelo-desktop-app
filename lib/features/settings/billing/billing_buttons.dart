import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;

/// The Plans & Billing tab's buttons: the filled `bg-primary-600` CTA (and its
/// red variant) and the outline `OUTLINE_BTN_CLASS`. Unlike SettingsButton
/// they take a trailing icon, a full-width mode and a disabled fill.
class BillingButton extends StatelessWidget {
  const BillingButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.trailingIcon,
    this.busy = false,
    this.outline = false,
    this.color = Tw.primary600,
    this.hoverColor = Tw.primary700,
    this.disabledColor,
    this.disabledOpacity = .6,
    this.expand = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    this.minWidth = 0,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final IconData? trailingIcon;

  /// Shows the spinner in place of [icon].
  final bool busy;

  /// The outline style (white/gray-800 with a gray border).
  final bool outline;
  final Color color;
  final Color hoverColor;

  /// `disabled:bg-*`, when the disabled button changes fill rather than fading.
  final Color? disabledColor;
  final double disabledOpacity;

  /// `w-full`.
  final bool expand;
  final EdgeInsets padding;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final disabled = onTap == null;
    final fg = outline ? (dark ? Tw.gray200 : Tw.gray700) : Tw.white;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy) ...[
          SpinIcon(size: 14, color: fg),
          const SizedBox(width: 6),
        ] else if (icon != null) ...[
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: twText(14, weight: FontWeight.w600, color: fg)),
        ),
        if (trailingIcon != null) ...[
          const SizedBox(width: 8),
          Icon(trailingIcon, size: 15, color: fg),
        ],
      ],
    );
    return Opacity(
      opacity: disabled && disabledColor == null ? disabledOpacity : 1,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) {
          final Color bg;
          if (outline) {
            bg = hover && !disabled ? (dark ? Tw.gray700 : Tw.gray50) : (dark ? Tw.gray800 : Tw.white);
          } else if (disabled && disabledColor != null) {
            bg = disabledColor!;
          } else {
            bg = hover && !disabled ? hoverColor : color;
          }
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: BoxConstraints(minWidth: minWidth),
            padding: padding,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
              border: outline ? Border.all(color: dark ? Tw.gray600 : Tw.gray200) : null,
            ),
            child: content,
          );
        },
      ),
    );
  }
}
