import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import 'blog_form_widgets.dart';
import 'blog_html.dart';

/// TextEditor.jsx (RichTextEditor, Tiptap) in the same frame: toolbar row,
/// editing area with `minHeight`, word-count footer.
///
/// There is no rich-text editor on the desktop, so the area is a multi-line
/// field holding Markdown-style text; the toolbar buttons insert the matching
/// marks (**bold**, *italic*, __underline__, ~~strike~~, `code`, # headings,
/// - / 1. lists, > quotes, [links](url), ``` blocks). [BlogPostDialog]
/// converts to and from the HTML the web stores (blog_html.dart).
class BlogRichTextEditor extends StatefulWidget {
  const BlogRichTextEditor({
    super.key,
    required this.controller,
    this.onChanged,
    this.placeholder = /*tr*/ 'Write something…',
    this.minHeight = 220,
  });

  final TextEditingController controller;
  final VoidCallback? onChanged;
  final String placeholder;
  final double minHeight;

  @override
  State<BlogRichTextEditor> createState() => _BlogRichTextEditorState();
}

class _BlogRichTextEditorState extends State<BlogRichTextEditor> {
  final _focus = FocusNode();
  final _undo = UndoHistoryController();

  TextEditingController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_rebuild);
    _focus.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _c.removeListener(_rebuild);
    _focus.dispose();
    _undo.dispose();
    super.dispose();
  }

  void _commit(String text, TextSelection selection) {
    _c.value = TextEditingValue(text: text, selection: selection);
    widget.onChanged?.call();
    _focus.requestFocus();
  }

  TextSelection get _sel {
    final s = _c.selection;
    return s.isValid ? s : TextSelection.collapsed(offset: _c.text.length);
  }

  /// Wraps the selection in [mark] (or inserts an empty pair).
  void _wrap(String mark, [String? closing]) {
    final end = closing ?? mark;
    final s = _sel;
    final text = _c.text;
    final inner = s.textInside(text);
    final next = s.textBefore(text) + mark + inner + end + s.textAfter(text);
    _commit(
      next,
      inner.isEmpty
          ? TextSelection.collapsed(offset: s.start + mark.length)
          : TextSelection(baseOffset: s.start + mark.length, extentOffset: s.start + mark.length + inner.length),
    );
  }

  (int, int) _lineRange() {
    final s = _sel;
    final text = _c.text;
    final start = s.start == 0 ? 0 : text.lastIndexOf('\n', s.start - 1) + 1;
    var end = text.indexOf('\n', s.end);
    if (end < 0) end = text.length;
    return (start, end);
  }

  final _prefixes = RegExp(r'^(#{1,3}\s+|[-•]\s+|\d+[.)]\s+|>\s?)');

  /// Toggles [prefix] on each selected line (numbering ordered lists).
  void _linePrefix(String prefix, {bool ordered = false}) {
    final (start, end) = _lineRange();
    final text = _c.text;
    final lines = text.substring(start, end).split('\n');
    final has = lines.every((l) => ordered ? RegExp(r'^\d+[.)]\s').hasMatch(l) : l.startsWith(prefix));
    final out = <String>[];
    for (final (i, l) in lines.indexed) {
      final bare = l.replaceFirst(_prefixes, '');
      out.add(has ? bare : '${ordered ? '${i + 1}. ' : prefix}$bare');
    }
    final block = out.join('\n');
    _commit(text.replaceRange(start, end, block), TextSelection.collapsed(offset: start + block.length));
  }

  String get _blockType {
    final (start, end) = _lineRange();
    final line = _c.text.substring(start, end);
    final m = RegExp(r'^(#{1,3})\s').firstMatch(line);
    return m == null ? 'p' : 'h${m[1]!.length}';
  }

  void _setBlock(String v) {
    final (start, end) = _lineRange();
    final text = _c.text;
    final lines = text.substring(start, end).split('\n');
    final level = v == 'p' ? 0 : int.parse(v.substring(1));
    final block = lines
        .map((l) => '${level == 0 ? '' : '${'#' * level} '}${l.replaceFirst(RegExp(r'^#{1,3}\s+'), '')}')
        .join('\n');
    _commit(text.replaceRange(start, end, block), TextSelection.collapsed(offset: start + block.length));
  }

  Future<void> _link() async {
    final url = await showBlogDialog<String>(context, alignment: Alignment.center, builder: (_) => const _LinkPrompt());
    if (url == null) return;
    if (url.isEmpty) return;
    final s = _sel;
    final text = _c.text;
    final label = s.textInside(text).isEmpty ? url : s.textInside(text);
    final md = '[$label]($url)';
    _commit(s.textBefore(text) + md + s.textAfter(text), TextSelection.collapsed(offset: s.start + md.length));
  }

  void _codeBlock() {
    final s = _sel;
    final text = _c.text;
    final inner = s.textInside(text);
    final before = s.textBefore(text);
    final lead = before.isEmpty || before.endsWith('\n') ? '' : '\n';
    final md = '$lead```\n$inner\n```\n';
    _commit(before + md + s.textAfter(text), TextSelection.collapsed(offset: before.length + lead.length + 4 + inner.length));
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? Tw.darkBorder : Tw.gray300;
    final divider = dark ? Tw.darkBorder : Tw.gray200;
    Widget sep() => Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 4), color: divider);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkBg : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
        boxShadow: _focus.hasFocus ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Toolbar
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: dark ? Tw.darkCard : Tw.gray50,
            border: Border(bottom: BorderSide(color: divider)),
          ),
          child: Wrap(spacing: 2, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
            ValueListenableBuilder(
              valueListenable: _undo,
              builder: (context, value, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                _ToolbarBtn(label: '↺', title: 'Undo'.tr, onTap: () => _undo.undo()),
                const SizedBox(width: 2),
                _ToolbarBtn(label: '↻', title: 'Redo'.tr, onTap: () => _undo.redo()),
              ]),
            ),
            sep(),
            _HeadingSelect(value: _blockType, onChanged: _setBlock),
            sep(),
            _ToolbarBtn(label: 'B', title: 'Bold'.tr, bold: true, onTap: () => _wrap('**')),
            _ToolbarBtn(label: 'I', title: 'Italic'.tr, italic: true, onTap: () => _wrap('*')),
            _ToolbarBtn(label: 'U', title: 'Underline'.tr, underline: true, onTap: () => _wrap('__')),
            _ToolbarBtn(label: 'S', title: 'Strike'.tr, strike: true, onTap: () => _wrap('~~')),
            _ToolbarBtn(label: '<>', title: 'Inline Code'.tr, onTap: () => _wrap('`')),
            sep(),
            _ToolbarBtn(label: '•', title: 'Bullet List'.tr, onTap: () => _linePrefix('- ')),
            _ToolbarBtn(label: '1.', title: 'Ordered List'.tr, onTap: () => _linePrefix('', ordered: true)),
            _ToolbarBtn(label: '❝', title: 'Quote'.tr, onTap: () => _linePrefix('> ')),
            sep(),
            _ToolbarBtn(icon: LucideIcons.link, title: 'Insert Link'.tr, onTap: _link),
            _ToolbarBtn(label: '{ }', title: 'Code Block'.tr, onTap: _codeBlock),
          ]),
        ),
        // Editor (prose px-4 py-3, min-height)
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.minHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            // Tiptap's Mod-B / Mod-I / Mod-U keymap.
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.keyB, control: true): () => _wrap('**'),
                const SingleActivator(LogicalKeyboardKey.keyI, control: true): () => _wrap('*'),
                const SingleActivator(LogicalKeyboardKey.keyU, control: true): () => _wrap('__'),
                const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () => _wrap('**'),
                const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () => _wrap('*'),
                const SingleActivator(LogicalKeyboardKey.keyU, meta: true): () => _wrap('__'),
              },
              child: TextField(
                controller: _c,
                focusNode: _focus,
                undoController: _undo,
                minLines: (widget.minHeight - 24) ~/ 24,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                onChanged: (_) => widget.onChanged?.call(),
                style: twText(14, color: dark ? Tw.gray200 : Tw.gray700, lineHeight: 24),
                cursorColor: dark ? Tw.white : Tw.gray900,
                decoration: InputDecoration(
                  isCollapsed: true, contentPadding: EdgeInsets.zero,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: widget.placeholder.tr,
                  hintStyle: twText(14, color: Tw.gray400, lineHeight: 24),
                ),
              ),
            ),
          ),
        ),
        // Footer
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: dark ? Tw.darkCard : Tw.gray50,
            border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100)),
          ),
          child: Text('{count} words · MARKDOWN'.trf({'count': wordCount(_c.text)}),
              textAlign: TextAlign.right, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
        ),
      ]),
    );
  }
}

