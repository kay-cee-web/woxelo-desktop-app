/// utils/renderMarkdownHtml.js: the Markdown dialect AI chat replies are
/// written in, parsed into a small tree that [AiMessageText] renders natively.
///
/// The web runs `marked` with `{ gfm: true, breaks: true }`, so this follows
/// GFM with single newlines as line breaks:
///
///   blocks   ATX and setext headings, paragraphs, fenced and indented code,
///            bullet and ordered lists (nested), block quotes, rules, tables
///   inline   **strong**, *em*, ***both***, ~~strike~~, `code`, [links](url),
///            `<https://autolinks>`, bare https:// and www. URLs,
///            ![images](url), backslash escapes, `<br>`, HTML entities
///
/// plus utils/lucideIconHtml.js's `:lucide-name:` tokens, which become inline
/// icons (an unregistered name is dropped, as on the web).
///
/// Raw HTML other than a line break is shown as text: the web passes it through
/// DOMPurify, but AI replies do not write it and a native renderer has no use
/// for it.
library;

// ── Tree ─────────────────────────────────────────────────────────────────────

sealed class MdBlock {
  const MdBlock();
}

class MdParagraph extends MdBlock {
  const MdParagraph(this.text);
  final String text;
}

class MdHeading extends MdBlock {
  const MdHeading(this.level, this.text);
  final int level;
  final String text;
}

class MdCodeBlock extends MdBlock {
  const MdCodeBlock(this.code, {this.language = ''});
  final String code;

  /// The fence's info string; '' for an indented block or a bare fence.
  final String language;
}

class MdList extends MdBlock {
  const MdList({required this.ordered, this.start = 1, required this.items});
  final bool ordered;
  final int start;
  final List<List<MdBlock>> items;
}

class MdQuote extends MdBlock {
  const MdQuote(this.children);
  final List<MdBlock> children;
}

class MdRule extends MdBlock {
  const MdRule();
}

enum MdAlign { none, left, center, right }

class MdTable extends MdBlock {
  const MdTable(this.header, this.rows, this.aligns);
  final List<String> header;
  final List<List<String>> rows;
  final List<MdAlign> aligns;
}

sealed class MdInline {
  const MdInline();
}

class MdText extends MdInline {
  const MdText(this.text);
  final String text;
}

enum MdStyle { strong, em, strike }

class MdStyled extends MdInline {
  const MdStyled(this.style, this.children);
  final MdStyle style;
  final List<MdInline> children;
}

class MdCode extends MdInline {
  const MdCode(this.code);
  final String code;
}

class MdLink extends MdInline {
  const MdLink(this.href, this.children);
  final String href;
  final List<MdInline> children;
}

class MdImage extends MdInline {
  const MdImage(this.src, this.alt);
  final String src;
  final String alt;
}

class MdBreak extends MdInline {
  const MdBreak();
}

class MdIcon extends MdInline {
  const MdIcon(this.name);
  final String name;
}

/// The text a run of inlines reads as (a link button's label, a copy).
String mdPlainText(List<MdInline> nodes) {
  final out = StringBuffer();
  for (final n in nodes) {
    switch (n) {
      case MdText(:final text):
        out.write(text);
      case MdStyled(:final children):
        out.write(mdPlainText(children));
      case MdCode(:final code):
        out.write(code);
      case MdLink(:final children):
        out.write(mdPlainText(children));
      case MdImage(:final alt):
        out.write(alt);
      case MdBreak():
        out.write('\n');
      case MdIcon():
        break;
    }
  }
  return out.toString();
}

// ── Blocks ───────────────────────────────────────────────────────────────────

List<MdBlock> parseMarkdown(String source) {
  final text = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n').replaceAll('\t', '    ');
  return _BlockParser(text.split('\n')).parse();
}

