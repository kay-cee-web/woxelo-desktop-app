/// lib/detectCssFramework.js: which CSS framework a page is written against,
/// and whether that framework is already on it. The renderer links at most
/// one framework, and none when the page carries its own.
library;

const bootstrapFramework = 'bootstrap';
const tailwindFramework = 'tailwind';

class CssFrameworkVerdict {
  const CssFrameworkVerdict({
    required this.frameworks,
    required this.inject,
    required this.confidence,
    required this.bootstrapPresent,
    required this.bootstrapWeight,
    required this.tailwindWeight,
    required this.tailwindVersion,
  });

  /// What the page is written against, strongest first.
  final List<String> frameworks;

  /// What to link: at most one entry.
  final List<String> inject;

  /// 'none' | 'low' | 'medium' | 'high'.
  final String confidence;
  final bool bootstrapPresent;
  final double bootstrapWeight;
  final double tailwindWeight;
  final int? tailwindVersion;

  /// The one framework renderers act on.
  String? get primary => frameworks.firstOrNull;
}

// The scan is bounded: a cloned page is routinely megabytes.
const _maxScanChars = 2000000;
const _maxClassAttrs = 5000;
const _maxDistinctTokens = 3000;
const _strongQuorum = 5;
const _dominanceRatio = 2;

final _classAttr = RegExp('\\sclass\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s"\'=<>`]+))', caseSensitive: false);
final _urlInMarkup = RegExp('(?:href|src)\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s"\'=<>`]+))', caseSensitive: false);

// ── Tailwind ──
final _twDecisive = [
  RegExp(r'^[a-z][a-z0-9-]*(?::[a-z][a-z0-9-]*)*:[-a-z0-9[\]./]+$'),
  RegExp(r'-\[[^\]]+\]$'),
  RegExp(r'^[a-z][a-z0-9-]*\/\d{1,3}$'),
  RegExp(r'^!'),
];
final _twColorScale = RegExp(
  r'^-?(bg|text|border|ring|ring-offset|from|via|to|fill|stroke|divide|placeholder|accent|caret|decoration|outline|shadow)-[a-z]+-(50|\d00)$',
);
const _twStrongExact = {
  'justify-between', 'justify-around', 'justify-evenly', 'justify-center', 'justify-start', 'justify-end', //
  'items-center', 'items-start', 'items-end', 'items-baseline', 'items-stretch',
  'self-center', 'self-start', 'self-end',
  'content-center', 'content-between',
  'flex-col', 'flex-row', 'flex-wrap', 'flex-nowrap', 'flex-1', 'flex-auto', 'flex-none', 'flex-shrink-0', 'shrink-0', 'grow',
  'truncate', 'sr-only', 'not-sr-only', 'antialiased', 'isolate',
  'object-cover', 'object-contain', 'object-center',
  'whitespace-nowrap', 'break-words', 'overflow-hidden', 'overflow-x-auto',
  'pointer-events-none', 'select-none', 'cursor-pointer',
  'backdrop-blur', 'backdrop-blur-sm', 'backdrop-blur-md',
  'uppercase', 'lowercase', 'capitalize',
};
final _twStrongPrefix = RegExp(
  r'^-?(space-[xy]|divide-[xy]|gap|gap-[xy]|rounded|shadow|ring|tracking|leading|z|inset|top|right|bottom|left|translate-[xy]|scale|rotate|skew-[xy]|duration|delay|ease|transition|grid-cols|grid-rows|col-span|row-span|aspect|max-w|min-w|max-h|min-h|basis|order|opacity|blur|brightness|saturate|backdrop|origin|place-items|place-content|line-clamp|font|text|w|h)-',
);

// ── Both ──

/// `mt-3`, `pt-15`: valid in both, evidence for neither (the Woxelo theme
/// extends Bootstrap's scale well past 5).
final _ambiguousSpacing = RegExp(r'^-?[mp][trblxyse]?-(?:\d{1,3}(?:\.5)?|auto|px)$');
const _weakShared = {
  'container', 'flex', 'grid', 'block', 'inline', 'inline-block', 'hidden', 'visible', //
  'relative', 'absolute', 'fixed', 'sticky', 'static',
  'border', 'rounded', 'shadow', 'active', 'disabled', 'show', 'open', 'small',
  'text-center', 'text-left', 'text-right', 'text-white', 'text-black',
  'w-full', 'h-full', 'row', 'col', 'card', 'btn', 'nav', 'navbar', 'footer', 'header',
};

