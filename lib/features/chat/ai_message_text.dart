import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'action_links.dart';
import 'markdown.dart';

/// `tone` on AiMessageText: [light] is dark text on a light bubble (AI
/// replies), [dark] light text on a coloured bubble (user messages).
enum MessageTone { light, dark }

/// The monospace stack for code (globals.css: ui-monospace, Menlo, monospace).
const chatMonoFont = 'Consolas';
const chatMonoFallback = ['Menlo', 'Courier New', 'monospace'];

TextStyle chatMonoStyle(TextStyle style) =>
    style.copyWith(fontFamily: chatMonoFont, fontFamilyFallback: chatMonoFallback);

/// utils/lucideIconHtml.js's registered `:lucide-name:` tokens.
const chatIconTokens = <String, IconData>{
  'chart-column': LucideIcons.chartColumn,
  'check': LucideIcons.check,
  'circle-check': LucideIcons.circleCheck,
  'circle-x': LucideIcons.circleX,
  'file-text': LucideIcons.fileText,
  'hand': LucideIcons.hand,
  'image': LucideIcons.image,
  'package': LucideIcons.package,
  'palette': LucideIcons.palette,
  'party-popper': LucideIcons.partyPopper,
  'rocket': LucideIcons.rocket,
  'search': LucideIcons.search,
  'settings': LucideIcons.settings,
  'smartphone': LucideIcons.smartphone,
  'sparkles': LucideIcons.sparkles,
  'triangle-alert': LucideIcons.triangleAlert,
  'wrench': LucideIcons.wrench,
};

/// (components)/AiMessageText.jsx + renderMarkdownHtml + globals.css's
/// `.ai-msg-text`: a chat message's Markdown rendered as selectable text.
///
/// The text colour and size come from [style] (the web's `className`), over
/// the ambient [DefaultTextStyle]; the size defaults to 14 (`text-sm`) and the
/// line height to 1.6.
///
/// [linkButtons] is the web's `.ai-link-buttons` wrapper: every link renders
/// as a blue pill with ↗ (the Autopilot thread, paired with
/// [withActionLinks]). Pressing a link calls [onLinkTap], or by default
/// [openChatLink] (connect links run the connect flow for [autopilotId]).
///
/// The web's collapse props live on [CollapsibleMessage], which clamps this.
class AiMessageText extends StatefulWidget {
  const AiMessageText({
    super.key,
    required this.text,
    this.tone = MessageTone.light,
    this.style,
    this.linkButtons = false,
    this.onLinkTap,
    this.autopilotId,
    this.selectable = true,
  });

  final String text;
  final MessageTone tone;
  final TextStyle? style;
  final bool linkButtons;
  final ValueChanged<String>? onLinkTap;
  final Object? autopilotId;

  /// Wraps the message in a [SelectionArea]. Turn off when an ancestor
  /// already provides one.
  final bool selectable;

  @override
  State<AiMessageText> createState() => _AiMessageTextState();
}

class _AiMessageTextState extends State<AiMessageText> {
  late List<MdBlock> _blocks = parseMarkdown(widget.text);
  final _recognizers = <String, TapGestureRecognizer>{};

  @override
  void didUpdateWidget(AiMessageText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _blocks = parseMarkdown(widget.text);
  }

  @override
  void dispose() {
    for (final r in _recognizers.values) {
      r.dispose();
    }
    super.dispose();
  }

  void _open(String href) {
    if (widget.onLinkTap != null) {
      widget.onLinkTap!(href);
    } else {
      unawaited(openChatLink(context, href, autopilotId: widget.autopilotId));
    }
  }

  TapGestureRecognizer _recognizer(String href) =>
      _recognizers.putIfAbsent(href, () => TapGestureRecognizer()..onTap = () => _open(href));

  @override
  Widget build(BuildContext context) {
    final ambient = DefaultTextStyle.of(context).style;
    var base = ambient.copyWith(fontSize: 14, height: 1.6).merge(widget.style);
    if (widget.style?.height == null) base = base.copyWith(height: 1.6);
    final body = LayoutBuilder(
      builder: (context, constraints) => _Renderer(
        base: base,
        dark: widget.tone == MessageTone.dark,
        linkButtons: widget.linkButtons,
        maxWidth: constraints.maxWidth,
        recognizer: _recognizer,
        open: _open,
      ).blocks(_blocks, top: true),
    );
    return widget.selectable ? SelectionArea(child: body) : body;
  }
}

/// The vertical margins a block carries (globals.css), collapsed between
/// neighbours like CSS margins.
typedef _Margins = (double top, double bottom);

class _Renderer {
  _Renderer({
    required this.base,
    required this.dark,
    required this.linkButtons,
    required this.maxWidth,
    required this.recognizer,
    required this.open,
  });

  final TextStyle base;
  final bool dark;
  final bool linkButtons;
  final double maxWidth;
  final TapGestureRecognizer Function(String href) recognizer;
  final void Function(String href) open;