final _fence = RegExp(r'^( {0,3})(`{3,}|~{3,})\s*(.*)$');
final _heading = RegExp(r'^ {0,3}(#{1,6})(?:[ \t]+(.*?))?(?:[ \t]+#+)?[ \t]*$');
final _rule = RegExp(r'^ {0,3}(?:(?:-[ \t]*){3,}|(?:\*[ \t]*){3,}|(?:_[ \t]*){3,})$');
final _quote = RegExp(r'^ {0,3}> ?(.*)$');
final _bullet = RegExp(r'^( *)([-*+])(?:( +)(.*))?$');
final _ordered = RegExp(r'^( *)(\d{1,9})([.)])(?:( +)(.*))?$');
final _setext = RegExp(r'^ {0,3}(=+|-+)[ \t]*$');
final _tableDelim = RegExp(r'^ {0,3}\|?[ \t]*:?-+:?[ \t]*(?:\|[ \t]*:?-+:?[ \t]*)*\|?[ \t]*$');

int _indentOf(String line) {
  var i = 0;
  while (i < line.length && line[i] == ' ') {
    i++;
  }
  return i;
}

bool _blank(String line) => line.trim().isEmpty;

/// A list item's marker, wherever it is indented.
class _Item {
  _Item(this.indent, this.ordered, this.marker, this.number, this.contentIndent, this.content);
  final int indent;
  final bool ordered;

  /// `-`, `*`, `+`, or the ordered delimiter `.` / `)`.
  final String marker;
  final int number;
  final int contentIndent;
  final String content;
}

_Item? _itemOf(String line) {
  final b = _bullet.firstMatch(line);
  if (b != null) {
    // `***` and `- - -` are rules, not items.
    if (_rule.hasMatch(line)) return null;
    final indent = b.group(1)!.length;
    final spaces = b.group(3)?.length ?? 0;
    final pad = spaces == 0 || spaces > 4 ? 1 : spaces;
    final content = spaces > 4 ? '${' ' * (spaces - 1)}${b.group(4)}' : (b.group(4) ?? '');
    return _Item(indent, false, b.group(2)!, 1, indent + 1 + pad, content);
  }
  final o = _ordered.firstMatch(line);
  if (o != null) {
    final indent = o.group(1)!.length;
    final width = o.group(2)!.length + 1;
    final spaces = o.group(4)?.length ?? 0;
    final pad = spaces == 0 || spaces > 4 ? 1 : spaces;
    final content = spaces > 4 ? '${' ' * (spaces - 1)}${o.group(5)}' : (o.group(5) ?? '');
    return _Item(indent, true, o.group(3)!, int.parse(o.group(2)!), indent + width + pad, content);
  }
  return null;
}

class _BlockParser {
  _BlockParser(this.lines);

  final List<String> lines;
  var _i = 0;

  bool _isTableAt(int i) =>
      i + 1 < lines.length &&
      lines[i].contains('|') &&
      _tableDelim.hasMatch(lines[i + 1]) &&
      _cells(lines[i]).length == _cells(lines[i + 1]).length;

  /// Whether [line] starts a block that ends a paragraph or a lazy line.
  bool _interrupts(String line, {bool inParagraph = true}) {
    if (_fence.hasMatch(line) || _heading.hasMatch(line) || _rule.hasMatch(line) || _quote.hasMatch(line)) {
      return true;
    }
    final item = _itemOf(line);
    if (item != null && item.indent <= 3) {
      if (!inParagraph) return true;
      // CommonMark: an empty item, or an ordered one not starting at 1, does
      // not interrupt a paragraph.
      return item.content.trim().isNotEmpty && (!item.ordered || item.number == 1);
    }
    return false;
  }

  List<MdBlock> parse() {
    final out = <MdBlock>[];
    final para = <String>[];

    void flush() {
      if (para.isEmpty) return;
      out.add(MdParagraph(para.join('\n')));
      para.clear();
    }

    while (_i < lines.length) {
      final line = lines[_i];

      if (_blank(line)) {
        flush();
        _i++;
        continue;
      }

      if (para.isNotEmpty) {
        final s = _setext.firstMatch(line);
        if (s != null) {
          out.add(MdHeading(s.group(1)!.startsWith('=') ? 1 : 2, para.join('\n').trim()));
          para.clear();
          _i++;
          continue;
        }
      }

      if (para.isEmpty && _indentOf(line) >= 4) {
        out.add(_indentedCode());
        continue;
      }

      final fence = _fence.firstMatch(line);
      if (fence != null && !(fence.group(2)!.startsWith('`') && fence.group(3)!.contains('`'))) {
        flush();
        out.add(_fenced(fence));
        continue;
      }

      final heading = _heading.firstMatch(line);
      if (heading != null) {
        flush();
        out.add(MdHeading(heading.group(1)!.length, (heading.group(2) ?? '').trim()));
        _i++;
        continue;
      }

      if (_rule.hasMatch(line)) {
        flush();
        out.add(const MdRule());
        _i++;
        continue;
      }

      if (_quote.hasMatch(line)) {
        flush();
        out.add(_blockquote());
        continue;
      }

      final item = _itemOf(line);
      if (item != null && item.indent <= 3 && (para.isEmpty || _interrupts(line))) {
        flush();
        out.add(_list(item));
        continue;
      }

      if (_isTableAt(_i)) {
        flush();
        out.add(_table());
        continue;
      }

      para.add(line.trim());
      _i++;
    }
    flush();
    return out;
  }