class _ToolbarBtn extends StatelessWidget {
  const _ToolbarBtn({
    this.label,
    this.icon,
    required this.title,
    required this.onTap,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
  });

  final String? label;
  final IconData? icon;
  final String title;
  final VoidCallback onTap;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final color = dark ? Tw.gray300 : Tw.gray600;
    // onMouseDown + preventDefault on the web: the click must not steal focus
    // from the editor, so the button itself never takes focus.
    return ExcludeFocus(
      child: Hoverable(
        tooltip: title,
        onTap: onTap,
        builder: (hover) => Container(
          constraints: const BoxConstraints(minWidth: 28),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: hover ? (dark ? Tw.darkBorder : Tw.gray100) : null,
            borderRadius: BorderRadius.circular(4),
          ),
          // widthFactor 1: as wide as the label, never the whole toolbar row.
          child: Center(
            widthFactor: 1,
            child: icon != null
              ? Icon(icon, size: 14, color: color)
              : Text(label!,
                  style: twText(14,
                      color: color,
                      weight: bold ? FontWeight.w700 : null,
                      decoration: underline
                          ? TextDecoration.underline
                          : strike
                              ? TextDecoration.lineThrough
                              : null)
                      .copyWith(fontStyle: italic ? FontStyle.italic : null)),
          ),
        ),
      ),
    );
  }
}

