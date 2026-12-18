import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/tw_breakpoints.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'community_content.dart';
import 'support_page_shell.dart';

/// (SupportPages)/community-and-support/page.jsx inside SupportPageShell.
///
/// Standalone, like the web: no sidebar or top bar, just the logo (home) and
/// Back. Nothing on it fetches. [project] is the `?project=` the builders
/// pass; it only adds a line to the closing call-to-action.
class CommunitySupportScreen extends StatefulWidget {
  const CommunitySupportScreen({super.key, this.project = ''});

  final String project;

  @override
  State<CommunitySupportScreen> createState() => _CommunitySupportScreenState();
}

/// Opens a supportLinks.js destination: app routes in the app (or on the web
/// when not ported), anything else in the browser.
void openSupportLink(BuildContext context, String href) {
  if (href.isEmpty) return;
  if (isExternalLink(href)) {
    AppLinks.openExternal(href);
  } else {
    AppLinks.open(context, href);
  }
}

class _CommunitySupportScreenState extends State<CommunitySupportScreen> {
  final _query = TextEditingController();
  final _queryFocus = FocusNode();
  String? _openFaq;

  @override
  void initState() {
    super.initState();
    _queryFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    _queryFocus.dispose();
    super.dispose();
  }

  /// The search box hands off to the help centre, which owns the article index.
  void _search() {
    final q = _query.text.trim();
    AppLinks.open(context, q.isEmpty ? '/help-center' : '/help-center?q=${Uri.encodeQueryComponent(q)}');
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    // Built eagerly: the page is short and static. The footer link is a no-op
    // here — this is the page it points to.
    return SupportPageShell(
      onFooterLink: () {},
      children: [
        _hero(dark),
        const SizedBox(height: 40),
        SupportContainer(child: _CardGrid(cards: supportCards)),
        const SizedBox(height: 64),
        _faq(dark),
        const SizedBox(height: 64),
        SupportContainer(child: _StillStuck(project: widget.project)),
      ],
    );
  }

  Widget _hero(bool dark) {
    final big = MediaQuery.sizeOf(context).width >= 640;
    final focused = _queryFocus.hasFocus;
    return SupportContainer(
      child: Padding(
        padding: EdgeInsets.only(top: big ? 64 : 40),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? Tw.primary400 : Tw.primary600),
              ),
              const SizedBox(width: 8),
              Text('Community & Support'.tr,
                  style: twText(12, weight: FontWeight.w600, color: dark ? Tw.primary400 : Tw.primary600)),
            ]),
          ),
          const SizedBox(height: 24),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 672),
            child: Text('Stuck on something? Curious how others built theirs?'.tr,
                style: twText(big ? 48 : 36,
                        weight: FontWeight.w800, color: dark ? Tw.white : Tw.gray900, lineHeight: (big ? 48 : 36) * 1.1)
                    .copyWith(letterSpacing: big ? -1.2 : -.9)),
          ),
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 512),
            child: Text(
              'Find an answer, ask a real person, or see what the rest of the Woxelo community is building right now.'.tr,
              style: twText(14, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 22.75),
            ),
          ),
          const SizedBox(height: 28),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 512),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
              decoration: BoxDecoration(
                color: dark ? AppColors.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: focused ? AppColors.primary400 : (dark ? AppColors.darkBorder : Tw.gray200)),
              ),
              child: Row(children: [
                const Icon(LucideIcons.search, size: 16, color: Tw.gray400),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _query,
                    focusNode: _queryFocus,
                    onSubmitted: (_) => _search(),
                    style: twText(14, color: dark ? Tw.white : Tw.gray800),
                    decoration: InputDecoration(
                      isCollapsed: true, contentPadding: EdgeInsets.zero,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: 'Search docs, e.g. "custom domain" or "Pexels images"'.tr,
                      hintStyle: twText(14, color: Tw.gray400),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _PrimaryButton(label: 'Search'.tr, onTap: _search, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _faq(bool dark) => SupportContainer(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 48),
          color: dark ? AppColors.darkCard.withValues(alpha: .4) : Tw.primary50.withValues(alpha: .4),
          child: Column(children: [
            Text('Common questions'.tr,
                style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 32)
                    .copyWith(letterSpacing: -.6)),
            const SizedBox(height: 8),
            Text('The ones that come up most often — worth checking before writing in.'.tr,
                textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
            const SizedBox(height: 32),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 672),
              child: Column(children: [
                for (final item in faqItems)
                  _FaqRow(
                    item: item,
                    open: _openFaq == item.key,
                    onToggle: () => setState(() => _openFaq = _openFaq == item.key ? null : item.key),
                  ),
              ]),
            ),
          ]),
        ),
      );

}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onTap, required this.padding, this.trailing});

  final String label;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: padding,
          decoration: BoxDecoration(color: hover ? Tw.primary700 : Tw.primary600, borderRadius: BorderRadius.circular(8)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text(label, style: twText(14, weight: FontWeight.w600, color: Colors.white))),
            if (trailing != null) ...[const SizedBox(width: 8), Icon(trailing, size: 16, color: Colors.white)],
          ]),
        ),
      );
}

