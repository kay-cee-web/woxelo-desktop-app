import 'dart:convert';

import '../../core/config/app_config.dart';
import '../legal_builder/legal_builder_api.dart' show stripStyleTags;
import 'website_css_framework.dart';

/// The documents the website builder draws, ported from
///
///   website-view/websitePageHTML.js   buildWebsitePageHTML (AI-built sites)
///   renderAIPageHTML.jsx              the template-site renderer
///   components/pagePreview.jsx        a page that isn't on the site yet
///   page.jsx                          buildWeviyScript, the link rules
///   builder-preview/previewNavigation.js
///
/// Everything put in here that isn't the page's own carries `data-source`,
/// which is what the save takes back out (serializeEditedPage.js's
/// INJECTED_SELECTOR). The web leaves the tag off its body scripts, so each
/// save there writes them into the page; here they never are.

/// The browser's copy of a page's shell assets lives on the web app.
const _app = AppConfig.webAppUrl;

const _tailwindCdn = {
  3: 'https://cdn.tailwindcss.com',
  4: 'https://cdn.jsdelivr.net/npm/@tailwindcss/browser@4',
};

/// isStandaloneHTML: the page is already a whole document.
bool isStandaloneHtml(String html) {
  final start = html.trimLeft();
  return start.startsWith('<!DOCTYPE') || start.startsWith('<!doctype') || start.startsWith('<html');
}

/// stripThemeScript.js: theme.js cloned the navbar, so pages saved with it
/// showed two headers.
String stripThemeScript(String html) => html.replaceAll(
      RegExp(
        '<script\\b[^>]*\\bsrc\\s*=\\s*["\'][^"\']*/cdn/js/theme\\.js[^"\']*["\'][^>]*>\\s*</script\\s*>',
        caseSensitive: false,
      ),
      '',
    );

// ── The three reset styles ──────────────────────────────────────────────────

const _scrollFix = '<style data-source="preview-scroll-fix">html{overflow-x:hidden !important;overflow-y:auto !important;}'
    'body{overflow:visible !important;}.woxelo-general-container{overflow:visible !important;}</style>';
const _animationReset =
    '<style data-source="preview-animation-reset">.animate-on-scroll{opacity:unset !important;}</style>';
const _textFillReset =
    '<style data-source="text-fill-reset">*,*::before,*::after{-webkit-text-fill-color:unset !important;}</style>';

/// Before the LAST `</body>`: a page is sometimes a document inside another.
String _beforeBodyEnd(String html, String markup) {
  final close = html.lastIndexOf('</body>');
  return close == -1 ? '$html$markup' : html.substring(0, close) + markup + html.substring(close);
}

/// withPreviewScrollFix, withPreviewAnimationReset, withTextFillReset: in that
/// order, so the text-fill rule is the last style in the document.
String _withResets(String html) => _beforeBodyEnd(html, '$_scrollFix$_animationReset$_textFillReset');

// ── websitePageHTML.js ──────────────────────────────────────────────────────