  MdCodeBlock _indentedCode() {
    final code = <String>[];
    while (_i < lines.length && (_blank(lines[_i]) || _indentOf(lines[_i]) >= 4)) {
      code.add(lines[_i].length >= 4 ? lines[_i].substring(4) : '');
      _i++;
    }
    while (code.isNotEmpty && code.last.trim().isEmpty) {
      code.removeLast();
    }
    return MdCodeBlock(code.join('\n'));
  }

  MdCodeBlock _fenced(RegExpMatch open) {
    final indent = open.group(1)!.length;
    final fence = open.group(2)!;
    final language = open.group(3)!.trim().split(RegExp(r'\s+')).first;
    final close = RegExp('^ {0,3}${RegExp.escape(fence[0])}{${fence.length},}[ \\t]*\$');
    final code = <String>[];
    _i++;
    while (_i < lines.length && !close.hasMatch(lines[_i])) {
      var l = lines[_i];
      final strip = _indentOf(l) < indent ? _indentOf(l) : indent;
      l = l.substring(strip);
      code.add(l);
      _i++;
    }
    if (_i < lines.length) _i++; // the closing fence
    return MdCodeBlock(code.join('\n'), language: language);
  }

  MdQuote _blockquote() {
    final inner = <String>[];
    while (_i < lines.length) {
      final line = lines[_i];
      final m = _quote.firstMatch(line);
      if (m != null) {
        inner.add(m.group(1)!);
      } else if (!_blank(line) && inner.isNotEmpty && !_blank(inner.last) && !_interrupts(line)) {
        inner.add(line); // lazy continuation
      } else {
        break;
      }
      _i++;
    }
    return MdQuote(_BlockParser(inner).parse());
  }

  MdList _list(_Item first) {
    final items = <List<MdBlock>>[];
    _Item? item = first;
    while (item != null) {
      final current = item;
      final body = <String>[current.content];
      _i++;
      while (_i < lines.length) {
        final line = lines[_i];
        final indent = _indentOf(line);
        if (_blank(line)) {
          var j = _i;
          while (j < lines.length && _blank(lines[j])) {
            j++;
          }
          if (j < lines.length && _indentOf(lines[j]) >= current.contentIndent) {
            body.addAll(List.filled(j - _i, ''));
            _i = j;
            continue;
          }
          break;
        }
        if (indent >= current.contentIndent) {
          body.add(line.substring(current.contentIndent));
          _i++;
          continue;
        }
        final nested = _itemOf(line);
        if (nested != null && indent > current.indent) {
          // A sub-list indented less than the parent's text (two spaces under
          // "1. "): still the parent's, which is how it was meant.
          body.add(line.substring(indent));
          _i++;
          continue;
        }
        if (nested != null || _interrupts(line, inParagraph: false) || _isTableAt(_i)) break;
        // Lazy continuation of the item's paragraph — only when it still ends
        // in one.
        if (body.isEmpty || _blank(body.last)) break;
        body.add(line.trim());
        _i++;
      }
      items.add(_BlockParser(body).parse());

      // The next item of this same list, past any blank lines.
      var j = _i;
      while (j < lines.length && _blank(lines[j])) {
        j++;
      }
      final next = j < lines.length ? _itemOf(lines[j]) : null;
      if (next != null &&
          next.indent <= 3 &&
          next.ordered == first.ordered &&
          next.marker == first.marker) {
        _i = j;
        item = next;
      } else {
        item = null;
      }
    }
    return MdList(ordered: first.ordered, start: first.number, items: items);
  }