  double get fs => base.fontSize ?? 14;
  Color get color => base.color ?? (dark ? Colors.white : Tw.gray900);

  // ── Blocks ──

  Widget blocks(List<MdBlock> list, {bool top = false, bool tight = false}) {
    final children = <Widget>[];
    double? prevBottom;
    for (var i = 0; i < list.length; i++) {
      final b = list[i];
      final (t, bottom) = _margins(b, tight: tight);
      if (prevBottom != null) {
        final gap = math.max(prevBottom, t);
        if (gap > 0) children.add(SizedBox(height: gap));
      }
      children.add(_block(b));
      prevBottom = bottom;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  double _headingSize(int level) => switch (level) { 1 => 1.25, 2 => 1.15, 3 => 1.05, _ => 1.0 } * fs;

  _Margins _margins(MdBlock b, {bool tight = false}) => switch (b) {
        // `li > p { margin: 0 }`.
        MdParagraph() => tight ? (0, 0) : (0, .75 * fs),
        MdHeading(:final level) => level <= 4 ? (_headingSize(level), .5 * _headingSize(level)) : (0, 0),
        MdList() => (.5 * fs, .75 * fs),
        MdCodeBlock(:final language) => language.isEmpty ? (.75 * fs, .75 * fs) : (16, 16),
        MdQuote() => (.5 * fs, .5 * fs),
        MdRule() => (fs, fs),
        MdTable() => (.75 * .95 * fs, .75 * .95 * fs),
      };

  Widget _block(MdBlock b) => switch (b) {
        MdParagraph(:final text) => _rich(parseInline(text), base),
        MdHeading(:final level, :final text) => _rich(
            parseInline(text),
            level <= 4 ? base.copyWith(fontSize: _headingSize(level), fontWeight: FontWeight.w600, height: 1.3) : base,
          ),
        MdCodeBlock() => _code(b),
        MdList() => _list(b),
        MdQuote(:final children) => Opacity(
            opacity: .85,
            child: Container(
              padding: EdgeInsets.only(left: .9 * fs),
              decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 3))),
              child: blocks(children),
            ),
          ),
        MdRule() => Container(height: 1, width: maxWidth.isFinite ? maxWidth : 0, color: color.withValues(alpha: .2)),
        MdTable() => _table(b),
      };

  Widget _rich(List<MdInline> nodes, TextStyle style, {TextAlign align = TextAlign.start}) =>
      Text.rich(TextSpan(children: _inline(nodes, style)), style: style, textAlign: align);

  Widget _list(MdList list) {
    final markerStyle = base.copyWith(color: color.withValues(alpha: .7));
    final items = <Widget>[];
    for (var i = 0; i < list.items.length; i++) {
      if (i > 0) items.add(SizedBox(height: .25 * fs));
      items.add(Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: 1.4 * fs),
            child: Padding(
              padding: EdgeInsets.only(right: .35 * fs),
              child: Text(
                list.ordered ? '${list.start + i}.' : '•',
                style: markerStyle,
                textAlign: TextAlign.right,
              ),
            ),
          ),
          SizedBox(width: .15 * fs),
          Flexible(child: blocks(list.items[i], tight: true)),
        ],
      ));
    }
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: items);
  }

  Widget _code(MdCodeBlock b) {
    final hasLang = b.language.isNotEmpty;
    final pre = Container(
      padding: EdgeInsets.symmetric(vertical: .85 * fs, horizontal: fs),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: hasLang
            ? const BorderRadius.vertical(bottom: Radius.circular(10))
            : BorderRadius.circular(10),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Text(
          b.code,
          style: base.copyWith(
            fontFamily: chatMonoFont,
            fontFamilyFallback: chatMonoFallback,
            fontSize: .85 * fs,
            color: const Color(0xFFF8F8F2),
            fontWeight: FontWeight.normal,
          ),
          softWrap: false,
        ),
      ),
    );
    if (!hasLang) return pre;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(
            color: Color(0xFF282C34),
            borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
            border: Border(bottom: BorderSide(color: Tw.gray400)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  b.language,
                  style: twText(12, color: Tw.gray400).copyWith(fontFamily: chatMonoFont, fontFamilyFallback: chatMonoFallback),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _CodeCopyButton(code: b.code),
            ],
          ),
        ),
        const SizedBox(height: 8),
        pre,
      ],
    );
  }

  Widget _table(MdTable t) {
    final style = base.copyWith(fontSize: .95 * fs);
    final borderColor = dark ? Colors.white.withValues(alpha: .25) : Colors.black.withValues(alpha: .15);
    TextAlign align(int c) => switch (c < t.aligns.length ? t.aligns[c] : MdAlign.none) {
          MdAlign.center => TextAlign.center,
          MdAlign.right => TextAlign.right,
          _ => TextAlign.left,
        };
    Widget cell(String text, int c, {bool head = false}) => Padding(
          padding: EdgeInsets.symmetric(vertical: .4 * style.fontSize!, horizontal: .6 * style.fontSize!),
          child: _rich(parseInline(text), head ? style.copyWith(fontWeight: FontWeight.w700) : style, align: align(c)),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: borderColor),
        children: [
          TableRow(children: [for (var c = 0; c < t.header.length; c++) cell(t.header[c], c, head: true)]),
          for (final row in t.rows) TableRow(children: [for (var c = 0; c < row.length; c++) cell(row[c], c)]),
        ],
      ),
    );
  }

  // ── Inline ──

  List<InlineSpan> _inline(List<MdInline> nodes, TextStyle style, {GestureRecognizer? tap}) {
    final spans = <InlineSpan>[];
    for (var i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      switch (n) {
        case MdText(:final text):
          spans.add(TextSpan(text: text, style: style, recognizer: tap, mouseCursor: tap == null ? null : SystemMouseCursors.click));
        case MdBreak():
          spans.add(TextSpan(text: '\n', style: style));
        case MdStyled(style: final kind, :final children):
          final s = switch (kind) {
            MdStyle.strong => style.copyWith(fontWeight: FontWeight.w600),
            MdStyle.em => style.copyWith(fontStyle: FontStyle.italic),
            MdStyle.strike => style.copyWith(
                decoration: TextDecoration.combine([
                  if (style.decoration != null) style.decoration!,
                  TextDecoration.lineThrough,
                ]),
                decorationColor: style.color),
          };
          spans.addAll(_inline(children, s, tap: tap));
        case MdCode(:final code):
          spans.add(TextSpan(
            text: code,
            recognizer: tap,
            style: style.copyWith(
              fontFamily: chatMonoFont,
              fontFamilyFallback: chatMonoFallback,
              fontSize: (style.fontSize ?? fs) * .9,
              backgroundColor: dark ? Colors.white.withValues(alpha: .18) : Colors.black.withValues(alpha: .06),
            ),
          ));
        case MdLink(:final href, :final children):
          if (linkButtons) {
            spans.add(WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: ChatLinkButton(label: mdPlainText(children), onTap: () => open(href), maxWidth: maxWidth),
            ));
          } else {
            final linkColor = dark ? const Color(0xFFDBEAFE) : const Color(0xFF2563EB);
            spans.addAll(_inline(
              children,
              style.copyWith(color: linkColor, decoration: TextDecoration.underline, decorationColor: linkColor),
              tap: recognizer(href),
            ));
          }
        case MdImage(:final src, :final alt):
          spans.add(WidgetSpan(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth.isFinite ? maxWidth : 600),
              child: Image.network(
                src,
                semanticLabel: alt,
                errorBuilder: (_, _, _) => Text(alt, style: style),
              ),
            ),
          ));
        case MdIcon(:final name):
          final icon = chatIconTokens[name];
          if (icon == null) break;
          final size = style.fontSize ?? fs;
          final last = i == nodes.length - 1 || nodes[i + 1] is MdBreak;
          spans.add(WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: last ? EdgeInsets.only(left: .35 * size) : EdgeInsets.only(right: .35 * size),
              child: Icon(icon, size: size, color: style.color ?? color),
            ),
          ));
      }
    }
    return spans;
  }
}

