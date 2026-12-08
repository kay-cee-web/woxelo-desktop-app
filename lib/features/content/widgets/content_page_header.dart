import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/ui_kit.dart';

/// The header every Content page opens with (e.g. blog-post-categories/page.jsx):
/// breadcrumb, `text-3xl font-bold` title, `text-sm font-medium` subtitle, and
/// up to two pill buttons on the right (mb-12 below).
class ContentPageHeader extends StatelessWidget {
  const ContentPageHeader({
    super.key,
    required this.crumbs,
    required this.title,
    required this.subtitle,
    this.secondary,
    this.primary,
  });

  final List<Crumb> crumbs;
  final String title;
  final String subtitle;

  /// `bg-primary-50 text-primary-700`, turning navy on hover.
  final PillButton? secondary;

  /// `bg-primary-700 hover:bg-primary-800 text-white shadow-lg`.
  final PillButton? primary;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 48),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Breadcrumb(items: crumbs),
            Text(title,
                style: TextStyle(
                    fontSize: 30, height: 36 / 30, fontWeight: FontWeight.w700, color: dark ? Colors.white : AppColors.gray900)),
            const SizedBox(height: 4),
            Text(subtitle,
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w500, color: dark ? AppColors.gray400 : AppColors.gray800)),
          ]),
        ),
        const SizedBox(width: 16),
        if (secondary != null) _Pill(button: secondary!, primary: false),
        if (secondary != null && primary != null) const SizedBox(width: 12),
        if (primary != null) _Pill(button: primary!, primary: true),
      ]),
    );
  }
}

class PillButton {
  const PillButton({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

class _Pill extends StatelessWidget {
  const _Pill({required this.button, required this.primary});

  final PillButton button;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: button.onTap,
      builder: (hover) {
        final Color bg;
        final Color fg;
        if (primary) {
          bg = hover ? const Color(0xFF16164F) : AppColors.primary700;
          fg = Colors.white;
        } else {
          bg = hover
              ? (dark ? const Color(0x1A1D1D67) : AppColors.primary700)
              : (dark ? AppColors.darkCard : AppColors.primary50);
          fg = hover && !dark ? Colors.white : (dark ? AppColors.primary400 : AppColors.primary700);
        }
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            boxShadow: primary
                ? const [
                    BoxShadow(color: Color(0x1A000000), blurRadius: 15, offset: Offset(0, 10), spreadRadius: -3),
                    BoxShadow(color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 4), spreadRadius: -4),
                  ]
                : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(button.icon, size: 20, color: fg),
            const SizedBox(width: 8),
            Text(button.label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg)),
          ]),
        );
      },
    );
  }
}
