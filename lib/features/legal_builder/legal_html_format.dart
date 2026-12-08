/// The code view's indentation. The web runs js-beautify's `html_beautify`
/// (2 spaces); this is a small stand-in: one block element per line, inline
/// elements and text kept together, scripts, styles and `pre` left alone.
library;

final _token = RegExp(
  r'<!--[\s\S]*?-->|<(script|style|pre|textarea)\b[^>]*>[\s\S]*?</\1\s*>|<[^>]+>|[^<]+|<',
  caseSensitive: false,
);
final _name = RegExp(r'^</?\s*([a-zA-Z][\w-]*)');

const _inline = {
  'a', 'abbr', 'b', 'bdi', 'br', 'button', 'cite', 'code', 'em', 'i', 'img', 'kbd', 'label', 'mark', 'q', 's', //
  'small', 'span', 'strong', 'sub', 'sup', 'time', 'u', 'title',
};
const _void = {'area', 'base', 'col', 'embed', 'hr', 'input', 'link', 'meta', 'param', 'source', 'track', 'wbr'};

String formatLegalHtml(String html) {
  final out = <String>[];
  final line = StringBuffer();
  var depth = 0;

  /// The block whose opening tag starts the current line, if any.
  String? opener;

  void flush() {
    final text = line.toString().trim();
    if (text.isNotEmpty) out.add('${'  ' * (opener == null ? depth : depth - 1)}$text');
    line.clear();
    opener = null;
  }

  for (final m in _token.allMatches(html)) {
    final t = m[0]!;
    if (m[1] != null || t.startsWith('<!')) {
      flush();
      out.add('${'  ' * depth}${t.trim()}');
      continue;
    }
    final name = _name.firstMatch(t)?[1]?.toLowerCase();
    if (name == null || _inline.contains(name)) {
      line.write(name == null ? t.replaceAll(RegExp(r'\s+'), ' ') : t);
    } else if (_void.contains(name) || t.endsWith('/>')) {
      flush();
      out.add('${'  ' * depth}$t');
    } else if (t.startsWith('</')) {
      if (opener == name) {
        // Nothing but text inside: `<p>…</p>` stays on one line.
        line.write(t);
        flush();
        depth--;
      } else {
        flush();
        if (depth > 0) depth--;
        out.add('${'  ' * depth}$t');
      }
    } else {
      flush();
      depth++;
      opener = name;
      line.write(t);
    }
  }
  flush();
  return out.join('\n');
}
