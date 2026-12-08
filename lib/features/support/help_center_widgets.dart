import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../chat/ai_message_text.dart';
import '../legal/legal_document_screen.dart' show legalDocumentMarkdown;
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'help_center_api.dart';
import 'support_page_shell.dart';

/// help-center/helpCenterUI.jsx: the pieces the index, a category and an
/// article share.

/// The Font Awesome classes `/helpcenter-categories` hands out, drawn with the
/// closest Lucide icon. A class not listed falls back to the initials, as a
/// category with no icon does on the web.
const _faIcons = <String, IconData>{
  'mobile': LucideIcons.smartphone,
  'mobile-screen': LucideIcons.smartphone,
  'mobile-screen-button': LucideIcons.smartphone,
  'mobile-alt': LucideIcons.smartphone,
  'globe': LucideIcons.globe,
  'earth-americas': LucideIcons.globe,
  'robot': LucideIcons.bot,
  'wand-magic-sparkles': LucideIcons.wandSparkles,
  'wand-magic': LucideIcons.wandSparkles,
  'magic': LucideIcons.wandSparkles,
  'universal-access': LucideIcons.accessibility,
  'wheelchair': LucideIcons.accessibility,
  'file-contract': LucideIcons.fileText,
  'file-lines': LucideIcons.fileText,
  'file-alt': LucideIcons.fileText,
  'file': LucideIcons.file,
  'gear': LucideIcons.settings,
  'gears': LucideIcons.settings,
  'cog': LucideIcons.settings,
  'credit-card': LucideIcons.creditCard,
  'user': LucideIcons.user,
  'user-gear': LucideIcons.user,
  'users': LucideIcons.users,
  'chart-line': LucideIcons.chartLine,
  'chart-simple': LucideIcons.chartLine,
  'envelope': LucideIcons.mail,
  'comment': LucideIcons.messageSquare,
  'comments': LucideIcons.messagesSquare,
  'cart-shopping': LucideIcons.shoppingCart,
  'shopping-cart': LucideIcons.shoppingCart,
  'store': LucideIcons.store,
  'code': LucideIcons.code,
  'palette': LucideIcons.palette,
  'paintbrush': LucideIcons.paintbrush,
  'image': LucideIcons.image,
  'images': LucideIcons.image,
  'link': LucideIcons.link,
  'house': LucideIcons.house,
  'home': LucideIcons.house,
  'book': LucideIcons.bookOpen,
  'book-open': LucideIcons.bookOpen,
  'graduation-cap': LucideIcons.graduationCap,
  'building': LucideIcons.building,
  'scale-balanced': LucideIcons.scale,
  'gavel': LucideIcons.gavel,
  'shield': LucideIcons.shield,
  'shield-halved': LucideIcons.shield,
  'magnifying-glass': LucideIcons.search,
  'search': LucideIcons.search,
  'rocket': LucideIcons.rocket,
  'laptop': LucideIcons.laptop,
  'laptop-code': LucideIcons.laptop,
  'desktop': LucideIcons.monitor,
  'pen': LucideIcons.pen,
  'pen-to-square': LucideIcons.pen,
  'bell': LucideIcons.bell,
  'lock': LucideIcons.lock,
  'question': LucideIcons.circleHelp,
  'circle-question': LucideIcons.circleHelp,
  'headset': LucideIcons.headphones,
  'video': LucideIcons.video,
  'folder': LucideIcons.folder,
  'plug': LucideIcons.plug,
  'puzzle-piece': LucideIcons.puzzle,
  'layer-group': LucideIcons.layers,
  'bullhorn': LucideIcons.megaphone,
  'sparkles': LucideIcons.sparkles,
};

/// `fa-solid fa-mobile-screen` → the mapped icon, or null.
IconData? helpCategoryIcon(String faClass) {
  for (final part in faClass.split(RegExp(r'\s+'))) {
    if (!part.startsWith('fa-')) continue;
    final icon = _faIcons[part.substring(3)];
    if (icon != null) return icon;
  }
  return null;
}

/// CategoryIcon: a 48px tile, colour picked from the name's first letter, with
/// the category's icon or its initials.
class HelpCategoryIcon extends StatelessWidget {
  const HelpCategoryIcon({super.key, required this.name, this.icon = ''});

  final String name;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    // bg / fg per tone, light then dark.
    final tones = <(Color, Color, Color, Color)>[
      (Tw.primary50, Tw.primary600, Tw.primary900.withValues(alpha: .2), Tw.primary400),
      (const Color(0xFFFFF7ED), const Color(0xFFEA580C), const Color(0xFF7C2D12).withValues(alpha: .2), const Color(0xFFFB923C)),
      (Tw.emerald50, Tw.emerald600, Tw.emerald900.withValues(alpha: .2), Tw.emerald400),
      (const Color(0xFFFAF5FF), const Color(0xFF9333EA), const Color(0xFF581C87).withValues(alpha: .2), const Color(0xFFC084FC)),
      (const Color(0xFFFFF1F2), const Color(0xFFE11D48), const Color(0xFF881337).withValues(alpha: .2), const Color(0xFFFB7185)),
    ];
    final tone = tones[name.isEmpty ? 0 : name.codeUnitAt(0) % tones.length];
    final bg = dark ? tone.$3 : tone.$1;
    final fg = dark ? tone.$4 : tone.$2;
    final words = name.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0]).join().toUpperCase();
    final glyph = icon.isEmpty ? null : helpCategoryIcon(icon);
    return Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: glyph != null
          ? Icon(glyph, size: 18, color: fg)
          : Text(words.isEmpty ? '?' : words, style: twText(16, weight: FontWeight.w700, color: fg)),
    );
  }
}

