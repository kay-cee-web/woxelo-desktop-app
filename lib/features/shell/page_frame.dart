import 'package:flutter/material.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../auth/widgets/auth_ui.dart' show placeholderSpans;

/// PAGE_INSET: `px-4 sm:px-6 lg:px-8` — always lg on a desktop window.
const kPageInset = 32.0;

/// The content column of DashboardLayout: padded page (PAGE_INSET + pt-8)
/// followed by the footer, scrolling together.
///
/// Pages build with [children] (laid out in a column) or [slivers] when they
/// need lazy grids.
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, this.children, this.slivers, this.padded = true, this.footer = true})
      : assert((children == null) != (slivers == null));

  final List<Widget>? children;
  final List<Widget>? slivers;
  final bool padded;
  final bool footer;

  @override
  Widget build(BuildContext context) {
    final inset = padded ? kPageInset : 0.0;
    return CustomScrollView(
      slivers: [
        if (children != null)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(inset, padded ? 32 : 0, inset, 0),
            sliver: SliverList.list(children: children!),
          )
        else ...[
          if (padded) const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ...slivers!.map((s) => padded ? SliverPadding(padding: EdgeInsets.symmetric(horizontal: inset), sliver: s) : s),
        ],
        if (footer)
          const SliverFillRemaining(
            hasScrollBody: false,
            fillOverscroll: false,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(padding: EdgeInsets.symmetric(horizontal: kPageInset), child: AppFooter()),
            ),
          ),
      ],
    );
  }
}

/// Footer.jsx: "@ 2026 Woxelo. All rights reserved." and two links, py-6.
class AppFooter extends StatelessWidget {
  const AppFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final text = dark ? AppColors.gray300 : AppColors.gray700;
    final accent = dark ? AppColors.primary400 : AppColors.primary;

    Widget link(String label, VoidCallback onTap) => Hoverable(
          onTap: onTap,
          builder: (hover) => Text(label,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: hover ? accent : text)),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      // flex sm:justify-between: copyright left, links right; the copyright
      // line wraps rather than pushing the links off a narrow window.
      child: Row(children: [
        Expanded(
          child: Text.rich(TextSpan(style: TextStyle(fontSize: 14, color: text), children: placeholderSpans(
              '@ {year} {brand} All rights reserved.'.trf({'year': DateTime.now().year}), {
          'brand': WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Hoverable(
              onTap: () => AppLinks.openExternal('https://woxelo.com'),
              builder: (hover) => Text('Woxelo.',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: accent,
                      decoration: hover ? TextDecoration.underline : null,
                      decorationColor: accent)),
            ),
          ),
        }))),
        ),
        const SizedBox(width: 24),
        Wrap(spacing: 24, runSpacing: 8, children: [
          link('Community and Support'.tr, () => AppLinks.open(context, '/community-and-support')),
          link('Terms and Condition'.tr, () => AppLinks.openExternal('https://www.woxelo.com/terms')),
        ]),
      ]),
    );
  }
}