// ── Bootstrap ──
final _bsDecisive = [
  RegExp(r'^col-(sm|md|lg|xl|xxl)-(auto|1[0-2]|[1-9])$'),
  RegExp(r'^navbar-expand(-(sm|md|lg|xl|xxl))?$'),
  RegExp(
    r'^(justify-content|align-items|align-self|align-content)-((sm|md|lg|xl|xxl)-)?(start|end|center|between|around|evenly|baseline|stretch)$',
  ),
  RegExp(
    r'^flex-(((sm|md|lg|xl|xxl)-)(row|column|wrap|nowrap|fill|grow-0|grow-1|shrink-0|shrink-1|row-reverse|column-reverse)|(column|fill|grow-1|shrink-1|column-reverse))$',
  ),
  RegExp(r'^d-((sm|md|lg|xl|xxl|print)-)?(none|inline|inline-block|block|grid|table|table-row|table-cell|flex|inline-flex)$'),
  RegExp(r'^-?[mp][trblxyse]?-(?:sm|md|lg|xl|xxl)-(?:\d{1,2}|auto)$'),
];

/// `white` is left out: `bg-white` is just as much Tailwind.
final _bsThemed = RegExp(
  r'^(btn|alert|badge|bg|border|text|table|list-group-item|nav-pills|toast)-(outline-)?(primary|secondary|success|danger|warning|info|light|dark|muted|body)$',
);
const _bsStrongExact = {
  'container-fluid', 'row', 'col', 'col-auto', 'gutters', //
  'navbar-nav', 'navbar-brand', 'navbar-toggler', 'navbar-collapse', 'nav-link', 'nav-item',
  'form-control', 'form-select', 'form-check', 'form-check-input', 'form-label', 'form-floating', 'form-text',
  'input-group', 'input-group-text',
  'card-body', 'card-title', 'card-text', 'card-header', 'card-footer', 'card-img-top',
  'modal-dialog', 'modal-content', 'modal-header', 'modal-body', 'modal-footer',
  'carousel-inner', 'carousel-item', 'carousel-control-prev', 'carousel-indicators',
  'accordion-item', 'accordion-header', 'accordion-button', 'accordion-collapse',
  'offcanvas', 'offcanvas-header', 'offcanvas-body',
  'dropdown-menu', 'dropdown-item', 'dropdown-toggle',
  'list-group', 'list-group-item', 'breadcrumb-item', 'page-link', 'page-item',
  'spinner-border', 'spinner-grow', 'progress-bar', 'visually-hidden', 'img-fluid', 'ratio',
};
final _bsGutter = RegExp(r'^g[xy]?-\d{1,2}$');
final _bs5Logical = RegExp(r'^[mp][se]-([0-5]|auto)$');
final _bsDataApi = RegExp(
  r'\sdata-(?:bs-(?:toggle|target|dismiss|slide|ride|parent|theme)|toggle|dismiss|ride|slide-to)\s*=',
  caseSensitive: false,
);

// ── Already there ──
final _bootstrapUrl = RegExp(
  '''bootstrap(?:[.@/-][^"'\\s]*)?\\.(?:css|js)|bootstrap@\\d|/bootstrap/\\d''',
  caseSensitive: false,
);
final _tailwindUrl = RegExp(
  '''cdn\\.tailwindcss\\.com|@tailwindcss/browser|tailwind(?:css)?(?:[.@/-][^"'\\s]*)?\\.css''',
  caseSensitive: false,
);
final _bootstrapCss = RegExp(r'--bs-(?:primary|body-color|body-bg|border-radius|gutter-x)\b');
final _tailwindCss = RegExp(
  '''--tw-(?:ring-color|ring-shadow|content|border-spacing-x|translate-x)\\b|@tailwind\\s+(?:base|components|utilities)|@import\\s+["']tailwindcss["']''',
);
final _twV4Url = RegExp('@tailwindcss/browser', caseSensitive: false);
final _twV4Css = RegExp('''@import\\s+["']tailwindcss["']|@theme\\b|@utility\\b''');
final _twV3Url = RegExp(r'cdn\.tailwindcss\.com', caseSensitive: false);
final _twV3Css = RegExp(r'@tailwind\s+(?:base|components|utilities)');