/// HelpSearchBar: filters as you type; no submit.
class HelpSearchBar extends StatefulWidget {
  const HelpSearchBar({super.key, required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  State<HelpSearchBar> createState() => _HelpSearchBarState();
}

class _HelpSearchBarState extends State<HelpSearchBar> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 512),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _focus.hasFocus ? AppColors.primary400 : (dark ? AppColors.darkBorder : Tw.gray200)),
        ),
        child: Row(children: [
          const Icon(LucideIcons.search, size: 16, color: Tw.gray400),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              label: 'Search help articles'.tr,
              child: TextField(
                controller: widget.controller,
                focusNode: _focus,
                onChanged: widget.onChanged,
                style: twText(14, color: dark ? Tw.white : Tw.gray800),
                decoration: InputDecoration(
                  isCollapsed: true, contentPadding: EdgeInsets.zero,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: 'Search for an answer'.tr,
                  hintStyle: twText(14, color: Tw.gray400),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The red error box under a hero.
class HelpErrorBox extends StatelessWidget {
  const HelpErrorBox({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return SupportContainer(
      child: Container(
        margin: const EdgeInsets.only(top: 32),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: dark ? Tw.red900.withValues(alpha: .1) : Tw.red50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.red900.withValues(alpha: .4) : Tw.red200),
        ),
        child: Text(message, style: twText(14, color: Tw.red600)),
      ),
    );
  }
}

/// The FileText square every article row leads with.
class HelpFileBadge extends StatelessWidget {
  const HelpFileBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(LucideIcons.fileText, size: 16, color: dark ? Tw.primary400 : Tw.primary600),
    );
  }
}

/// One article in a list: badge, title, "Last update …", optional trailing
/// chevron. [divider] draws the border-b between rows.
class HelpPostRow extends StatelessWidget {
  const HelpPostRow({
    super.key,
    required this.post,
    required this.onTap,
    this.divider = false,
    this.chevron = false,
    this.cardBackground = true,
  });

  final HelpPost post;
  final VoidCallback onTap;
  final bool divider;
  final bool chevron;

  /// The index's search rows carry their own white/card fill.
  final bool cardBackground;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) {
        final base = cardBackground ? (dark ? AppColors.darkCard : Colors.white) : Colors.transparent;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: hover ? (dark ? AppColors.darkPage : Tw.primary50.withValues(alpha: .4)) : base,
            border: divider ? Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100)) : null,
          ),
          child: Row(children: [
            const HelpFileBadge(),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(post.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14,
                        weight: FontWeight.w600,
                        color: hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.white : Tw.gray900))),
                const SizedBox(height: 2),
                Text('Last update {when}'.trf({'when': helpMonthsAgo(post.updatedAt)}),
                    style: twText(11, color: dark ? Tw.gray500 : Tw.gray400, lineHeight: 16)),
              ]),
            ),
            if (chevron) ...[
              const SizedBox(width: 16),
              AnimatedSlide(
                duration: const Duration(milliseconds: 150),
                offset: Offset(hover ? .125 : 0, 0),
                child: Icon(LucideIcons.chevronRight, size: 16, color: hover ? Tw.primary500 : Tw.gray300),
              ),
            ],
          ]),
        );
      },
    );
  }
}

/// A bordered, rounded box clipping its rows (overflow-hidden rounded-xl).
class HelpListBox extends StatelessWidget {
  const HelpListBox({super.key, required this.children, this.filled = false});

  final List<Widget> children;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: filled ? (dark ? AppColors.darkCard : Colors.white) : null,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// The dashed-less empty box: "No articles match that search yet."
class HelpEmptyBox extends StatelessWidget {
  const HelpEmptyBox({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: Text(message, textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.gray500 : Tw.gray400)),
    );
  }
}

/// An article body: the server's HTML turned into the Markdown the chat
/// renderer draws (headings, lists, quotes, code, links, images). Links to
/// app paths open in the app; anything else in the browser.
class HelpArticleBody extends StatelessWidget {
  const HelpArticleBody({super.key, required this.html});

  final String html;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return AiMessageText(
      text: helpArticleMarkdown(html),
      tone: dark ? MessageTone.dark : MessageTone.light,
      style: twText(16, color: dark ? Tw.gray300 : Tw.gray700, lineHeight: 28),
      onLinkTap: (href) {
        if (href.startsWith('/')) {
          AppLinks.open(context, href);
        } else if (href.startsWith('http') || href.startsWith('mailto:')) {
          AppLinks.openExternal(href);
        }
      },
    );
  }
}

/// The help article's HTML as Markdown. `&nbsp;`-only paragraphs, which the
/// authoring tool leaves between sections, are dropped.
String helpArticleMarkdown(String html) =>
    legalDocumentMarkdown(html.replaceAll(RegExp(r'<p[^>]*>(\s|&nbsp;)*</p>', caseSensitive: false), ''));