/// grid-cols-1 sm:2 lg:3 xl:5 gap-4, cards stretched to the row height.
class _CardGrid extends StatelessWidget {
  const _CardGrid({required this.cards});

  final List<SupportCard> cards;

  @override
  Widget build(BuildContext context) {
    final cols = twColumns(context, base: 1, sm: 2, lg: 3, xl: 5);
    const gap = 16.0;
    return Column(children: [
      for (var r = 0; r < cards.length; r += cols) ...[
        if (r > 0) const SizedBox(height: gap),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var c = 0; c < cols; c++) ...[
              if (c > 0) const SizedBox(width: gap),
              Expanded(child: r + c < cards.length ? _SupportCardView(card: cards[r + c]) : const SizedBox()),
            ],
          ]),
        ),
      ],
    ]);
  }
}

class _SupportCardView extends StatelessWidget {
  const _SupportCardView({required this.card});

  final SupportCard card;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    // A card with no destination looks the same; it just does not navigate.
    return Hoverable(
      onTap: card.href.isEmpty ? null : () => openSupportLink(context, card.href),
      builder: (rawHover) {
        final hover = rawHover && card.href.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: dark ? AppColors.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hover ? (dark ? Tw.primary600 : AppColors.primary300) : (dark ? AppColors.darkBorder : Tw.gray200),
            ),
            boxShadow: hover ? Tw.shadowMd : null,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: card.tone, borderRadius: BorderRadius.circular(8)),
                child: Icon(card.icon, size: 16, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: dark ? AppColors.darkPage : Tw.gray50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(card.sample.tr,
                      style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5)),
                ),
              ),
            ]),
            const SizedBox(height: 20),
            Text(card.title.tr,
                style: twText(16,
                        weight: FontWeight.w700,
                        color: hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.white : Tw.gray900))
                    .copyWith(letterSpacing: -.4)),
            const SizedBox(height: 8),
            Text(card.description.tr, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5)),
          ]),
        );
      },
    );
  }
}

class _FaqRow extends StatelessWidget {
  const _FaqRow({required this.item, required this.open, required this.onToggle});

  final FaqItem item;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          expanded: open,
          child: Hoverable(
            onTap: onToggle,
            builder: (hover) {
              final accent = dark ? Tw.primary400 : Tw.primary600;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(children: [
                  Expanded(
                    child: Text(item.question.tr,
                        style: twText(14,
                            weight: FontWeight.w600, color: hover ? accent : (dark ? Tw.white : Tw.gray900))),
                  ),
                  const SizedBox(width: 16),
                  Icon(open ? LucideIcons.minus : LucideIcons.plus, size: 16, color: hover ? accent : Tw.gray400),
                ]),
              );
            },
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(bottom: 20, right: 32),
            child: Text(item.answer.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 22.75)),
          ),
      ]),
    );
  }
}

class _StillStuck extends StatelessWidget {
  const _StillStuck({required this.project});

  final String project;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final wide = MediaQuery.sizeOf(context).width >= 640;
    // The project id is drawn in monospace inside the translated sentence.
    final linked = 'Your request will be linked to project {project}.'.tr.split('{project}');
    final body = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 448),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Still stuck?'.tr,
            style: twText(20, weight: FontWeight.w700, color: Colors.white).copyWith(letterSpacing: -.5)),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(children: [
            TextSpan(
                text: "Tell us what you're trying to build and where it went sideways — a real person will get back to you.".tr),
            if (project.isNotEmpty) ...[
              TextSpan(text: ' ${linked.first}'),
              TextSpan(text: project, style: const TextStyle(fontFamily: 'monospace', color: Tw.gray300)),
              if (linked.length > 1) TextSpan(text: linked.sublist(1).join()),
            ],
          ]),
          style: twText(14, color: Tw.gray400, lineHeight: 22.75),
        ),
      ]),
    );
    final cta = _PrimaryButton(
      label: 'Message support'.tr,
      trailing: LucideIcons.arrowRight,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      onTap: SupportLinks.contactSupport.isEmpty ? null : () => openSupportLink(context, SupportLinks.contactSupport),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: dark ? Colors.black : const Color(0xFF030712),
        child: Stack(children: [
          // Warm glow, top-right: orange-500/20 blurred.
          Positioned(
            right: -112,
            top: -112,
            child: IgnorePointer(
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    const Color(0xFFF97316).withValues(alpha: .2),
                    const Color(0xFFF97316).withValues(alpha: 0),
                  ]),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 40 : 28, vertical: 36),
            child: wide
                ? Row(children: [Expanded(child: Align(alignment: Alignment.centerLeft, child: body)), const SizedBox(width: 24), cta])
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [body, const SizedBox(height: 24), cta]),
          ),
        ]),
      ),
    );
  }
}
