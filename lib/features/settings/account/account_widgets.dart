import 'package:flutter/material.dart';

import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;

/// Tailwind greens the password panel uses (not on [Tw]).
abstract final class AccountColors {
  static const green400 = Color(0xFF4ADE80);
  static const green500 = Color(0xFF22C55E);
  static const green600 = Color(0xFF16A34A);
}

/// The panels' primary button with Tailwind's `disabled:bg-*` swap (the
/// shared SettingsButton only fades when disabled): bg-primary-600
/// hover:bg-primary-700 text-white text-sm font-semibold, centred content, a
/// spinner in place of the icon while [busy]. Disabled when [onTap] is null.
class AccountButton extends StatelessWidget {
  const AccountButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.disabledColor,
    this.icon,
    this.busy = false,
    this.iconSize = 14,
    this.radius = 8,
    this.minWidth = 0,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
  });

  final String label;
  final VoidCallback? onTap;
  final Color disabledColor;
  final IconData? icon;
  final bool busy;
  final double iconSize;
  final double radius;
  final double minWidth;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        constraints: BoxConstraints(minWidth: minWidth),
        padding: padding,
        decoration: BoxDecoration(
          color: disabled ? disabledColor : (hover ? Tw.primary700 : Tw.primary600),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          if (busy)
            SpinIcon(size: iconSize, color: Tw.white)
          else if (icon != null)
            Icon(icon, size: iconSize, color: Tw.white),
          if (busy || icon != null) const SizedBox(width: 8),
          Flexible(
            child: Text(label,
                overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
          ),
        ]),
      ),
    );
  }
}
