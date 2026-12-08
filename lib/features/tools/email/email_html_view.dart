import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/navigation/app_links.dart';

/// A native approximation of the HTML email the web shows in `<iframe
/// srcDoc>` (template thumbnails, the template preview, the AI result, the
/// editor canvas). The desktop has no web view, so this lays the email out
/// with Flutter widgets: tables as rows of cells, block elements as boxes with
/// their inline `style` (background, padding, margin, border, radius, width,
/// text-align), text runs with colour / size / weight / style / decoration /
/// line-height / text-transform, images (network or data: URIs), links and
/// button-like links, lists and rules. `<head>`, `<style>` and `<script>` are
/// dropped — stylesheet classes are not applied, so a template that relies on
/// classes instead of inline styles is approximate. The exact rendering is one
/// click away through [EmailBrowser.openHtml].

// ── DOM ──────────────────────────────────────────────────────────────────────

sealed class HtmlNode {}

class HtmlTextNode extends HtmlNode {
  HtmlTextNode(this.text);
  final String text;
}

class HtmlElementNode extends HtmlNode {
  HtmlElementNode(this.tag, this.attrs) : style = parseInlineStyle(attrs['style'] ?? '');

  final String tag;
  final Map<String, String> attrs;
  final Map<String, String> style;
  final children = <HtmlNode>[];

  String? css(String key) => style[key];
}

const _voidTags = {'br', 'img', 'hr', 'meta', 'link', 'input', 'col', 'area', 'base', 'wbr', 'source', 'embed', 'param', 'track'};

final _entity = RegExp(r'&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);');
const _named = {
  'nbsp': ' ',
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'copy': '©',
  'reg': '®',
  'trade': '™',
  'hellip': '…',
  'mdash': '—',
  'ndash': '–',
  'rsquo': '’',
  'lsquo': '‘',
  'rdquo': '”',
  'ldquo': '“',
  'bull': '•',
  'middot': '·',
  'zwnj': '',
  'zwj': '',
  'raquo': '»',
  'laquo': '«',
  'euro': '€',
  'pound': '£',
};

String decodeHtmlEntities(String s) => s.replaceAllMapped(_entity, (m) {
      final e = m[1]!;
      if (e.startsWith('#x')) return String.fromCharCode(int.tryParse(e.substring(2), radix: 16) ?? 63);
      if (e.startsWith('#')) return String.fromCharCode(int.tryParse(e.substring(1)) ?? 63);
      return _named[e.toLowerCase()] ?? m[0]!;
    });

Map<String, String> parseInlineStyle(String style) {
  final out = <String, String>{};
  for (final part in style.split(';')) {
    final i = part.indexOf(':');
    if (i <= 0) continue;
    final key = part.substring(0, i).trim().toLowerCase();
    final value = part.substring(i + 1).replaceAll(RegExp(r'!\s*important', caseSensitive: false), '').trim();
    if (key.isNotEmpty && value.isNotEmpty) out[key] = value;
  }
  return out;
}

final _attr = RegExp(r'''([^\s=/>"']+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+)))?''');

/// Strips what never renders (comments, doctype, head, style, script, title)
/// and builds a lenient tree: unclosed `p`/`li`/`td`/`tr` close when a sibling
/// opens, stray closing tags are ignored.
HtmlElementNode parseEmailHtml(String html) {
  final cleaned = html
      .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '')
      .replaceAll(RegExp(r'<!DOCTYPE[^>]*>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<(script|style|head|title|noscript)\b[^>]*>[\s\S]*?</\1\s*>', caseSensitive: false), '');
  final root = HtmlElementNode('#root', const {});
  final stack = <HtmlElementNode>[root];

  void popTo(Set<String> tags, Set<String> stopAt) {
    for (var i = stack.length - 1; i > 0; i--) {
      final t = stack[i].tag;
      if (stopAt.contains(t)) return;
      if (tags.contains(t)) {
        stack.removeRange(i, stack.length);
        return;
      }
    }
  }

  for (final m in RegExp(r'<[^>]+>|[^<]+').allMatches(cleaned)) {
    final token = m[0]!;
    if (!token.startsWith('<')) {
      stack.last.children.add(HtmlTextNode(decodeHtmlEntities(token)));
      continue;
    }
    final tm = RegExp(r'^<\s*(/)?\s*([a-zA-Z][a-zA-Z0-9:-]*)([\s\S]*?)(/)?\s*>$').firstMatch(token);
    if (tm == null) continue;
    final tag = tm[2]!.toLowerCase();
    if (tm[1] != null) {
      for (var i = stack.length - 1; i > 0; i--) {
        if (stack[i].tag == tag) {
          stack.removeRange(i, stack.length);
          break;
        }
        // A closing table never reaches past its own table.
        if (stack[i].tag == 'table' && tag != 'table') break;
      }
      continue;
    }
    switch (tag) {
      case 'td' || 'th':
        popTo({'td', 'th'}, {'tr', 'table'});
      case 'tr':
        popTo({'tr'}, {'table'});
      case 'li':
        popTo({'li'}, {'ul', 'ol'});
      case 'p':
        popTo({'p'}, {'div', 'td', 'th', 'table', 'li', 'blockquote'});
    }
    final attrs = <String, String>{};
    for (final a in _attr.allMatches(tm[3] ?? '')) {
      attrs[a[1]!.toLowerCase()] = decodeHtmlEntities(a[2] ?? a[3] ?? a[4] ?? '');
    }
    final el = HtmlElementNode(tag, attrs);
    stack.last.children.add(el);
    if (!_voidTags.contains(tag) && tm[4] == null) stack.add(el);
  }
  return root;
}