/// `.ai-link-buttons .ai-msg-text a`: a link as a blue pill with ↗.
class ChatLinkButton extends StatelessWidget {
  const ChatLinkButton({super.key, required this.label, required this.onTap, this.maxWidth = double.infinity});

  final String label;
  final VoidCallback onTap;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    const size = 13.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: .35 * size),
      child: Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: BoxConstraints(maxWidth: maxWidth),
          padding: const EdgeInsets.symmetric(vertical: .5 * size, horizontal: .95 * size),
          decoration: BoxDecoration(
            color: hover ? const Color(0xFF1D4ED8) : const Color(0xFF2563EB),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  style: const TextStyle(fontSize: size, fontWeight: FontWeight.w600, height: 1.2, color: Colors.white),
                ),
              ),
              const SizedBox(width: .4 * size),
              Text(
                '↗',
                style: TextStyle(fontSize: .9 * size, height: 1.2, color: Colors.white.withValues(alpha: .85)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// renderMarkdownHtml's `.copy-code-btn` in a fenced block's header.
class _CodeCopyButton extends StatefulWidget {
  const _CodeCopyButton({required this.code});

  final String code;

  @override
  State<_CodeCopyButton> createState() => _CodeCopyButtonState();
}

class _CodeCopyButtonState extends State<_CodeCopyButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: _copy,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: hover ? Tw.gray600 : Tw.gray400, borderRadius: BorderRadius.circular(4)),
          child: Text(_copied ? 'Copied'.tr : 'Copy'.tr, style: twText(12, weight: FontWeight.w500, color: Colors.white)),
        ),
      );
}