  MdTable _table() {
    final header = _cells(lines[_i]);
    final aligns = _cells(lines[_i + 1]).map((c) {
      final l = c.startsWith(':');
      final r = c.endsWith(':');
      return l && r
          ? MdAlign.center
          : r
              ? MdAlign.right
              : l
                  ? MdAlign.left
                  : MdAlign.none;
    }).toList();
    _i += 2;
    final rows = <List<String>>[];
    while (_i < lines.length && !_blank(lines[_i]) && !_interrupts(lines[_i], inParagraph: false)) {
      final cells = _cells(lines[_i]);
      rows.add([for (var c = 0; c < header.length; c++) c < cells.length ? cells[c] : '']);
      _i++;
    }
    return MdTable(header, rows, aligns);
  }
}

List<String> _cells(String line) {
  var s = line.trim();
  if (s.startsWith('|')) s = s.substring(1);
  if (s.endsWith('|') && !s.endsWith(r'\|')) s = s.substring(0, s.length - 1);
  final cells = <String>[];
  final cell = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (s[i] == r'\' && i + 1 < s.length && s[i + 1] == '|') {
      cell.write('|');
      i++;
    } else if (s[i] == '|') {
      cells.add(cell.toString().trim());
      cell.clear();
    } else {
      cell.write(s[i]);
    }
  }
  cells.add(cell.toString().trim());
  return cells;
}

// ── Inline ───────────────────────────────────────────────────────────────────

const _punctuation = r'''!"#$%&'()*+,-./:;<=>?@[\]^_`{|}~''';

final _autolink = RegExp(r'^<((?:https?|ftp):\/\/[^\s<>]+|mailto:[^\s<>]+|[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+)>');
final _br = RegExp(r'^<br\s*\/?>', caseSensitive: false);
final _iconToken = RegExp(r'^:lucide-([a-z0-9-]+):');
final _bareUrl = RegExp(r'^(?:https?:\/\/|www\.)[^\s<]+', caseSensitive: false);
final _entity = RegExp(r'&(?:#(\d{1,7})|#[xX]([0-9a-fA-F]{1,6})|([a-zA-Z][a-zA-Z0-9]{1,31}));');

const _namedEntities = {
  'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': '\u00A0', 'copy': '©', 'reg': '®',
  'trade': '™', 'hellip': '…', 'mdash': '—', 'ndash': '–', 'lsquo': '‘', 'rsquo': '’', 'ldquo': '“',
  'rdquo': '”', 'bull': '•', 'middot': '·', 'times': '×', 'deg': '°', 'euro': '€', 'pound': '£',
};

/// HTML entities as the browser would show them.
String decodeEntities(String s) => s.replaceAllMapped(_entity, (m) {
      if (m.group(1) != null) return String.fromCharCode(int.parse(m.group(1)!));
      if (m.group(2) != null) return String.fromCharCode(int.parse(m.group(2)!, radix: 16));
      return _namedEntities[m.group(3)] ?? m.group(0)!;
    });

bool _isSpace(String c) => c.trim().isEmpty;
bool _isWordChar(String c) => RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(c);

List<MdInline> parseInline(String source) => _InlineParser(source).parse();

class _InlineParser {
  _InlineParser(this.s);

  final String s;
  final out = <MdInline>[];
  final _buf = StringBuffer();

  void _flush() {
    if (_buf.isEmpty) return;
    final text = decodeEntities(_buf.toString());
    _buf.clear();
    if (out.isNotEmpty && out.last is MdText) {
      out[out.length - 1] = MdText((out.last as MdText).text + text);
    } else {
      out.add(MdText(text));
    }
  }

  void _emit(MdInline node) {
    _flush();
    out.add(node);
  }

  int _run(int i, String c) {
    var j = i;
    while (j < s.length && s[j] == c) {
      j++;
    }
    return j - i;
  }