/// The email's text content, whitespace collapsed (style/script excluded).
String emailHtmlPlainText(String html) {
  final buf = StringBuffer();
  void walk(HtmlNode n) {
    switch (n) {
      case HtmlTextNode(:final text):
        buf.write(text);
      case HtmlElementNode():
        if (n.tag == 'br') buf.write(' ');
        for (final c in n.children) {
          walk(c);
        }
        if (_blockTags.contains(n.tag)) buf.write(' ');
    }
  }

  walk(parseEmailHtml(html));
  return buf.toString().replaceAll(' ', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

// ── CSS values ───────────────────────────────────────────────────────────────

const _namedColors = {
  'white': Color(0xFFFFFFFF),
  'black': Color(0xFF000000),
  'red': Color(0xFFFF0000),
  'green': Color(0xFF008000),
  'blue': Color(0xFF0000FF),
  'yellow': Color(0xFFFFFF00),
  'orange': Color(0xFFFFA500),
  'purple': Color(0xFF800080),
  'pink': Color(0xFFFFC0CB),
  'gray': Color(0xFF808080),
  'grey': Color(0xFF808080),
  'silver': Color(0xFFC0C0C0),
  'navy': Color(0xFF000080),
  'teal': Color(0xFF008080),
  'maroon': Color(0xFF800000),
  'olive': Color(0xFF808000),
  'lime': Color(0xFF00FF00),
  'aqua': Color(0xFF00FFFF),
  'fuchsia': Color(0xFFFF00FF),
  'gold': Color(0xFFFFD700),
  'lightgray': Color(0xFFD3D3D3),
  'lightgrey': Color(0xFFD3D3D3),
  'darkgray': Color(0xFFA9A9A9),
  'darkgrey': Color(0xFFA9A9A9),
  'whitesmoke': Color(0xFFF5F5F5),
  'transparent': Color(0x00000000),
};

Color? parseCssColor(String? v) {
  if (v == null) return null;
  final s = v.trim().toLowerCase();
  if (s.startsWith('#')) {
    var hex = s.substring(1);
    if (hex.length == 3 || hex.length == 4) hex = hex.split('').map((c) => '$c$c').join();
    if (hex.length == 6) hex = 'ff$hex';
    if (hex.length == 8 && s.length == 9) hex = hex.substring(6) + hex.substring(0, 6);
    final n = int.tryParse(hex, radix: 16);
    return n == null || hex.length != 8 ? null : Color(n);
  }
  final rgb = RegExp(r'^rgba?\(([^)]*)\)').firstMatch(s);
  if (rgb != null) {
    final p = rgb[1]!.split(RegExp(r'[\s,/]+')).where((e) => e.isNotEmpty).toList();
    if (p.length < 3) return null;
    int ch(String x) => x.endsWith('%')
        ? ((double.tryParse(x.substring(0, x.length - 1)) ?? 0) * 2.55).round().clamp(0, 255)
        : (double.tryParse(x) ?? 0).round().clamp(0, 255);
    var a = 1.0;
    if (p.length > 3) a = p[3].endsWith('%') ? (double.tryParse(p[3].replaceAll('%', '')) ?? 100) / 100 : (double.tryParse(p[3]) ?? 1);
    return Color.fromARGB((a.clamp(0, 1) * 255).round(), ch(p[0]), ch(p[1]), ch(p[2]));
  }
  return _namedColors[s];
}

/// A length in logical px (`px`, `pt`, `em`/`rem` against [em], bare numbers).
/// Percentages and `auto` give null.
double? parseCssLength(String? v, {double em = 16}) {
  if (v == null) return null;
  final m = RegExp(r'^(-?[\d.]+)\s*(px|pt|em|rem)?$').firstMatch(v.trim().toLowerCase());
  if (m == null) return null;
  final n = double.tryParse(m[1]!);
  if (n == null) return null;
  return switch (m[2]) { 'pt' => n * 4 / 3, 'em' => n * em, 'rem' => n * 16, _ => n };
}

double? _percent(String? v) {
  final m = RegExp(r'^([\d.]+)\s*%$').firstMatch(v?.trim() ?? '');
  return m == null ? null : double.tryParse(m[1]!);
}

/// `padding: 10px 20px` style shorthands, then the `-top/-right/…` longhands.
EdgeInsets? _box(HtmlElementNode el, String prop, {double em = 16}) {
  final parts = (el.css(prop) ?? '').split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
  double v(String s) => parseCssLength(s, em: em) ?? 0;
  var t = 0.0, r = 0.0, b = 0.0, l = 0.0;
  var any = false;
  if (parts.isNotEmpty) {
    any = true;
    final p = switch (parts.length) {
      1 => [parts[0], parts[0], parts[0], parts[0]],
      2 => [parts[0], parts[1], parts[0], parts[1]],
      3 => [parts[0], parts[1], parts[2], parts[1]],
      _ => parts.sublist(0, 4),
    };
    t = v(p[0]);
    r = v(p[1]);
    b = v(p[2]);
    l = v(p[3]);
  }
  for (final (side, set) in [
    ('top', (double x) => t = x),
    ('right', (double x) => r = x),
    ('bottom', (double x) => b = x),
    ('left', (double x) => l = x),
  ]) {
    final s = el.css('$prop-$side');
    if (s != null) {
      any = true;
      set(v(s));
    }
  }
  if (!any) return null;
  return EdgeInsets.fromLTRB(l.clamp(0, 2000), t.clamp(0, 2000), r.clamp(0, 2000), b.clamp(0, 2000));
}

bool _autoMargin(HtmlElementNode el) {
  final m = (el.css('margin') ?? '').split(RegExp(r'\s+'));
  if (m.length >= 2 && m[1] == 'auto') return true;
  if (m.length == 1 && m[0] == 'auto') return true;
  return el.css('margin-left') == 'auto' && el.css('margin-right') == 'auto';
}

TextAlign? _textAlign(String? v) => switch (v?.trim().toLowerCase()) {
      'center' || 'middle' => TextAlign.center,
      'right' => TextAlign.right,
      'left' => TextAlign.left,
      'justify' => TextAlign.justify,
      _ => null,
    };

const _blockTags = {
  'div', 'p', 'table', 'tbody', 'thead', 'tfoot', 'tr', 'td', 'th', 'center', 'section', 'article', 'header',
  'footer', 'main', 'nav', 'aside', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'li', 'blockquote', 'hr', 'pre',
  'body', 'html', 'form', 'figure', 'figcaption', 'address', '#root', 'dl', 'dt', 'dd',
};

// ── Inherited text style ─────────────────────────────────────────────────────

class _Inh {
  const _Inh({
    this.color = const Color(0xFF000000),
    this.size = 16,
    this.weight = FontWeight.w400,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.height,
    this.align = TextAlign.left,
    this.upper = false,
    this.href,
    this.pre = false,
    this.mono = false,
    this.cellPadding,
  });

  final Color color;
  final double size;
  final FontWeight weight;
  final bool italic;
  final bool underline;
  final bool strike;
  final double? height;
  final TextAlign align;
  final bool upper;
  final String? href;
  final bool pre;
  final bool mono;

  /// A table's `cellpadding`, applied to its cells.
  final double? cellPadding;

  _Inh copy({
    Color? color,
    double? size,
    FontWeight? weight,
    bool? italic,
    bool? underline,
    bool? strike,
    double? height,
    TextAlign? align,
    bool? upper,
    String? href,
    bool? pre,
    bool? mono,
    double? cellPadding,
    bool clearCellPadding = false,
  }) =>
      _Inh(
        color: color ?? this.color,
        size: size ?? this.size,
        weight: weight ?? this.weight,
        italic: italic ?? this.italic,
        underline: underline ?? this.underline,
        strike: strike ?? this.strike,
        height: height ?? this.height,
        align: align ?? this.align,
        upper: upper ?? this.upper,
        href: href ?? this.href,
        pre: pre ?? this.pre,
        mono: mono ?? this.mono,
        cellPadding: clearCellPadding ? null : (cellPadding ?? this.cellPadding),
      );

  TextStyle get textStyle => TextStyle(
        color: color,
        fontSize: size,
        fontWeight: weight,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        height: height,
        fontFamily: mono ? 'monospace' : null,
        decoration: TextDecoration.combine([
          if (underline) TextDecoration.underline,
          if (strike) TextDecoration.lineThrough,
        ]),
        decorationColor: color,
      );
}

FontWeight? _weight(String? v) {
  final s = v?.trim().toLowerCase();
  if (s == null) return null;
  if (s == 'bold' || s == 'bolder') return FontWeight.w700;
  if (s == 'normal' || s == 'lighter') return FontWeight.w400;
  final n = int.tryParse(s);
  if (n == null) return null;
  return FontWeight.values[((n / 100).round() - 1).clamp(0, 8)];
}

/// What an element changes in the inherited text style.
_Inh _apply(HtmlElementNode el, _Inh inh) {
  var out = inh;
  switch (el.tag) {
    case 'strong' || 'b' || 'th':
      out = out.copy(weight: FontWeight.w700);
    case 'em' || 'i' || 'cite':
      out = out.copy(italic: true);
    case 'u' || 'ins':
      out = out.copy(underline: true);
    case 's' || 'strike' || 'del':
      out = out.copy(strike: true);
    case 'small':
      out = out.copy(size: inh.size * .833);
    case 'big':
      out = out.copy(size: inh.size * 1.2);
    case 'code' || 'kbd' || 'samp' || 'tt':
      out = out.copy(mono: true);
    case 'pre':
      out = out.copy(mono: true, pre: true);
    case 'center':
      out = out.copy(align: TextAlign.center);
    case 'a':
      out = out.copy(color: const Color(0xFF0000EE), underline: true, href: el.attrs['href'] ?? '');
    case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
      const scale = {'h1': 2.0, 'h2': 1.5, 'h3': 1.17, 'h4': 1.0, 'h5': .83, 'h6': .67};
      out = out.copy(size: inh.size * scale[el.tag]!, weight: FontWeight.w700);
    case 'font':
      final c = parseCssColor(el.attrs['color']);
      final sz = int.tryParse(el.attrs['size'] ?? '');
      out = out.copy(
          color: c,
          size: sz == null ? null : const [10.0, 13.0, 16.0, 18.0, 24.0, 32.0, 48.0][(sz - 1).clamp(0, 6)]);
    case 'table':
      // Tables reset alignment in quirks-free email rendering only when told to.
      out = out.copy(cellPadding: double.tryParse(el.attrs['cellpadding'] ?? ''), clearCellPadding: true);
  }
  final attrAlign = _textAlign(el.attrs['align']);
  if (attrAlign != null && el.tag != 'table' && el.tag != 'img') out = out.copy(align: attrAlign);
  final c = parseCssColor(el.css('color'));
  if (c != null) out = out.copy(color: c);
  final fs = el.css('font-size');
  if (fs != null) {
    final pct = _percent(fs);
    final px = pct != null ? inh.size * pct / 100 : parseCssLength(fs, em: inh.size);
    if (px != null && px > 0) out = out.copy(size: px);
  }
  final fw = _weight(el.css('font-weight'));
  if (fw != null) out = out.copy(weight: fw);
  final st = el.css('font-style');
  if (st != null) out = out.copy(italic: st.contains('italic') || st.contains('oblique'));
  final deco = el.css('text-decoration') ?? el.css('text-decoration-line');
  if (deco != null) {
    out = deco.contains('none')
        ? _Inh(
            color: out.color,
            size: out.size,
            weight: out.weight,
            italic: out.italic,
            height: out.height,
            align: out.align,
            upper: out.upper,
            href: out.href,
            pre: out.pre,
            mono: out.mono,
            cellPadding: out.cellPadding,
          )
        : out.copy(underline: deco.contains('underline') ? true : null, strike: deco.contains('line-through') ? true : null);
  }
  final lh = el.css('line-height');
  if (lh != null) {
    final n = double.tryParse(lh.trim());
    final pct = _percent(lh);
    final px = parseCssLength(lh, em: out.size);
    final h = n ?? (pct != null ? pct / 100 : (px != null && out.size > 0 ? px / out.size : null));
    if (h != null && h > 0) out = out.copy(height: h);
  }
  final ta = _textAlign(el.css('text-align'));
  if (ta != null) out = out.copy(align: ta);
  final tt = el.css('text-transform');
  if (tt != null) out = out.copy(upper: tt.contains('uppercase'));
  return out;
}

// ── View ─────────────────────────────────────────────────────────────────────

/// Renders [html] at the width it is given (wrap in a `SizedBox(width: 660)`
/// for the template's design width). The background is the email's own (white
/// by default, as in the web's `bg-white` iframes) whatever the app theme.
class EmailHtmlView extends StatefulWidget {
  const EmailHtmlView({super.key, required this.html, this.interactive = true});

  final String html;

  /// False for thumbnails: links don't react.
  final bool interactive;

  @override
  State<EmailHtmlView> createState() => _EmailHtmlViewState();
}

class _EmailHtmlViewState extends State<EmailHtmlView> {
  final _recognizers = <TapGestureRecognizer>[];
  HtmlElementNode? _root;
  String? _parsed;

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

  void _open(String href) {
    final h = href.trim();
    if (h.startsWith('http://') || h.startsWith('https://') || h.startsWith('mailto:')) AppLinks.openExternal(h);
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    if (_parsed != widget.html) {
      _root = parseEmailHtml(widget.html);
      _parsed = widget.html;
    }
    final base = DefaultTextStyle.of(context).style;
    final content = DefaultTextStyle(
      style: base.copyWith(color: const Color(0xFF000000), fontSize: 16, fontWeight: FontWeight.w400, height: null, decoration: TextDecoration.none),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: _children(_root!.children, const _Inh()),
      ),
    );
    return widget.interactive ? content : IgnorePointer(child: content);
  }

  bool _isBlock(HtmlNode n) {
    if (n is! HtmlElementNode) return false;
    final display = n.css('display');
    if (display == 'none') return true; // dropped as a block, renders nothing
    if (display == 'block' || display == 'flex' || display == 'table') return true;
    if (display == 'inline' || display == 'inline-block') return false;
    if (n.tag == 'img') return false;
    return _blockTags.contains(n.tag);
  }

  /// Blocks stacked; runs of inline content gathered into one paragraph.
  List<Widget> _children(List<HtmlNode> nodes, _Inh inh) {
    final out = <Widget>[];
    var run = <HtmlNode>[];
    void flush() {
      if (run.isEmpty) return;
      final p = _paragraph(run, inh);
      if (p != null) out.add(p);
      run = [];
    }

    for (final n in nodes) {
      if (_isBlock(n)) {
        flush();
        final w = _block(n as HtmlElementNode, inh);
        if (w != null) out.add(w);
      } else {
        run.add(n);
      }
    }
    flush();
    return out;
  }

  Widget? _paragraph(List<HtmlNode> nodes, _Inh inh) {
    final spans = <InlineSpan>[];
    for (final n in nodes) {
      _inline(n, inh, spans);
    }
    // Trim the paragraph's leading / trailing collapsed whitespace.
    while (spans.isNotEmpty && spans.first is TextSpan && ((spans.first as TextSpan).text ?? '').trim().isEmpty && !inh.pre) {
      spans.removeAt(0);
    }
    while (spans.isNotEmpty && spans.last is TextSpan && ((spans.last as TextSpan).text ?? '').trim().isEmpty && !inh.pre) {
      spans.removeLast();
    }
    if (spans.isEmpty) return null;
    if (spans.length == 1 && spans.first is WidgetSpan) {
      final child = (spans.first as WidgetSpan).child;
      return Align(alignment: _alignOf(inh.align), child: child);
    }
    return Text.rich(TextSpan(children: spans), textAlign: inh.align, style: inh.textStyle);
  }

  static Alignment _alignOf(TextAlign a) => switch (a) {
        TextAlign.center => Alignment.topCenter,
        TextAlign.right || TextAlign.end => Alignment.topRight,
        _ => Alignment.topLeft,
      };

  void _inline(HtmlNode n, _Inh inh, List<InlineSpan> spans) {
    switch (n) {
      case HtmlTextNode(:final text):
        var t = inh.pre ? text : text.replaceAll(RegExp(r'[ \t\r\n\f]+'), ' ');
        if (inh.upper) t = t.toUpperCase();
        if (t.isEmpty) return;
        // Collapse a space that follows another space across spans.
        if (!inh.pre && t.startsWith(' ') && spans.isNotEmpty && spans.last is TextSpan) {
          final prev = (spans.last as TextSpan).text ?? '';
          if (prev.endsWith(' ') || prev.endsWith('\n')) t = t.substring(1);
        }
        if (t.isEmpty) return;
        final href = inh.href;
        spans.add(TextSpan(
          text: t,
          style: inh.textStyle,
          recognizer: href != null && widget.interactive ? _tap(href) : null,
          mouseCursor: href != null && widget.interactive ? SystemMouseCursors.click : null,
        ));
      case HtmlElementNode():
        if (n.css('display') == 'none') return;
        if (n.tag == 'br') {
          spans.add(TextSpan(text: '\n', style: inh.textStyle));
          return;
        }
        if (n.tag == 'img') {
          spans.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: _image(n)));
          return;
        }
        if (_boxed(n)) {
          spans.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: _inlineBox(n, inh)));
          return;
        }
        final next = _apply(n, inh);
        for (final c in n.children) {
          _inline(c, next, spans);
        }
    }
  }

  /// An inline element drawn as a box: a link styled as a button, a padded
  /// or coloured `inline-block`.
  bool _boxed(HtmlElementNode n) =>
      _background(n) != null ||
      n.css('padding') != null ||
      n.css('border') != null ||
      n.css('display') == 'inline-block';

  Widget _inlineBox(HtmlElementNode n, _Inh inh) {
    final next = _apply(n, inh);
    final spans = <InlineSpan>[];
    for (final c in n.children) {
      _inline(c, next, spans);
    }
    Widget box = Container(
      padding: _box(n, 'padding', em: next.size),
      decoration: _decoration(n),
      child: Text.rich(TextSpan(children: spans), style: next.textStyle, textAlign: TextAlign.center),
    );
    final w = parseCssLength(n.css('width') ?? n.attrs['width']);
    if (w != null) box = SizedBox(width: w, child: box);
    final href = n.tag == 'a' ? n.attrs['href'] : null;
    if (href != null && widget.interactive) {
      box = MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(onTap: () => _open(href), child: box));
    }
    return box;
  }

  TapGestureRecognizer _tap(String href) {
    final r = TapGestureRecognizer()..onTap = () => _open(href);
    _recognizers.add(r);
    return r;
  }

  Color? _background(HtmlElementNode n) {
    final bg = parseCssColor(n.css('background-color')) ??
        parseCssColor(n.attrs['bgcolor']) ??
        parseCssColor((n.css('background') ?? '').split(RegExp(r'\s+(?![^(]*\))')).firstWhere(
              (p) => parseCssColor(p) != null,
              orElse: () => '',
            ));
    return bg == null || bg.a == 0 ? null : bg;
  }

  String? _backgroundImage(HtmlElementNode n) {
    final css = '${n.css('background-image') ?? ''} ${n.css('background') ?? ''}';
    final m = RegExp(r'''url\(\s*['"]?([^'")]+)['"]?\s*\)''').firstMatch(css);
    final url = m?[1] ?? n.attrs['background'];
    return url == null || !(url.startsWith('http') || url.startsWith('data:')) ? null : url;
  }

  BoxDecoration? _decoration(HtmlElementNode n) {
    final bg = _background(n);
    final bgImage = _backgroundImage(n);
    final radius = parseCssLength((n.css('border-radius') ?? '').split(RegExp(r'\s+')).first);
    Border? border;
    final b = n.css('border');
    if (b != null && !b.contains('none')) {
      final parts = b.split(RegExp(r'\s+(?![^(]*\))'));
      final w = parts.map((p) => parseCssLength(p)).whereType<double>().firstOrNull ?? 1;
      final c = parts.map(parseCssColor).whereType<Color>().firstOrNull ?? const Color(0xFF000000);
      if (w > 0) border = Border.all(color: c, width: w);
    } else {
      final width = double.tryParse(n.attrs['border'] ?? '');
      if (n.tag == 'table' && width != null && width > 0) border = Border.all(color: const Color(0xFF808080), width: width);
    }
    BorderSide side(String s) {
      final v = n.css('border-$s');
      if (v == null || v.contains('none')) return BorderSide.none;
      final parts = v.split(RegExp(r'\s+(?![^(]*\))'));
      final w = parts.map((p) => parseCssLength(p)).whereType<double>().firstOrNull ?? 1;
      final c = parts.map(parseCssColor).whereType<Color>().firstOrNull ?? const Color(0xFF000000);
      return w > 0 ? BorderSide(color: c, width: w) : BorderSide.none;
    }

    if (border == null &&
        ['top', 'right', 'bottom', 'left'].any((s) => n.css('border-$s') != null)) {
      border = Border(top: side('top'), right: side('right'), bottom: side('bottom'), left: side('left'));
    }
    if (bg == null && bgImage == null && border == null && radius == null) return null;
    return BoxDecoration(
      color: bg,
      image: bgImage == null ? null : DecorationImage(image: _provider(bgImage), fit: BoxFit.cover, onError: (_, _) {}),
      border: border,
      // Flutter only rounds uniform borders.
      borderRadius: radius == null || radius <= 0 || (border != null && !border.isUniform)
          ? null
          : BorderRadius.circular(radius),
    );
  }

  ImageProvider _provider(String src) {
    if (src.startsWith('data:')) {
      try {
        return MemoryImage(UriData.parse(src).contentAsBytes());
      } catch (_) {}
    }
    return NetworkImage(src);
  }

  Widget _image(HtmlElementNode n) {
    final src = n.attrs['src'] ?? '';
    final w = parseCssLength(n.css('width')) ?? parseCssLength(n.attrs['width']);
    final h = parseCssLength(n.css('height')) ?? parseCssLength(n.attrs['height']);
    final pctWidth = _percent(n.css('width') ?? n.attrs['width'] ?? n.css('max-width'));
    Widget placeholder() => Container(
          width: w,
          height: h ?? 120,
          color: const Color(0xFFF3F4F6),
          alignment: Alignment.center,
          child: const Icon(LucideIcons.image, size: 24, color: Color(0xFF9CA3AF)),
        );
    Widget img;
    if (!(src.startsWith('http') || src.startsWith('data:'))) {
      img = placeholder();
    } else {
      img = Image(
        image: _provider(src),
        width: w,
        height: h,
        fit: w != null && h != null ? BoxFit.cover : BoxFit.contain,
        errorBuilder: (_, _, _) => placeholder(),
      );
    }
    final radius = parseCssLength(n.css('border-radius'));
    if (radius != null && radius > 0) img = ClipRRect(borderRadius: BorderRadius.circular(radius), child: img);
    if (pctWidth != null && w == null) img = FractionallySizedBox(widthFactor: (pctWidth / 100).clamp(0.0, 1.0), child: img);
    if (n.css('display') == 'block' && _autoMargin(n)) img = Center(child: img);
    return img;
  }

  Widget? _block(HtmlElementNode el, _Inh inh) {
    if (el.css('display') == 'none') return null;
    final next = _apply(el, inh);
    switch (el.tag) {
      case 'hr':
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          height: 1,
          color: parseCssColor(el.css('border-color')) ?? const Color(0xFFD1D5DB),
        );
      case 'img':
        return Align(alignment: _alignOf(_textAlign(el.attrs['align']) ?? inh.align), child: _image(el));
      case 'table':
        return _wrapBox(el, inh, next, _table(el, next));
      case 'tbody' || 'thead' || 'tfoot':
        return _table(el, next);
      case 'tr':
        return _row(el, next);
      case 'ul' || 'ol':
        final ordered = el.tag == 'ol';
        var i = 0;
        final items = <Widget>[];
        for (final c in el.children) {
          if (c is! HtmlElementNode) continue;
          if (c.tag != 'li') {
            final w = _block(c, next);
            if (w != null) items.add(w);
            continue;
          }
          i++;
          final liInh = _apply(c, next);
          items.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 24,
              child: Text(ordered ? '$i.' : '•', style: liInh.textStyle, textAlign: TextAlign.right),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: _children(c.children, liInh),
              ),
            ),
          ]));
        }
        final margin = _box(el, 'margin', em: next.size) ?? EdgeInsets.symmetric(vertical: next.size);
        return Padding(
          padding: margin,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: items),
        );
    }
    final children = _children(el.children, next);
    final content = children.length == 1
        ? children.first
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children);
    return _wrapBox(el, inh, next, children.isEmpty ? const SizedBox.shrink() : content);
  }

  /// Padding, decoration, margin, width / max-width / height and centring
  /// around a block's content.
  Widget _wrapBox(HtmlElementNode el, _Inh inh, _Inh next, Widget content) {
    var padding = _box(el, 'padding', em: next.size);
    if ((el.tag == 'td' || el.tag == 'th') && inh.cellPadding != null) padding ??= EdgeInsets.all(inh.cellPadding!);
    if (el.tag == 'blockquote') padding ??= const EdgeInsets.only(left: 16);
    var margin = _box(el, 'margin', em: next.size);
    margin ??= switch (el.tag) {
        'p' => EdgeInsets.symmetric(vertical: next.size),
        'h1' => EdgeInsets.symmetric(vertical: next.size * .67),
        'h2' => EdgeInsets.symmetric(vertical: next.size * .83),
        'h3' || 'h4' => EdgeInsets.symmetric(vertical: next.size),
        'h5' || 'h6' => EdgeInsets.symmetric(vertical: next.size * 1.5),
        'blockquote' => const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
        _ => null,
      };
    final height = parseCssLength(el.css('height')) ?? parseCssLength(el.attrs['height']);
    final minHeight = parseCssLength(el.css('min-height'));
    Widget box = Container(
      padding: padding,
      decoration: _decoration(el),
      constraints: height != null || minHeight != null ? BoxConstraints(minHeight: height ?? minHeight ?? 0) : null,
      child: content,
    );
    final width = parseCssLength(el.css('width')) ?? (el.tag == 'td' || el.tag == 'th' ? null : parseCssLength(el.attrs['width']));
    final maxWidth = parseCssLength(el.css('max-width'));
    final pct = el.tag == 'td' || el.tag == 'th' ? null : _percent(el.css('width') ?? el.attrs['width']);
    final limit = [width, maxWidth].whereType<double>().fold<double?>(null, (a, b) => a == null ? b : (a < b ? a : b));
    final centred = _autoMargin(el) ||
        (el.tag == 'table' && _textAlign(el.attrs['align']) == TextAlign.center) ||
        inh.align == TextAlign.center;
    final alignment = centred
        ? Alignment.topCenter
        : (el.tag == 'table' && _textAlign(el.attrs['align']) == TextAlign.right) || inh.align == TextAlign.right
            ? Alignment.topRight
            : Alignment.topLeft;
    if (limit != null) {
      box = Align(alignment: alignment, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: limit), child: box));
    } else if (pct != null && pct < 100) {
      box = Align(alignment: alignment, child: FractionallySizedBox(widthFactor: (pct / 100).clamp(0.0, 1.0), child: box));
    }
    if (margin != null) {
      // `auto` margins came through as 0; centring is handled above.
      box = Padding(padding: margin, child: box);
    }
    return box;
  }

  /// Rows of a table (through its tbody/thead/tfoot).
  Widget _table(HtmlElementNode el, _Inh inh) {
    final rows = <Widget>[];
    for (final c in el.children) {
      if (c is! HtmlElementNode) continue;
      final w = _block(c, inh);
      if (w != null) rows.add(w);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: rows);
  }

  /// A row: its cells side by side, each taking its share of the width
  /// (`width="50%"`, `width="300"` — the numbers become flex weights).
  Widget _row(HtmlElementNode tr, _Inh inh) {
    final cells = [for (final c in tr.children) if (c is HtmlElementNode && (c.tag == 'td' || c.tag == 'th')) c];
    if (cells.isEmpty) return const SizedBox.shrink();
    final rowInh = inh;
    final weights = [
      for (final c in cells) _percent(c.css('width') ?? c.attrs['width']) ?? parseCssLength(c.css('width') ?? c.attrs['width'])
    ];
    final known = weights.whereType<double>().where((w) => w > 0).toList();
    final fallback = known.isEmpty ? 1.0 : known.reduce((a, b) => a + b) / known.length;
    final children = <Widget>[
      for (final (i, c) in cells.indexed)
        Expanded(
          flex: ((weights[i] ?? fallback) * (known.isEmpty ? 1 : 10)).round().clamp(1, 100000),
          child: _block(c, rowInh) ?? const SizedBox.shrink(),
        ),
    ];
    final stretch = cells.length > 1 && cells.any((c) => _background(c) != null);
    Widget row = Row(
      crossAxisAlignment: stretch ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
      children: children,
    );
    if (stretch) row = IntrinsicHeight(child: row);
    final deco = _decoration(tr);
    return deco == null ? row : DecoratedBox(decoration: deco, child: row);
  }
}

/// The 660px email drawn at [width] (a scaled-down thumbnail when smaller,
/// like the web's `transform: scale(containerW / 660)`), clipped to the box.
class EmailHtmlThumbnail extends StatelessWidget {
  const EmailHtmlThumbnail({super.key, required this.html});

  final String html;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: FittedBox(
          fit: BoxFit.fitWidth,
          alignment: Alignment.topCenter,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: 660,
            child: ColoredBox(color: const Color(0xFFFFFFFF), child: EmailHtmlView(html: html, interactive: false)),
          ),
        ),
      );
}