/// buildWebsitePageHTML: one page as a complete document, with the stylesheets
/// and scripts its markup was written against.
String buildWebsitePageHtml({required String htmlcode, String pageCss = '', String pageJs = ''}) {
  final css = pageCss.trim();
  final js = pageJs.trim();
  // Read from the raw page: a framework that came inline is what the strip removes.
  final detected = detectCssFramework(html: htmlcode, css: pageCss);

  // Written against a framework it already carries (a cloned site): nothing to
  // supply, and its own <style> blocks are its layout.
  final selfContained = detected.frameworks.isNotEmpty && detected.inject.isEmpty;
  var html = stripThemeScript(selfContained ? htmlcode : stripStyleTags(htmlcode));

  // One framework or none, never both.
  final skipBootstrap = detected.primary == tailwindFramework || detected.bootstrapPresent;
  final tailwindTag = detected.inject.contains(tailwindFramework)
      ? '<script data-source="shell" src="${_tailwindCdn[detected.tailwindVersion ?? 3]}"></script>'
      : '';
  String names(List<String> list) => list.isEmpty ? 'none' : list.join(' ');
  final meta = '<meta name="weviy-framework" content="${detected.primary ?? 'none'}" '
      'data-authored="${names(detected.frameworks)}" data-inject="${names(detected.inject)}" '
      'data-confidence="${detected.confidence}" data-bootstrap="${detected.bootstrapWeight}" '
      'data-tailwind="${detected.tailwindWeight}" />';

  // page_css goes in the head, out of reach of the save, which reads the body.
  final cssBlock = css.isEmpty ? '' : '<style data-source="page_css">$css</style>';
  var cssInjected = false;
  if (css.isNotEmpty && html.contains('</head>')) {
    html = html.replaceFirst('</head>', '$cssBlock</head>');
    cssInjected = true;
  }
  if (js.isNotEmpty) {
    final script = '<script data-source="page_js">$js</script>';
    html = html.contains('</body>') ? html.replaceFirst('</body>', '$script</body>') : '$html$script';
  }

  if (!isStandaloneHtml(html)) {
    final hasOwnHead = RegExp(r'<head[\s>]', caseSensitive: false).hasMatch(html);
    final theme = selfContained
        ? ''
        : '''
  <link rel="stylesheet" href="$_app/website-editor/assets/cdn/css/style.css">
  <link rel="stylesheet" href="$_app/website-editor/assets/fonts/unicons/unicons.css">
  <link rel="stylesheet" href="$_app/website-editor/assets/custom/cust-Woxlo-style.css">
  <link rel="stylesheet" href="$_app/website-editor/assets/custom/colors.css">
  <link rel="stylesheet" href="$_app/website-editor/assets/custom/vc-styles.css">''';
    final assets = hasOwnHead
        ? ''
        : '''
  ${skipBootstrap ? '' : '<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet" crossorigin="anonymous">'}
  <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/4.7.0/css/font-awesome.min.css" rel="stylesheet">
  <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.0.0-beta3/css/all.min.css" rel="stylesheet">
$theme
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css">
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/@splidejs/splide@4.1.4/dist/css/splide.min.css">
  <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/4.7.0/css/font-awesome.min.css" rel="stylesheet">
  <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.0.0-beta3/css/all.min.css" rel="stylesheet">
  <link href="https://cdnjs.cloudflare.com/ajax/libs/prism/1.24.1/themes/prism-tomorrow.min.css" rel="stylesheet">
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/@simonwep/pickr/dist/themes/monolith.min.css"/>
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/swiper@11/swiper-bundle.min.css" />
  ${skipBootstrap ? '' : '<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.0/dist/js/bootstrap.bundle.min.js" crossorigin="anonymous"></script>'}
  <script src="https://code.jquery.com/jquery-3.7.1.min.js" crossorigin="anonymous"></script>''';
    html = '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  $meta
  $tailwindTag
$assets
  ${cssInjected ? '' : cssBlock}
</head>
<body>
$html

  <script data-source="shell" src="https://api.woxelo.com/assets/cdn/js/plugins.js"></script>
</body>
</html>''';
  } else if (html.contains('</head>')) {
    html = html.replaceFirst('</head>', '$meta$tailwindTag</head>');
  }
  return _withResets(html);
}

// ── renderAIPageHTML.jsx ────────────────────────────────────────────────────

/// The class the template renderer gives a section that has none. The save
/// takes it off again by the marker beside it.
const templateSectionClass = 'kayceeSiteBuilder-addedSite-wrapper weviy-template-1 AiSection';

const _googleFonts =
    'https://fonts.googleapis.com/css2?family=Roboto:wght@300;400;500;700&family=Open+Sans:wght@300;400;600;700&family=Lato:wght@300;400;700&family=Montserrat:wght@300;400;500;700&family=Raleway:wght@300;400;500;700&family=Poppins:wght@300;400;500;700&family=Nunito:wght@300;400;600;700&family=Source+Sans+Pro:wght@300;400;600;700&family=Playfair+Display:wght@400;500;700&family=Merriweather:wght@300;400;700&family=Oswald:wght@300;400;500;700&family=Ubuntu:wght@300;400;500;700&family=Rubik:wght@300;400;500;700&family=Quicksand:wght@300;400;500;700&family=Work+Sans:wght@300;400;500;700&family=Dancing+Script:wght@400;500;700&family=Pacifico&family=Caveat:wght@400;500;700&family=Comfortaa:wght@300;400;500;700&family=Great+Vibes&family=Satisfy&family=Lobster&family=Amatic+SC:wght@400;700&family=Shadows+Into+Light&family=Cookie&family=Allura&family=Kaushan+Script&family=Parisienne&family=Sacramento&family=Yellowtail&family=Bad+Script&family=Tangerine:wght@400;700&family=Alex+Brush&family=Just+Another+Hand&family=Patrick+Hand&family=Chewy&family=Fredoka:wght@300;400;500;700&family=Indie+Flower&family=Gloria+Hallelujah&family=Bangers&family=Rock+Salt&family=Baloo+2:wght@400;500;700&family=Permanent+Marker&family=Cedarville+Cursive&family=Architects+Daughter&family=Reenie+Beanie&family=Covered+By+Your+Grace&family=Finger+Paint&family=Courgette&family=Macondo&family=Sniglet&family=Bubblegum+Sans&family=Gochi+Hand&family=Gamja+Flower&family=Zeyada&family=Love+Ya+Like+A+Sister&display=swap';

/// renderAIPageHTML: a page of a template-based site. The web also builds a
/// header and a footer here and never puts them in the document, so neither
/// is ported.
String renderTemplatePageHtml({required String htmlcode, String pageCss = '', String pageJs = '', String name = ''}) {
  final title = const HtmlEscape().convert(name.isEmpty ? 'Weviy' : name);
  final jsEmbedded = htmlcode.contains('data-source="page_js"');
  final head = '''
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>$title</title>
    <link rel="icon" href="https://api.woxelo.com/assets/images/favicon.png" type="image/x-icon">
    <link rel="stylesheet" href="$_googleFonts">
    <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet" integrity="sha384-QWTKZyjpPEjISv5WaRU9OFeRpok6YctnYmDr5pNlyT2bRjXh0JMhjY6hW+ALEwIH" crossorigin="anonymous">
    <link rel="stylesheet" href="$_app/website-editor/assets/cdn/css/style.css">
    <link rel="stylesheet" href="$_app/website-editor/assets/fonts/unicons/unicons.css">
    <link rel="stylesheet" href="$_app/website-editor/assets/custom/colors.css">
    <link rel="stylesheet" href="$_app/website-editor/assets/custom/vc-styles.css">
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css">
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/@splidejs/splide@4.1.4/dist/css/splide.min.css">
    <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/4.7.0/css/font-awesome.min.css" rel="stylesheet">
    <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.0.0-beta3/css/all.min.css" rel="stylesheet">
    <link href="https://cdnjs.cloudflare.com/ajax/libs/prism/1.24.1/themes/prism-tomorrow.min.css" rel="stylesheet">
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/@simonwep/pickr/dist/themes/monolith.min.css"/>
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/swiper@11/swiper-bundle.min.css" />
    <style data-source="shell">
      :root { --primary: #4f46e5; --secondary: #1f2937; }
      body { font-family: system-ui, sans-serif; }
      .textImage::before {
        content: "■" !important; font-size: 24px !important; color: var(--bs-primary) !important;
        margin-right: 5px !important; margin-bottom: 5px !important;
        display: inline-block !important; vertical-align: middle !important;
      }
      .textImage { text-transform: uppercase !important; }
      img[onload^="SVGInject("] { visibility: hidden; }
    </style>
    ${pageCss.trim().isEmpty ? '' : '<style data-source="page_css">\n$pageCss\n</style>'}
''';
  final scripts = '''
    <script data-source="shell" src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js" integrity="sha384-YvpcrYf0tY3lHB60NNkmXc5s9fDVZLESaAA55NDzOxhy9GkcIdslK1eN7N6jIeHz" crossorigin="anonymous"></script>
    <script data-source="shell" src="https://api.woxelo.com/assets/cdn/js/plugins.js"></script>
    <script data-source="shell" type="module" src="https://cdn.jsdelivr.net/npm/ionicons@7.2.2/dist/ionicons/ionicons.esm.js"></script>
    <script data-source="shell" nomodule src="https://cdn.jsdelivr.net/npm/ionicons@7.2.2/dist/ionicons/ionicons.js"></script>
    <script data-source="shell" src="https://kit.fontawesome.com/2e63fec99b.js" crossorigin="anonymous"></script>
    <script data-source="shell" src="https://api.woxelo.com/assets/chatBot-ai/page-builder.js"></script>
    ${jsEmbedded || pageJs.trim().isEmpty ? '' : '<script data-source="page_js">\n$pageJs\n</script>'}
''';

  // A second class attribute is ignored by the parser, so the web's version
  // only ever reaches sections that have none.
  final content = stripStyleTags(htmlcode.trim()).replaceAllMapped(
    RegExp(r'<section(?=[\s>])[^>]*', caseSensitive: false),
    (m) => RegExp(r'\sclass\s*=', caseSensitive: false).hasMatch(m[0]!)
        ? m[0]!
        : '${m[0]} class="$templateSectionClass" data-woxelo-class="1"',
  );

  if (!content.contains('<!DOCTYPE html>') && !content.contains('<html')) {
    return _withResets('''<!DOCTYPE html>
<html lang="en">
<head>
$head
</head>
<body class=" min-vh-100">
${content.isNotEmpty ? content : '<div data-source="shell" class="p-10 text-center text-gray-600">No content generated yet.</div>'}
$scripts
</body>
</html>''');
  }
  var html = content.contains('</head>')
      ? content.replaceFirst('</head>', '$head</head>')
      : content.replaceFirst('<body', '$head</head><body');
  html = html.contains('</body>') ? html.replaceFirst('</body>', '$scripts</body>') : '$html$scripts';
  return _withResets(html);
}

// ── What the preview adds ───────────────────────────────────────────────────

/// Right inside the head, so it runs and applies before the page's own.
String injectHead(String html, String markup) {
  for (final tag in [r'<head(\s[^>]*)?>', r'<html(\s[^>]*)?>', r'<!doctype[^>]*>']) {
    final m = RegExp(tag, caseSensitive: false).firstMatch(html);
    if (m != null) return html.substring(0, m.end) + markup + html.substring(m.end);
  }
  return '$markup$html';
}

/// pagePreview.jsx STORAGE_SHIM: a document loaded from a string has no
/// storage, and merely reading localStorage there throws and takes the page's
/// whole script down. The web's iframe has its parent's origin, so it works.
const storageShim = r'''<script data-source="storage-shim">(function(){
  try {
    var mem = function () {
      var store = {};
      return {
        getItem: function (k) { return Object.prototype.hasOwnProperty.call(store, k) ? store[k] : null; },
        setItem: function (k, v) { store[k] = String(v); },
        removeItem: function (k) { delete store[k]; },
        clear: function () { store = {}; },
        key: function (i) { return Object.keys(store)[i] || null; },
        get length() { return Object.keys(store).length; }
      };
    };
    ["localStorage", "sessionStorage"].forEach(function (name) {
      try { void window[name].length; } catch (e) {
        try { Object.defineProperty(window, name, { value: mem(), configurable: true }); } catch (e2) {}
      }
    });
  } catch (e) {}
})();</script>''';

/// buildWeviyScript: what the hosted site's scripts read as `window.weviyWebsite`.
String websiteIdentityScript(String slug) => slug.isEmpty
    ? ''
    : '''<script data-source="weviy-website">
(function () {
  var slug = ${jsonEncode(slug).replaceAll('<', r'\u003c')};
  fetch('https://api.woxelo.com/api/woxelo-userend/websites/which-website', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
    body: JSON.stringify({ slug: slug }),
  })
  .then(function(r) { return r.json(); })
  .then(function(data) { window.weviyWebsite = data; })
  .catch(function(err) { console.error('[weviy] Error:', err); });
})();
</script>''';

/// The document the builder's preview loads. A string has no address, so a
/// `<base>` stands in for the one the web's iframe inherits. [revision] names
/// this load: the page tells it back, so a save can never read the wrong one.
String websitePreviewDocument({
  required String htmlcode,
  required int revision,
  String pageCss = '',
  String pageJs = '',
  String name = '',
  String slug = '',
  bool isTemplate = false,
}) {
  final html = isTemplate
      ? renderTemplatePageHtml(htmlcode: htmlcode, pageCss: pageCss, pageJs: pageJs, name: name)
      : buildWebsitePageHtml(htmlcode: htmlcode, pageCss: pageCss, pageJs: pageJs);
  final hasBase = RegExp(r'<base\s[^>]*href', caseSensitive: false).hasMatch(html);
  return _beforeBodyEnd(
    injectHead(
      html,
      '${hasBase ? '' : '<base data-source="base" href="$_app/">'}'
      '<script data-source="revision">window.__woxeloDoc = $revision;</script>$storageShim',
    ),
    websiteIdentityScript(slug),
  );
}

// ── pagePreview.jsx ─────────────────────────────────────────────────────────

/// stripLeadingJsonLd: a crawler folds JSON-LD into the page's script field,
/// where it is a syntax error fatal to all the real code after it.
String stripLeadingJsonLd(String source) {
  var js = source;
  while (true) {
    final start = js.indexOf(RegExp(r'\S'));
    if (start == -1 || js[start] != '{') break;
    var depth = 0, end = -1;
    var quote = '';
    for (var i = start; i < js.length; i++) {
      final ch = js[i];
      if (quote.isNotEmpty) {
        if (ch == r'\') {
          i++;
        } else if (ch == quote) {
          quote = '';
        }
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
      } else if (ch == '{') {
        depth++;
      } else if (ch == '}' && --depth == 0) {
        end = i;
        break;
      }
    }
    if (end == -1) break;
    try {
      jsonDecode(js.substring(start, end + 1));
    } catch (_) {
      break; // code, not data
    }
    js = js.substring(end + 1);
  }
  return js.trim();
}

/// UNBLOCK_SCRIPT: hides a preloader the page's own script never cleared.
const _unblockScript = r'''<script>(function(){
  var LOADERISH = '[class*="loader"],[class*="Loader"],[class*="preload"],[class*="spinner"],[id*="loader"],[id*="preload"],[id*="spinner"]';
  function release(){
    try {
      document.querySelectorAll(LOADERISH).forEach(function(el){
        var cs = getComputedStyle(el);
        var positioned = cs.position === 'fixed' || cs.position === 'absolute';
        var covers = el.getBoundingClientRect().height > window.innerHeight * 0.5;
        if (positioned && covers && cs.display !== 'none') el.style.setProperty('display', 'none', 'important');
      });
      var body = getComputedStyle(document.body);
      if (body.overflow === 'hidden') document.body.style.setProperty('overflow', 'auto', 'important');
    } catch (e) {}
  }
  setTimeout(release, 1500);
})();</script>''';

String _field(Map page, List<String> keys) {
  for (final k in keys) {
    final v = page[k];
    if (v is String && v.isNotEmpty) return v;
  }
  return '';
}

/// buildIsolatedPageHTML: a cloned page with its own complete CSS and none of
/// the builder's.
String buildIsolatedPageHtml(Map page) {
  String attr(Object? v) => '${v ?? ''}'.replaceAll('&', '&amp;').replaceAll('"', '&quot;');
  final externals = page['external_scripts'] is List ? page['external_scripts'] as List : const [];
  final js = stripLeadingJsonLd(_field(page, const ['customJs', 'page_js']));
  final url = _field(page, const ['url']);
  return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  ${url.isEmpty ? '<base target="_blank" />' : '<base href="${attr(url)}" target="_blank" />'}
  $storageShim
  <style>${_field(page, const ['customCss', 'page_css'])}</style>
</head>
<body>${_field(page, const ['htmlcode'])}
  ${externals.map((src) => '<script src="${attr(src)}"></script>').join('\n  ')}
  ${js.isEmpty ? '' : '<script>$js</script>'}
  $_unblockScript
</body>
</html>''';
}

/// A generated page, drawn with the builder's stylesheets.
String buildGeneratedPageHtml(Map page) => injectHead(
      buildWebsitePageHtml(
        htmlcode: _field(page, const ['htmlcode']),
        pageCss: _field(page, const ['page_css', 'customCss']),
        pageJs: _field(page, const ['page_js', 'customJs']),
      ),
      '<base href="$_app/" target="_blank">$storageShim',
    );

// ── previewNavigation.js ────────────────────────────────────────────────────

const _homeKeys = {'index', 'home', 'homepage', 'main'};

/// normalizePageKey: an href or a page name with no path, extension or case.
String normalizePageKey(String value) {
  if (value.isEmpty) return '';
  final path = value.split('#').first.split('?').first;
  final segments = path.split('/').where((s) => s.isNotEmpty).toList();
  final last = segments.isEmpty ? '' : segments.last;
  final name = last.replaceFirst(RegExp(r'\.(html?|php|aspx?)$', caseSensitive: false), '').trim().toLowerCase();
  if (name.isEmpty || name == '.') return 'index';
  if (name == 'http:' || name == 'https:' || name.contains('.')) return segments.length > 2 ? name : 'index';
  return name;
}

/// findPageByHref: the page name of [pages] a link means, or null.
String? findPageByHref(String href, Iterable<String> pages) {
  final key = normalizePageKey(href);
  if (key.isEmpty) return null;
  return pages.where((p) => normalizePageKey(p) == key).firstOrNull ??
      (_homeKeys.contains(key) ? pages.where((p) => _homeKeys.contains(normalizePageKey(p))).firstOrNull : null);
}

/// handleLinkClick's address on the live site for a link that is no page here.
String liveLinkFor(String href, String websiteUrl) {
  final base = websiteUrl.startsWith('http') ? websiteUrl : 'https://$websiteUrl';
  String url;
  if (RegExp('^https?://localhost').hasMatch(href)) {
    final u = Uri.tryParse(href);
    url = u == null
        ? '$base/${href.split('/').last}'
        : '$base${u.path}${u.hasQuery ? '?${u.query}' : ''}${u.hasFragment ? '#${u.fragment}' : ''}';
  } else if (RegExp('^https?://').hasMatch(href)) {
    return href;
  } else {
    url = href.startsWith('/') ? '$base$href' : '$base/$href';
  }
  return url.replaceAllMapped(RegExp(r'([^:]/)/+'), (m) => m[1]!);
}

// ── builderPagesPayload.js ──────────────────────────────────────────────────

/// toHtmlFragment: pages are stored as fragments, so a whole document gives up
/// its shell. (The web parses it; this is its fallback, minus the bug that
/// made `<header` end the head.)
String toHtmlFragment(String html) {
  if (!isStandaloneHtml(html)) return html;
  var out = html;
  for (final tag in [
    r'<!DOCTYPE[^>]*>',
    r'<head(?=[\s>])[\s\S]*?</head\s*>',
    r'</?html(?=[\s>])[^>]*>',
    r'</?body(?=[\s>])[^>]*>',
  ]) {
    out = out.replaceAll(RegExp(tag, caseSensitive: false), '');
  }
  out = out.trim();
  return out.isEmpty ? html : out;
}