  List<MdInline> parse() {
    var i = 0;
    while (i < s.length) {
      final c = s[i];
      final rest = s.substring(i);

      if (c == r'\' && i + 1 < s.length) {
        if (s[i + 1] == '\n') {
          _emit(const MdBreak());
          i += 2;
          continue;
        }
        if (_punctuation.contains(s[i + 1])) {
          // Escaped: never an entity, emphasis or link.
          _flush();
          final ch = s[i + 1];
          if (out.isNotEmpty && out.last is MdText) {
            out[out.length - 1] = MdText((out.last as MdText).text + ch);
          } else {
            out.add(MdText(ch));
          }
          i += 2;
          continue;
        }
      }

      if (c == '\n') {
        // `breaks: true`: every newline is a <br>. Trailing spaces before it
        // are not shown.
        final text = _buf.toString();
        _buf
          ..clear()
          ..write(text.trimRight());
        _emit(const MdBreak());
        i++;
        while (i < s.length && s[i] == ' ') {
          i++;
        }
        continue;
      }

      if (c == '`') {
        final n = _run(i, '`');
        var j = i + n;
        var close = -1;
        while (j < s.length) {
          if (s[j] == '`') {
            final m = _run(j, '`');
            if (m == n) {
              close = j;
              break;
            }
            j += m;
          } else {
            j++;
          }
        }
        if (close < 0) {
          _buf.write('`' * n);
          i += n;
          continue;
        }
        var code = s.substring(i + n, close).replaceAll('\n', ' ');
        if (code.length > 2 && code.startsWith(' ') && code.endsWith(' ') && code.trim().isNotEmpty) {
          code = code.substring(1, code.length - 1);
        }
        _emit(MdCode(code));
        i = close + n;
        continue;
      }

      if (c == '!' && i + 1 < s.length && s[i + 1] == '[') {
        final link = _link(i + 1);
        if (link != null) {
          _emit(MdImage(link.href, decodeEntities(link.label)));
          i = link.end;
          continue;
        }
      }

      if (c == '[') {
        final link = _link(i);
        if (link != null) {
          _emit(MdLink(link.href, parseInline(link.label)));
          i = link.end;
          continue;
        }
      }

      if (c == '<') {
        final auto = _autolink.firstMatch(rest);
        if (auto != null) {
          final target = auto.group(1)!;
          final href = target.contains('://') || target.startsWith('mailto:') ? target : 'mailto:$target';
          _emit(MdLink(href, [MdText(target)]));
          i += auto.group(0)!.length;
          continue;
        }
        final br = _br.firstMatch(rest);
        if (br != null) {
          _emit(const MdBreak());
          i += br.group(0)!.length;
          continue;
        }
      }

      if (c == ':') {
        final icon = _iconToken.firstMatch(rest);
        if (icon != null) {
          _emit(MdIcon(icon.group(1)!));
          i += icon.group(0)!.length;
          continue;
        }
      }

      if ((c == 'h' || c == 'H' || c == 'w' || c == 'W') && (i == 0 || RegExp(r'[\s*_~(]').hasMatch(s[i - 1]))) {
        final m = _bareUrl.firstMatch(rest);
        if (m != null) {
          final url = _trimUrl(m.group(0)!);
          if (url.contains('.') || url.contains('://')) {
            final href = url.toLowerCase().startsWith('www.') ? 'http://$url' : url;
            _emit(MdLink(href, [MdText(url)]));
            i += url.length;
            continue;
          }
        }
      }

      if (c == '*' || c == '_' || c == '~') {
        final end = _emphasis(i, c);
        if (end != null) {
          i = end;
          continue;
        }
        final n = _run(i, c);
        _buf.write(c * n);
        i += n;
        continue;
      }

      _buf.write(c);
      i++;
    }
    _flush();
    return out;
  }

  /// GFM's extended-autolink trimming: sentence punctuation and an unmatched
  /// closing parenthesis are not part of the address.
  String _trimUrl(String url) {
    var u = url;
    while (true) {
      final before = u;
      u = u.replaceFirst(RegExp(r'''[?!.,:*_~'"]+$'''), '');
      if (u.endsWith(')') && ')'.allMatches(u).length > '('.allMatches(u).length) {
        u = u.substring(0, u.length - 1);
      }
      final entity = RegExp(r'&[a-zA-Z0-9]+;$').firstMatch(u);
      if (entity != null) u = u.substring(0, entity.start);
      if (u == before) return u;
    }
  }

