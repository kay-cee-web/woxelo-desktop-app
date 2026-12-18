import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/tw_breakpoints.dart';
import '../../core/widgets/woxelo_logo.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;

/// (components)/SupportPageShell.jsx: the frame of every standalone support
/// page — /community-and-support and the three /help-center screens.
///
/// Deliberately outside the dashboard shell: logo top-left goes home, Back
/// top-right returns to wherever the user came from (or [backFallback] when
/// there is nothing to pop, as in a fresh tab on the web). The footer links to
/// Community & Support; on that page itself it does nothing ([onFooterLink]).
class SupportPageShell extends StatelessWidget {
  const SupportPageShell({
    super.key,
    required this.children,
    this.backFallback = '/',
    this.onFooterLink,
    this.controller,
  });

  /// The page between header and footer, NOT wrapped in [SupportContainer] so
  /// a section can run a band edge to edge.
  final List<Widget> children;
  final String backFallback;

  /// Overrides the footer's Community & Support link. Defaults to opening it.
  final VoidCallback? onFooterLink;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Material(
      color: dark ? AppColors.darkPage : Colors.white,
      child: CustomScrollView(controller: controller, slivers: [
        SliverToBoxAdapter(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SupportHeader(backFallback: backFallback),
            ...children,
          ]),
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          fillOverscroll: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SupportFooter(onLink: onFooterLink ?? () => AppLinks.open(context, '/community-and-support')),
          ),
        ),
      ]),
    );
  }
}

/// SUPPORT_CONTAINER: max-w-[88rem] with the page gutter.
class SupportContainer extends StatelessWidget {
  const SupportContainer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1408),
          child: Padding(padding: EdgeInsets.symmetric(horizontal: pageInset(context)), child: child),
        ),
      );
}

/// BackButton: pop when there is history, else [fallback].
void supportBack(BuildContext context, String fallback) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallback);
  }
}

/// A Next `<Link>` between support pages: a push, so Back returns.
void supportPush(BuildContext context, String path) => context.push(path);

class SupportHeader extends StatelessWidget {
  const SupportHeader({super.key, required this.backFallback});

  final String backFallback;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return SupportContainer(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Row(children: [
          Hoverable(
            tooltip: 'Go to Woxelo home'.tr,
            onTap: () => context.go('/'),
            builder: (_) => const SizedBox(width: 112, child: Align(alignment: Alignment.centerLeft, child: WoxeloLogo(height: 28))),
          ),
          const Spacer(),
          Hoverable(
            onTap: () => supportBack(context, backFallback),
            builder: (hover) {
              final color = dark ? (hover ? AppColors.primary300 : Tw.primary400) : (hover ? Tw.primary700 : Tw.primary600);
              return Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.arrowLeft, size: 16, color: color),
                const SizedBox(width: 6),
                Text('Back'.tr, style: twText(14, weight: FontWeight.w500, color: color)),
              ]);
            },
          ),
        ]),
      ),
    );
  }
}

class SupportFooter extends StatelessWidget {
  const SupportFooter({super.key, required this.onLink});

  final VoidCallback onLink;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return SupportContainer(
      child: Container(
        margin: const EdgeInsets.only(top: 64),
        padding: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100))),
        child: Row(children: [
          Expanded(
            child: Text('© {year} Woxelo. All rights reserved.'.trf({'year': DateTime.now().year}),
                style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
          ),
          Hoverable(
            onTap: onLink,
            builder: (hover) => Text('Community & Support'.tr,
                style: twText(12,
                    color: hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray500 : Tw.gray400))),
          ),
        ]),
      ),
    );
  }
}

/// The rounded "• Label" eyebrow pill at the top of each support page; with
/// [onTap] it is a link (hover deepens the fill).
class SupportPill extends StatelessWidget {
  const SupportPill({super.key, required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget pill(bool hover) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: dark ? Tw.primary900.withValues(alpha: .2) : (hover ? Tw.primary100 : Tw.primary50),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? Tw.primary400 : Tw.primary600),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(label, style: twText(12, weight: FontWeight.w600, color: dark ? Tw.primary400 : Tw.primary600)),
            ),
          ]),
        );
    if (onTap == null) return Align(alignment: Alignment.centerLeft, child: pill(false));
    return Align(alignment: Alignment.centerLeft, child: Hoverable(onTap: onTap, builder: pill));
  }
}

/// bg-gray-200 / dark:bg-gray-700 block that pulses like `animate-pulse`.
class SupportSkeleton extends StatefulWidget {
  const SupportSkeleton({super.key, this.width, required this.height, this.radius = 4});

  final double? width;
  final double height;
  final double radius;

  @override
  State<SupportSkeleton> createState() => _SupportSkeletonState();
}

class _SupportSkeletonState extends State<SupportSkeleton> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return FadeTransition(
      opacity: Tween(begin: 1.0, end: .5).animate(_pulse),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: dark ? Tw.gray700 : Tw.gray200,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}
