import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/navigation/app_links.dart';

/// Renders a Help Vault answer (Tiptap HTML) the way the web page shows it.
///
/// The page wraps it in `prose prose-sm`, but the web app has no Tailwind
/// typography plugin, so those classes do nothing and preflight applies:
/// paragraphs, headings, list items and quotes are plain stacked lines at the
/// body size (no margins, no bullets, headings not enlarged), links keep the
/// text colour with no underline, `<strong>`/`<em>`/`<u>`/`<s>` and `<code>`
/// keep their usual meaning, `<pre>` keeps its whitespace.

String _decode(String s) => s
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&#x27;', "'")
    .replaceAll('&amp;', '&');

/// getPlainText: the answer's text content, trimmed.
String htmlPlainText(String? html) {
  if (html == null || html.isEmpty) return '';
  return _decode(html.replaceAll(RegExp(r'<[^>]*>'), '')).trim();
}

class _Style {
  const _Style({this.bold = false, this.italic = false, this.underline = false, this.strike = false, this.code = false, this.href});

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final bool code;
  final String? href;

  _Style copy({bool? bold, bool? italic, bool? underline, bool? strike, bool? code, String? href}) => _Style(
        bold: bold ?? this.bold,
        italic: italic ?? this.italic,
        underline: underline ?? this.underline,
        strike: strike ?? this.strike,
        code: code ?? this.code,
        href: href ?? this.href,
      );
}

class _Run {
  const _Run(this.text, this.style);
  final String text;
  final _Style style;
}

/// Splits [html] into block lines of styled runs.
List<List<_Run>> _parseHtmlBlocks(String html) {
  final blocks = <List<_Run>>[];
  List<_Run>? current;
  final stack = <(String, _Style)>[];
  var style = const _Style();
  var pre = 0;

  void endBlock() {
    if (current != null && current!.isNotEmpty) blocks.add(current!);
    current = null;
  }

  void startBlock() {
    endBlock();
    current = [];
  }

  void push(String tag, _Style next) {
    stack.add((tag, style));
    style = next;
  }

  void pop(String tag) {
    for (var i = stack.length - 1; i >= 0; i--) {
      if (stack[i].$1 == tag) {
        style = stack[i].$2;
        stack.removeRange(i, stack.length);
        return;
      }
    }
  }

  const blockTags = {'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li', 'blockquote', 'ul', 'ol', 'pre', 'hr'};

  for (final m in RegExp(r'<[^>]*>|[^<]+', dotAll: true).allMatches(html)) {
    final token = m[0]!;
    if (token.startsWith('<')) {
      final tm = RegExp(r'^<\s*(/)?\s*([a-zA-Z0-9]+)([^>]*)>').firstMatch(token);
      if (tm == null) continue;
      final closing = tm[1] != null;
      final name = tm[2]!.toLowerCase();
      final attrs = tm[3] ?? '';
      if (blockTags.contains(name)) {
        if (name == 'pre') pre += closing ? -1 : 1;
        // `<li><p>…</p></li>`: the paragraph continues the item's line.
        if (!closing && current != null && current!.isEmpty) continue;
        if (closing) {
          endBlock();
        } else {
          startBlock();
        }
        continue;
      }
      switch (name) {
        case 'br':
          (current ??= []).add(_Run('\n', style));
        case 'strong' || 'b':
          closing ? pop(name) : push(name, style.copy(bold: true));
        case 'em' || 'i':
          closing ? pop(name) : push(name, style.copy(italic: true));
        case 'u':
          closing ? pop(name) : push(name, style.copy(underline: true));
        case 's' || 'strike' || 'del':
          closing ? pop(name) : push(name, style.copy(strike: true));
        case 'code':
          closing ? pop(name) : push(name, style.copy(code: true));
        case 'a':
          if (closing) {
            pop(name);
          } else {
            final href = RegExp(r'''href\s*=\s*["']([^"']*)["']''', caseSensitive: false).firstMatch(attrs)?[1];
            push(name, style.copy(href: href == null ? null : _decode(href)));
          }
      }
      continue;
    }
    var text = _decode(token);
    if (pre == 0) {
      text = text.replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
      if ((current == null || current!.isEmpty) && text.trim().isEmpty) continue;
    }
    (current ??= []).add(_Run(text, style));
  }
  endBlock();
  return blocks;
}

class LcHtmlView extends StatefulWidget {
  const LcHtmlView({super.key, required this.html, required this.style});

  final String html;
  final TextStyle style;

  @override
  State<LcHtmlView> createState() => _LcHtmlViewState();
}

class _LcHtmlViewState extends State<LcHtmlView> {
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
    final blocks = _parseHtmlBlocks(widget.html);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final runs in blocks)
        Text.rich(TextSpan(style: widget.style, children: [
          for (final r in runs)
            TextSpan(
              text: r.text,
              mouseCursor: r.style.href != null ? SystemMouseCursors.click : null,
              recognizer: r.style.href == null ? null : _tap(r.style.href!),
              style: TextStyle(
                fontWeight: r.style.bold ? FontWeight.w700 : null,
                fontStyle: r.style.italic ? FontStyle.italic : null,
                fontFamily: r.style.code ? 'monospace' : null,
                decoration: TextDecoration.combine([
                  if (r.style.underline) TextDecoration.underline,
                  if (r.style.strike) TextDecoration.lineThrough,
                ]),
                decorationColor: widget.style.color,
              ),
            ),
        ])),
    ]);
  }

  TapGestureRecognizer _tap(String href) {
    final r = TapGestureRecognizer()..onTap = () => AppLinks.openExternal(href);
    _recognizers.add(r);
    return r;
  }
}
