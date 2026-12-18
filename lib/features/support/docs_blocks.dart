import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../chat/ai_message_text.dart' show chatMonoStyle;
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'docs_content.dart';

/// (components)/docs/DocsBlocks.jsx + docsInline.jsx: the one renderer every
/// documentation article goes through.

/// Opens a link found in documentation copy; DocumentationScreen supplies it.
typedef DocLinkHandler = void Function(String href);

/// DocsText: one string of copy with its **bold**, `code` and links.
class DocsText extends StatefulWidget {
  const DocsText(this.text, {super.key, required this.style, required this.onLink, this.textAlign});

  final String text;
  final TextStyle style;
  final DocLinkHandler onLink;
  final TextAlign? textAlign;

  @override
  State<DocsText> createState() => _DocsTextState();
}

class _DocsTextState extends State<DocsText> {
  final _recognizers = <TapGestureRecognizer>[];

  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final dark = context.isDark;
    final base = widget.style;
    final spans = <InlineSpan>[];
    for (final part in parseDocInline(widget.text)) {
      switch (part) {
        case DocPlain(:final text):
          spans.add(TextSpan(text: text));
        case DocBold(:final text):
          spans.add(TextSpan(
              text: text, style: TextStyle(fontWeight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)));
        case DocCode(:final text):
          spans.add(TextSpan(
            text: ' $text ',
            style: chatMonoStyle(base).copyWith(
              fontSize: (base.fontSize ?? 15) * .85,
              color: dark ? Tw.gray200 : Tw.gray800,
              backgroundColor: dark ? AppColors.darkPage : Tw.gray100,
            ),
          ));
        case DocLink(:final text, :final href):
          final r = TapGestureRecognizer()..onTap = () => widget.onLink(href);
          _recognizers.add(r);
          final color = dark ? Tw.primary400 : Tw.primary600;
          spans.add(TextSpan(
            text: text,
            recognizer: r,
            mouseCursor: SystemMouseCursors.click,
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: color,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primary300,
            ),
          ));
      }
    }
    return Text.rich(TextSpan(children: spans), style: base, textAlign: widget.textAlign);
  }
}

/// DocsBlocks: an article body. [headingKeys] holds one key per h2/h3, in
/// order, so the "On this page" rail can scroll to them.
class DocsBlocks extends StatelessWidget {
  const DocsBlocks({super.key, required this.blocks, required this.onLink, this.headingKeys = const []});

  final List<DocBlock> blocks;
  final DocLinkHandler onLink;
  final List<GlobalKey> headingKeys;

