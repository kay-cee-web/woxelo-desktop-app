import 'dart:convert';
import 'dart:typed_data';

import '../legal_builder/legal_builder_api.dart' show stripStyleTags;
import 'website_builder_api.dart';
import 'website_page_html.dart';

/// page.jsx's "Download ZIP": the site as
///
///     index.html, about.html …
///     css/<page>.css, js/<page>.js   for the pages that have them
///
/// with the nav links pointed at those files.

/// slugifyPageName.
String zipPageBase(String name) {
  final lower = name.toLowerCase().trim();
  if (const {'index', 'home', '', '/'}.contains(lower)) return 'index';
  final slug = lower.replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'page' : slug;
}

/// buildZipLinkMap: every shape the builder writes a page's link in.
Map<String, String> _linkMap(List<(WebsitePage, String)> pages) {
  final map = <String, String>{};
  void add(String token, String file) {
    final t = token.toLowerCase().trim().replaceAll(RegExp(r'/+$'), '');
    if (t.isEmpty) {
      map['/'] = map[''] = file;
      return;
    }
    final bare = t.replaceAll(RegExp('^/+'), '').replaceFirst(RegExp(r'\.html?$'), '');
    if (bare.isEmpty) return;
    map[bare] = map['/$bare'] = map['$bare.html'] = map['/$bare.html'] = file;
  }

  for (final (page, base) in pages) {
    final name = page.pagename.toLowerCase().trim();
    final file = '$base.html';
    if (name == 'index' || name == 'home' || name.isEmpty) {
      add('', file);
      add('index', file);
      add('home', file);
    }
    if (name.isNotEmpty) add(name, file);
    add(base, file);
  }
  return map;
}

/// rewriteInternalLinks.
String _rewriteLinks(String html, Map<String, String> map) =>
    html.replaceAllMapped(RegExp('(href\\s*=\\s*["\'])([^"\']+)(["\'])', caseSensitive: false), (m) {
      var key = m[2]!.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
      if (key.isEmpty) key = '/';
      final file = map[key];
      return file == null ? m[0]! : '${m[1]}$file${m[3]}';
    });

/// buildZipPageHTML.
String _pageHtml(WebsitePage page, String base, Map<String, String> map) {
  // Styles out first: the rewrite should only ever see markup.
  final raw = _rewriteLinks(stripStyleTags(page.htmlcode.trim()), map);
  final css = page.pageCss.trim().isEmpty ? '' : '<link rel="stylesheet" href="css/$base.css">';
  final js = page.pageJs.trim().isEmpty ? '' : '<script src="js/$base.js"></script>';
  if (isStandaloneHtml(raw)) {
    var html = raw;
    if (css.isNotEmpty) html = html.contains('</head>') ? html.replaceFirst('</head>', '  $css\n</head>') : '$css\n$html';
    if (js.isNotEmpty) html = html.contains('</body>') ? html.replaceFirst('</body>', '  $js\n</body>') : '$html\n$js';
    return html;
  }
  return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet" crossorigin="anonymous">
  <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.0.0-beta3/css/all.min.css" rel="stylesheet">
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css">
  $css
</head>
<body>
$raw
  <script src="https://code.jquery.com/jquery-3.7.1.min.js" crossorigin="anonymous"></script>
  <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js" crossorigin="anonymous"></script>
  $js
</body>
</html>''';
}

/// The files of the ZIP, by path.
Map<String, String> websiteZipFiles(List<WebsitePage> pages) {
  final used = <String>{};
  final named = <(WebsitePage, String)>[];
  for (final page in pages) {
    final base = zipPageBase(page.pagename);
    var name = base;
    for (var i = 2; !used.add(name); i++) {
      name = '$base-$i';
    }
    named.add((page, name));
  }
  final map = _linkMap(named);
  return {
    for (final (page, base) in named) ...{
      '$base.html': _pageHtml(page, base, map),
      if (page.pageCss.trim().isNotEmpty) 'css/$base.css': page.pageCss.trim(),
      if (page.pageJs.trim().isNotEmpty) 'js/$base.js': page.pageJs.trim(),
    },
  };
}

// ── The archive ─────────────────────────────────────────────────────────────

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = c.isOdd ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

/// A ZIP with every file stored as it is (no compression).
Uint8List buildStoredZip(Map<String, String> files, {DateTime? at}) {
  final t = at ?? DateTime.now();
  final time = (t.hour << 11) | (t.minute << 5) | (t.second ~/ 2);
  final date = ((t.year - 1980) << 9) | (t.month << 5) | t.day;
  final out = BytesBuilder();
  final directory = BytesBuilder();
  List<int> u16(int v) => [v & 0xFF, (v >> 8) & 0xFF];
  List<int> u32(int v) => [...u16(v), ...u16(v >> 16)];

  for (final MapEntry(key: path, value: text) in files.entries) {
    final name = utf8.encode(path);
    final data = utf8.encode(text);
    final offset = out.length;
    // Version 2.0, UTF-8 names (bit 11), stored.
    final common = [
      ...u16(20), ...u16(0x0800), ...u16(0), ...u16(time), ...u16(date), //
      ...u32(crc32(data)), ...u32(data.length), ...u32(data.length), ...u16(name.length), ...u16(0),
    ];
    out
      ..add([0x50, 0x4B, 3, 4, ...common, ...name])
      ..add(data);
    directory.add([
      0x50, 0x4B, 1, 2, ...u16(20), ...common, //
      ...u16(0), ...u16(0), ...u16(0), ...u32(0), ...u32(offset), ...name,
    ]);
  }
  final start = out.length;
  final size = directory.length;
  out
    ..add(directory.takeBytes())
    ..add([
      0x50, 0x4B, 5, 6, ...u16(0), ...u16(0), //
      ...u16(files.length), ...u16(files.length), ...u32(size), ...u32(start), ...u16(0),
    ]);
  return out.takeBytes();
}
