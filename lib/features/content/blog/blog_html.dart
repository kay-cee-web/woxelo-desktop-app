/// HTML helpers for blog descriptions.
///
/// The web stores the description as Tiptap HTML. The desktop has no rich-text
/// editor, so the form edits a Markdown-style rendering of that HTML
/// ([htmlToMarkdown]) and turns it back into the same tag set on save
/// ([markdownToHtml]): paragraphs, line breaks, h1–h3, bold, italic,
/// underline, strike, inline code, code blocks, bullet/ordered lists, quotes,
/// links and images.
library;

String _decode(String s) => s
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&');

String _escape(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// stripHtml() in blog-post-management/page.jsx: tags out, whitespace
/// collapsed, cut to [maxLength] with an ellipsis.
String stripHtml(String? html, [int maxLength = 160]) {
  if (html == null || html.isEmpty) return '';
  final text = html
      .replaceAll(RegExp(r'</(p|div|h[1-6]|li|br)>', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return text.length > maxLength ? '${text.substring(0, maxLength).trimRight()}…' : text;
}

/// handleAIInsert(): `<p>${text.replace(/\n\n/g,'</p><p>').replace(/\n/g,'<br/>')}</p>`.
String aiTextToHtml(String text) => '<p>${text.replaceAll('\n\n', '</p><p>').replaceAll('\n', '<br/>')}</p>';

// ── HTML → Markdown ──────────────────────────────────────────────────────────

String _inlineToMd(String html) {
  var s = html;
  s = s.replaceAllMapped(RegExp(r'<img[^>]*src="([^"]*)"[^>]*?(?:alt="([^"]*)")?[^>]*>', caseSensitive: false),
      (m) => '![${m[2] ?? ''}](${m[1]})');
  s = s.replaceAllMapped(RegExp(r'<a[^>]*href="([^"]*)"[^>]*>(.*?)</a>', caseSensitive: false, dotAll: true),
      (m) => '[${m[2]}](${m[1]})');
  s = s.replaceAllMapped(RegExp(r'<(strong|b)(\s[^>]*)?>(.*?)</\1>', caseSensitive: false, dotAll: true), (m) => '**${m[3]}**');
  s = s.replaceAllMapped(RegExp(r'<(em|i)(\s[^>]*)?>(.*?)</\1>', caseSensitive: false, dotAll: true), (m) => '*${m[3]}*');
  s = s.replaceAllMapped(RegExp(r'<u(\s[^>]*)?>(.*?)</u>', caseSensitive: false, dotAll: true), (m) => '__${m[2]}__');
  s = s.replaceAllMapped(RegExp(r'<(s|strike|del)(\s[^>]*)?>(.*?)</\1>', caseSensitive: false, dotAll: true), (m) => '~~${m[3]}~~');
  s = s.replaceAllMapped(RegExp(r'<code(\s[^>]*)?>(.*?)</code>', caseSensitive: false, dotAll: true), (m) => '`${m[2]}`');
  s = s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  s = s.replaceAll(RegExp(r'</?p[^>]*>', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'<[^>]*>'), '');
  return _decode(s);
}

String htmlToMarkdown(String? html) {
  if (html == null || html.trim().isEmpty) return '';
  // Plain text that never went through the editor.
  if (!RegExp(r'<[a-zA-Z/][^>]*>').hasMatch(html)) return _decode(html).trim();

  var s = html.replaceAll(RegExp(r'\r\n?'), '\n');
  final blocks = <String>[];
  String hold(String md) {
    blocks.add(md);
    return '\n\n\u0000${blocks.length - 1}\u0000\n\n';
  }

  s = s.replaceAllMapped(RegExp(r'<pre[^>]*>\s*<code[^>]*>(.*?)</code>\s*</pre>', caseSensitive: false, dotAll: true),
      (m) => hold('```\n${_decode(m[1]!.replaceAll(RegExp(r'<[^>]*>'), '')).trimRight()}\n```'));
  s = s.replaceAllMapped(RegExp(r'<h([1-6])[^>]*>(.*?)</h\1>', caseSensitive: false, dotAll: true), (m) {
    final level = int.parse(m[1]!).clamp(1, 3);
    return hold('${'#' * level} ${_inlineToMd(m[2]!).replaceAll('\n', ' ').trim()}');
  });
  String items(String inner, bool ordered) {
    final out = <String>[];
    for (final (i, m) in RegExp(r'<li[^>]*>(.*?)</li>', caseSensitive: false, dotAll: true).allMatches(inner).indexed) {
      final text = _inlineToMd(m[1]!.replaceAll(RegExp(r'</p>\s*<p[^>]*>', caseSensitive: false), '\n')).trim();
      out.add('${ordered ? '${i + 1}.' : '-'} ${text.replaceAll('\n', ' ')}');
    }
    return out.join('\n');
  }

  s = s.replaceAllMapped(RegExp(r'<ul[^>]*>(.*?)</ul>', caseSensitive: false, dotAll: true), (m) => hold(items(m[1]!, false)));
  s = s.replaceAllMapped(RegExp(r'<ol[^>]*>(.*?)</ol>', caseSensitive: false, dotAll: true), (m) => hold(items(m[1]!, true)));
  s = s.replaceAllMapped(RegExp(r'<blockquote[^>]*>(.*?)</blockquote>', caseSensitive: false, dotAll: true), (m) {
    final inner = _inlineToMd(m[1]!.replaceAll(RegExp(r'</p>\s*<p[^>]*>', caseSensitive: false), '\n')).trim();
    return hold(inner.split('\n').map((l) => '> $l').join('\n'));
  });
  s = s.replaceAllMapped(RegExp(r'<p[^>]*>(.*?)</p>', caseSensitive: false, dotAll: true), (m) => '\n\n${_inlineToMd(m[1]!)}\n\n');
  s = s.replaceAll(RegExp(r'</?div[^>]*>', caseSensitive: false), '\n\n');
  s = _inlineToMd(s);
  s = s.replaceAllMapped(RegExp('\u0000(\\d+)\u0000'), (m) => blocks[int.parse(m[1]!)]);
  return s.replaceAll(RegExp(r'[ \t]+\n'), '\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

// ── Markdown → HTML ──────────────────────────────────────────────────────────

String _inlineToHtml(String text) {
  final codes = <String>[];
  var s = text.replaceAllMapped(RegExp(r'`([^`]+)`'), (m) {
    codes.add('<code>${_escape(m[1]!)}</code>');
    return '\u0001${codes.length - 1}\u0001';
  });
  s = _escape(s);
  s = s.replaceAllMapped(RegExp(r'!\[([^\]]*)\]\(([^)\s]+)\)'), (m) => '<img src="${m[2]}" alt="${m[1]}">');
  s = s.replaceAllMapped(RegExp(r'\[([^\]]+)\]\(([^)\s]+)\)'), (m) => '<a href="${m[2]}">${m[1]}</a>');
  s = s.replaceAllMapped(RegExp(r'\*\*(.+?)\*\*'), (m) => '<strong>${m[1]}</strong>');
  s = s.replaceAllMapped(RegExp(r'__(.+?)__'), (m) => '<u>${m[1]}</u>');
  s = s.replaceAllMapped(RegExp(r'~~(.+?)~~'), (m) => '<s>${m[1]}</s>');
  s = s.replaceAllMapped(RegExp(r'(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])'), (m) => '<em>${m[1]}</em>');
  return s.replaceAllMapped(RegExp('\u0001(\\d+)\u0001'), (m) => codes[int.parse(m[1]!)]);
}

final _heading = RegExp(r'^(#{1,3})\s+(.*)$');
final _bullet = RegExp(r'^\s*[-*•]\s+(.*)$');
final _ordered = RegExp(r'^\s*\d+[.)]\s+(.*)$');
final _quote = RegExp(r'^>\s?(.*)$');

String markdownToHtml(String text) {
  final lines = text.replaceAll(RegExp(r'\r\n?'), '\n').split('\n');
  final out = StringBuffer();
  final para = <String>[];

  void flush() {
    if (para.isEmpty) return;
    out.write('<p>${para.map(_inlineToHtml).join('<br>')}</p>');
    para.clear();
  }

  var i = 0;
  while (i < lines.length) {
    final line = lines[i];
    if (line.trimLeft().startsWith('```')) {
      flush();
      final code = <String>[];
      i++;
      while (i < lines.length && !lines[i].trimLeft().startsWith('```')) {
        code.add(lines[i]);
        i++;
      }
      i++;
      out.write('<pre><code>${_escape(code.join('\n'))}</code></pre>');
      continue;
    }
    final h = _heading.firstMatch(line);
    if (h != null) {
      flush();
      final n = h[1]!.length;
      out.write('<h$n>${_inlineToHtml(h[2]!.trim())}</h$n>');
      i++;
      continue;
    }
    if (_bullet.hasMatch(line) || _ordered.hasMatch(line)) {
      flush();
      final ordered = _ordered.hasMatch(line) && !_bullet.hasMatch(line);
      final re = ordered ? _ordered : _bullet;
      out.write(ordered ? '<ol>' : '<ul>');
      while (i < lines.length && re.hasMatch(lines[i])) {
        out.write('<li><p>${_inlineToHtml(re.firstMatch(lines[i])![1]!.trim())}</p></li>');
        i++;
      }
      out.write(ordered ? '</ol>' : '</ul>');
      continue;
    }
    if (_quote.hasMatch(line)) {
      flush();
      final quoted = <String>[];
      while (i < lines.length && _quote.hasMatch(lines[i])) {
        quoted.add(_quote.firstMatch(lines[i])![1]!);
        i++;
      }
      out.write('<blockquote><p>${quoted.map(_inlineToHtml).join('<br>')}</p></blockquote>');
      continue;
    }
    if (line.trim().isEmpty) {
      flush();
    } else {
      para.add(line);
    }
    i++;
  }
  flush();
  return out.toString();
}

int wordCount(String text) => text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