Set<String> _classTokens(String source) {
  final tokens = <String>{};
  var attrs = 0;
  for (final m in _classAttr.allMatches(source)) {
    if (++attrs > _maxClassAttrs) break;
    for (final token in (m[1] ?? m[2] ?? m[3] ?? '').split(RegExp(r'\s+'))) {
      if (token.isEmpty) continue;
      tokens.add(token);
      if (tokens.length >= _maxDistinctTokens) return tokens;
    }
  }
  return tokens;
}

class _Evidence {
  int decisive = 0, strong = 0, weak = 0;

  int get rank => decisive > 0 ? 3 : (strong >= _strongQuorum ? 2 : (strong > 0 ? 1 : 0));
  double get weight => decisive * 5 + strong * 2 + weak * .25;
}

CssFrameworkVerdict detectCssFramework({String html = '', String css = ''}) {
  final source = html.length > _maxScanChars ? html.substring(0, _maxScanChars) : html;
  final urls = [
    for (final m in _urlInMarkup.allMatches(source).take(_maxClassAttrs))
      if ((m[1] ?? m[2] ?? m[3] ?? '').isNotEmpty) (m[1] ?? m[2] ?? m[3])!.toLowerCase(),
  ];
  final tw = _Evidence(), bs = _Evidence();

  for (final token in _classTokens(source)) {
    bool any(List<RegExp> tests) => tests.any((r) => r.hasMatch(token));
    if (_ambiguousSpacing.hasMatch(token)) continue;
    if (_weakShared.contains(token)) {
      tw.weak++;
      bs.weak++;
    } else if (any(_twDecisive)) {
      tw.decisive++;
    } else if (any(_bsDecisive)) {
      bs.decisive++;
    } else if (_twColorScale.hasMatch(token) || _twStrongExact.contains(token)) {
      tw.strong++;
    } else if (_bsStrongExact.contains(token) || any([_bsThemed, _bsGutter, _bs5Logical])) {
      bs.strong++;
    } else if (_twStrongPrefix.hasMatch(token)) {
      tw.strong++;
    }
  }
  if (_bsDataApi.hasMatch(source)) bs.decisive++;

  final bootstrapPresent = urls.any(_bootstrapUrl.hasMatch) || _bootstrapCss.hasMatch(css) || _bootstrapCss.hasMatch(html);
  final tailwindPresent = urls.any(_tailwindUrl.hasMatch) || _tailwindCss.hasMatch(css) || _tailwindCss.hasMatch(html);

  // Two qualify together only when the weaker is within the dominance ratio.
  final authored = <String>[];
  if (tw.rank >= 2 && bs.rank >= 2) {
    final twLeads = tw.weight >= bs.weight;
    authored.add(twLeads ? tailwindFramework : bootstrapFramework);
    final (lead, other) = twLeads ? (tw.weight, bs.weight) : (bs.weight, tw.weight);
    if (other * _dominanceRatio >= lead) authored.add(twLeads ? bootstrapFramework : tailwindFramework);
  } else if (tw.rank >= 2) {
    authored.add(tailwindFramework);
  } else if (bs.rank >= 2) {
    authored.add(bootstrapFramework);
  }
  final primary = authored.firstOrNull;
  final present = primary == tailwindFramework ? tailwindPresent : bootstrapPresent;

  return CssFrameworkVerdict(
    frameworks: authored,
    inject: primary != null && !present ? [primary] : const [],
    confidence: authored.isEmpty ? 'none' : const ['none', 'low', 'medium', 'high'][tw.rank > bs.rank ? tw.rank : bs.rank],
    bootstrapPresent: bootstrapPresent,
    bootstrapWeight: bs.weight,
    tailwindWeight: tw.weight,
    tailwindVersion: _twV4Url.hasMatch(html) || _twV4Css.hasMatch(css)
        ? 4
        : (_twV3Url.hasMatch(html) || _twV3Css.hasMatch(css) ? 3 : null),
  );
}