class _HeadingSelect extends StatelessWidget {
  const _HeadingSelect({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  static const _options = {
    'p': /*tr*/ 'Paragraph',
    'h1': /*tr*/ 'Heading 1',
    'h2': /*tr*/ 'Heading 2',
    'h3': /*tr*/ 'Heading 3',
  };

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return ExcludeFocus(
      child: Popover(
        offset: const Offset(0, 4),
        anchor: (context, toggle, open) => Hoverable(
          onTap: toggle,
          builder: (_) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: dark ? Tw.darkBg : Tw.white,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_options[value]!.tr, style: twText(12, color: dark ? Tw.gray300 : Tw.gray700)),
              const SizedBox(width: 6),
              Icon(LucideIcons.chevronDown, size: 12, color: dark ? Tw.gray400 : Tw.gray500),
            ]),
          ),
        ),
        panel: (context, close) => PopoverCard(
          width: 140,
          radius: 6,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final e in _options.entries)
              Hoverable(
                onTap: () {
                  close();
                  onChanged(e.key);
                },
                builder: (hover) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  color: e.key == value
                      ? (dark ? const Color(0x331D1D67) : Tw.primary50)
                      : hover
                          ? (dark ? Tw.darkBorder : Tw.gray100)
                          : null,
                  child: Text(e.value.tr, style: twText(12, color: dark ? Tw.gray200 : Tw.gray700)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// window.prompt('URL', 'https://').
class _LinkPrompt extends StatefulWidget {
  const _LinkPrompt();

  @override
  State<_LinkPrompt> createState() => _LinkPromptState();
}

class _LinkPromptState extends State<_LinkPrompt> {
  final _c = TextEditingController(text: 'https://');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focus.requestFocus();
      _c.selection = TextSelection(baseOffset: 0, extentOffset: _c.text.length);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _ok() => Navigator.of(context).pop(_c.text.trim());

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: 400,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('URL'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 8),
        BlogTextField(controller: _c, focusNode: _focus, onSubmitted: (_) => _ok()),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          _PromptButton(label: 'Cancel'.tr, onTap: () => Navigator.of(context).pop()),
          const SizedBox(width: 8),
          _PromptButton(label: 'OK'.tr, primary: true, onTap: _ok),
        ]),
      ]),
    );
  }
}

class _PromptButton extends StatelessWidget {
  const _PromptButton({required this.label, required this.onTap, this.primary = false});

  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: primary
              ? (hover ? Tw.primary700 : Tw.primary600)
              : (hover ? (dark ? Tw.darkBorder : Tw.gray200) : (dark ? Tw.darkBorder.withValues(alpha: .7) : Tw.gray100)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(label,
            style: twText(14, weight: FontWeight.w600, color: primary ? Tw.white : (dark ? Tw.gray300 : Tw.gray600))),
      ),
    );
  }
}