  @override
  Widget build(BuildContext context) {
    var heading = 0;
    final children = <Widget>[];
    for (final (i, b) in blocks.indexed) {
      Key? key;
      if (b.type == 'h2' || b.type == 'h3') {
        key = heading < headingKeys.length ? headingKeys[heading] : null;
        heading++;
      }
      final child = _block(context, b, first: i == 0);
      if (child != null) children.add(KeyedSubtree(key: key, child: child));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  Widget? _block(BuildContext context, DocBlock b, {required bool first}) {
    final dark = context.isDark;
    final body = twText(15, color: dark ? Tw.gray300 : Tw.gray600, lineHeight: 28);
    final strong = dark ? Tw.white : Tw.gray900;
    Widget top(double gap, Widget child) => Padding(padding: EdgeInsets.only(top: gap), child: child);

    switch (b.type) {
      case 'h2':
        return top(
          first ? 0 : 48,
          DocsText(b.text.tr,
              onLink: onLink,
              style: twText(24, weight: FontWeight.w700, color: strong, lineHeight: 32).copyWith(letterSpacing: -.6)),
        );
      case 'h3':
        return top(
          32,
          DocsText(b.text.tr,
              onLink: onLink,
              style: twText(16, weight: FontWeight.w700, color: strong, lineHeight: 24).copyWith(letterSpacing: -.4)),
        );
      case 'p':
        return top(16, DocsText(b.text.tr, onLink: onLink, style: body));
      case 'list':
        return top(
          16,
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, item) in b.items.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 8, left: 20),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: b.ordered ? 22 : 14,
                    child: Text(b.ordered ? '${i + 1}.' : '•', style: body.copyWith(color: Tw.gray400)),
                  ),
                  Expanded(child: DocsText(item.tr, onLink: onLink, style: body)),
                ]),
              ),
          ]),
        );
      case 'steps':
        return top(
          24,
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, step) in b.entries.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 20),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Tw.primary600),
                    child: Text('${i + 1}', style: twText(12, weight: FontWeight.w700, color: Colors.white)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        DocsText(step.title.tr,
                            onLink: onLink, style: twText(15, weight: FontWeight.w600, color: strong, lineHeight: 22)),
                        if (step.text.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          DocsText(step.text.tr,
                              onLink: onLink, style: twText(14, color: dark ? Tw.gray300 : Tw.gray600, lineHeight: 24)),
                        ],
                      ]),
                    ),
                  ),
                ]),
              ),
          ]),
        );
      case 'callout':
        return top(24, _Callout(block: b, onLink: onLink));
      case 'code':
        return top(24, DocsCodeBlock(code: b.code, language: b.language, caption: b.caption.tr));
      case 'table':
        return top(24, _Table(block: b, onLink: onLink));
      case 'cards':
        final cols = MediaQuery.sizeOf(context).width >= 640 ? 2 : 1;
        return top(
          24,
          Column(children: [
            for (var r = 0; r < b.entries.length; r += cols) ...[
              if (r > 0) const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var c = 0; c < cols; c++) ...[
                    if (c > 0) const SizedBox(width: 12),
                    Expanded(
                      child: r + c < b.entries.length
                          ? _LinkCard(entry: b.entries[r + c], onTap: () => onLink(b.entries[r + c].href))
                          : const SizedBox(),
                    ),
                  ],
                ]),
              ),
            ],
          ]),
        );
      case 'figure':
        // Screenshots are not in the repo yet: the frame reserves the space and
        // names what belongs there.
        final label = (b.label.isNotEmpty ? b.label : b.caption).tr;
        return top(
          24,
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              height: 176,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              decoration: BoxDecoration(
                color: dark ? AppColors.darkPage : Tw.gray50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
              ),
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray500 : Tw.gray400)),
            ),
            if (b.caption.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(b.caption.tr, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
            ],
          ]),
        );
      case 'divider':
        return top(40, Container(height: 1, color: dark ? AppColors.darkBorder : Tw.gray100));
      default:
        debugPrint('Unknown documentation block type: ${b.type}');
        return null;
    }
  }
}

class _Callout extends StatelessWidget {
  const _Callout({required this.block, required this.onLink});

  final DocBlock block;
  final DocLinkHandler onLink;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    // icon, light border, light fill, dark border, dark fill, icon light, icon dark
    final (icon, border, fill, iconColor) = switch (block.tone) {
      'tip' => (
          LucideIcons.lightbulb,
          dark ? Tw.emerald900.withValues(alpha: .5) : const Color(0xFFA7F3D0),
          dark ? Tw.emerald900.withValues(alpha: .1) : Tw.emerald50.withValues(alpha: .7),
          dark ? Tw.emerald400 : Tw.emerald600,
        ),
      'warning' => (
          LucideIcons.triangleAlert,
          dark ? Tw.amber900.withValues(alpha: .5) : Tw.amber200,
          dark ? Tw.amber900.withValues(alpha: .1) : Tw.amber50.withValues(alpha: .7),
          dark ? Tw.amber400 : Tw.amber600,
        ),
      _ => (
          LucideIcons.info,
          dark ? Tw.primary900.withValues(alpha: .5) : AppColors.primary200,
          dark ? Tw.primary900.withValues(alpha: .1) : Tw.primary50.withValues(alpha: .7),
          dark ? Tw.primary400 : Tw.primary600,
        ),
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 3), child: Icon(icon, size: 16, color: iconColor)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (block.title.isNotEmpty) ...[
              Text(block.title.tr, style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 4),
            ],
            DocsText(block.text.tr, onLink: onLink, style: twText(14, color: dark ? Tw.gray300 : Tw.gray600, lineHeight: 24)),
          ]),
        ),
      ]),
    );
  }
}