  /// `[label](href "title")` starting at the `[`.
  ({String label, String href, int end})? _link(int open) {
    var depth = 0;
    var j = open;
    var close = -1;
    while (j < s.length) {
      final ch = s[j];
      if (ch == r'\') {
        j += 2;
        continue;
      }
      if (ch == '`') {
        // Brackets inside a code span do not count.
        final n = _run(j, '`');
        final end = s.indexOf('`' * n, j + n);
        j = end < 0 ? j + n : end + n;
        continue;
      }
      if (ch == '[') depth++;
      if (ch == ']') {
        depth--;
        if (depth == 0) {
          close = j;
          break;
        }
      }
      j++;
    }
    if (close < 0 || close + 1 >= s.length || s[close + 1] != '(') return null;

    var k = close + 2;
    while (k < s.length && s[k] == ' ') {
      k++;
    }
    String href;
    if (k < s.length && s[k] == '<') {
      final end = s.indexOf('>', k);
      if (end < 0) return null;
      href = s.substring(k + 1, end);
      k = end + 1;
    } else {
      var parens = 0;
      final start = k;
      while (k < s.length) {
        final ch = s[k];
        if (ch == r'\' && k + 1 < s.length) {
          k += 2;
          continue;
        }
        if (_isSpace(ch)) break;
        if (ch == '(') parens++;
        if (ch == ')') {
          if (parens == 0) break;
          parens--;
        }
        k++;
      }
      href = s.substring(start, k);
    }
    while (k < s.length && _isSpace(s[k])) {
      k++;
    }
    if (k < s.length && (s[k] == '"' || s[k] == "'" || s[k] == '(')) {
      final closer = s[k] == '(' ? ')' : s[k];
      final end = s.indexOf(closer, k + 1);
      if (end < 0) return null;
      k = end + 1;
      while (k < s.length && _isSpace(s[k])) {
        k++;
      }
    }
    if (k >= s.length || s[k] != ')') return null;
    return (
      label: s.substring(open + 1, close),
      href: decodeEntities(href.replaceAllMapped(RegExp(r'\\([^\w\s])'), (m) => m.group(1)!)),
      end: k + 1,
    );
  }

  /// `*em*`, `**strong**`, `***both***`, `~~strike~~` from [i]; the index past
  /// the closing run, or null when this run opens nothing.
  int? _emphasis(int i, String c) {
    final n = _run(i, c);
    if (c == '~' ? n > 2 : n > 3) return null;
    final after = i + n < s.length ? s[i + n] : '';
    final before = i > 0 ? s[i - 1] : '';
    // Left-flanking: something other than a space follows.
    if (after.isEmpty || _isSpace(after)) return null;
    // `snake_case_words` are not emphasis.
    if (c == '_' && before.isNotEmpty && _isWordChar(before)) return null;

    var j = i + n;
    while (j < s.length) {
      final ch = s[j];
      if (ch == r'\') {
        j += 2;
        continue;
      }
      if (ch == '`') {
        final m = _run(j, '`');
        final end = s.indexOf('`' * m, j + m);
        j = end < 0 ? j + m : end + m;
        continue;
      }
      if (ch == c) {
        final m = _run(j, c);
        final prev = s[j - 1];
        final next = j + m < s.length ? s[j + m] : '';
        final rightFlanking = !_isSpace(prev);
        final okNext = c != '_' || next.isEmpty || !_isWordChar(next);
        if (m == n && rightFlanking && okNext && j > i + n) {
          final inner = parseInline(s.substring(i + n, j));
          final MdInline node = switch ((c, n)) {
            ('~', _) => MdStyled(MdStyle.strike, inner),
            (_, 1) => MdStyled(MdStyle.em, inner),
            (_, 2) => MdStyled(MdStyle.strong, inner),
            _ => MdStyled(MdStyle.strong, [MdStyled(MdStyle.em, inner)]),
          };
          _emit(node);
          return j + m;
        }
        j += m;
        continue;
      }
      j++;
    }
    return null;
  }
}