/// CodeBlock: fenced code with a Copy button that confirms for a moment.
class DocsCodeBlock extends StatefulWidget {
  const DocsCodeBlock({super.key, required this.code, this.language = '', this.caption = ''});

  final String code;
  final String language;
  final String caption;

  @override
  State<DocsCodeBlock> createState() => _DocsCodeBlockState();
}

class _DocsCodeBlockState extends State<DocsCodeBlock> {
  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.code));
    } catch (e) {
      debugPrint('Could not copy the snippet: $e');
      return;
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFF030712),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: .1)))),
            child: Row(children: [
              Expanded(
                child: Text((widget.language.isEmpty ? 'text' : widget.language).toUpperCase(),
                    style: chatMonoStyle(twText(11, color: Tw.gray400)).copyWith(letterSpacing: .3)),
              ),
              Hoverable(
                onTap: _copy,
                builder: (hover) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: hover ? Colors.white.withValues(alpha: .1) : null,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_copied ? LucideIcons.check : LucideIcons.copy, size: 12, color: hover ? Colors.white : Tw.gray400),
                    const SizedBox(width: 6),
                    Text(_copied ? 'Copied'.tr : 'Copy'.tr,
                        style: twText(11, weight: FontWeight.w600, color: hover ? Colors.white : Tw.gray400)),
                  ]),
                ),
              ),
            ]),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Text(widget.code, style: chatMonoStyle(twText(13, color: Tw.gray100, lineHeight: 21))),
          ),
        ]),
      ),
      if (widget.caption.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(widget.caption, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
      ],
    ]);
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.block, required this.onLink});

  final DocBlock block;
  final DocLinkHandler onLink;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final line = dark ? AppColors.darkBorder : Tw.gray100;
    final head = twText(12, weight: FontWeight.w700, color: dark ? Tw.gray400 : Tw.gray500).copyWith(letterSpacing: .3);
    final cell = twText(14, color: dark ? Tw.gray300 : Tw.gray600, lineHeight: 24);
    final cols = block.head.length;
    Widget pad(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: child);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            // min-w-[520px]: narrow columns scroll rather than crush.
            width: c.maxWidth < 520 ? 520 : c.maxWidth,
            child: Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.top,
              children: [
                TableRow(
                  decoration: BoxDecoration(color: dark ? AppColors.darkPage : Tw.gray50),
                  children: [for (final h in block.head) pad(DocsText(docPlainText(h.tr).toUpperCase(), onLink: onLink, style: head))],
                ),
                for (final row in block.rows)
                  TableRow(
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: line))),
                    children: [
                      for (var i = 0; i < cols; i++) pad(DocsText(i < row.length ? row[i].tr : '', onLink: onLink, style: cell)),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.entry, required this.onTap});

  final DocEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) {
        final titleColor = hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.white : Tw.gray900);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: dark ? AppColors.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hover ? (dark ? Tw.primary600 : AppColors.primary300) : (dark ? AppColors.darkBorder : Tw.gray200),
            ),
            boxShadow: hover ? Tw.shadowMd : null,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(entry.title.tr, style: twText(14, weight: FontWeight.w700, color: titleColor))),
              const SizedBox(width: 8),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: hover || kTouchUi ? 1 : 0,
                child: Icon(LucideIcons.arrowRight, size: 14, color: titleColor),
              ),
            ]),
            if (entry.text.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(entry.text.tr, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5)),
            ],
          ]),
        );
      },
    );
  }
}
