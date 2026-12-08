import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';

part 'docs_articles.dart';

/// documentation/docsNav.js + articles/ + (components)/docs/docsInline.jsx and
/// the data half of DocsBlocks.jsx: the shape of the documentation. The tab
/// row, the sidebar, previous/next and the Ctrl K search index all derive
/// from here; the article copy is in docs_articles.dart.

class DocArticle {
  const DocArticle({required this.slug, required this.title, required this.description, required this.blocks});

  final String slug;
  final String title;
  final String description;
  final List<DocBlock> blocks;
}

/// One block of an article. `text` fields accept the inline formatting in
/// [parseDocInline] (**bold**, `code`, [label](/route)).
///
///   h2 | h3     text                       section heading (feeds the TOC)
///   p           text                       paragraph
///   list        items, ordered             bullets
///   steps       entries {title, text}      numbered walkthrough
///   callout     tone, title?, text         tip | note | warning
///   code        code, language?, caption?  fenced block with Copy
///   table       head, rows                 comparison grid
///   cards       entries {title, text, href} link-out grid
///   figure      caption, label?            screenshot placeholder
///   divider
///
/// Unknown types render nothing.
class DocBlock {
  const DocBlock(
    this.type, {
    this.text = '',
    this.title = '',
    this.tone = '',
    this.items = const [],
    this.entries = const [],
    this.ordered = false,
    this.code = '',
    this.language = '',
    this.caption = '',
    this.label = '',
    this.head = const [],
    this.rows = const [],
  });

  final String type;
  final String text;
  final String title;
  final String tone;
  final List<String> items;
  final List<DocEntry> entries;
  final bool ordered;
  final String code;
  final String language;
  final String caption;
  final String label;
  final List<String> head;
  final List<List<String>> rows;
}

class DocEntry {
  const DocEntry({required this.title, this.text = '', this.href = ''});

  final String title;
  final String text;
  final String href;
}

class DocNavItem {
  const DocNavItem(this.slug, this.title);

  final String slug;
  final String title;
}

class DocGroup {
  const DocGroup(this.title, this.icon, this.items);

  final String title;
  final IconData icon;
  final List<DocNavItem> items;
}

class DocSection {
  const DocSection({required this.key, required this.label, required this.href, required this.groups});

  final String key;
  final String label;

  /// Where the tab itself lands: the overview, or the section's first article.
  final String href;
  final List<DocGroup> groups;

  /// Every article in reading order, across group boundaries.
  List<DocNavItem> get flat => [for (final g in groups) ...g.items];
}

/// Article slug → its route. The one place the /documentation prefix is written.
String docPath(String slug) => '/documentation/$slug';

final Map<String, DocArticle> docArticlesBySlug = {for (final a in docArticles) a.slug: a};

/// The article, or null for an unknown slug (the route's 404).
DocArticle? getDocArticle(String slug) => docArticlesBySlug[slug];

DocGroup _group(String title, IconData icon, List<String> slugs) => DocGroup(title, icon, [
      // A slug with no article is dropped rather than breaking the page.
      for (final s in slugs)
        if (docArticlesBySlug[s] case final a?) DocNavItem(s, a.title),
    ]);

/// The top-level sections: the tab row across the docs header.
final List<DocSection> docSections = [
  DocSection(key: 'guides', label: /*tr*/ 'Documentation', href: '/documentation', groups: [
    _group(/*tr*/ 'Getting started', LucideIcons.bookOpen, [
      'getting-started/welcome-to-woxelo',
      'getting-started/quick-start',
      'getting-started/choosing-a-builder',
      'getting-started/dashboard-tour',
    ]),
    _group(/*tr*/ 'Building a website', LucideIcons.monitor, [
      'website/ai-website-generator',
      'website/editing-your-website',
      'website/templates',
      'website/publishing-and-domains',
      'website/seo-and-audit',
    ]),
    _group(/*tr*/ 'Building a mobile app', LucideIcons.smartphone, [
      'mobile-app/ai-mobile-app-builder',
      'mobile-app/website-to-app-converter',
      'mobile-app/app-settings-and-stores',
    ]),
    _group(/*tr*/ 'Legal pages', LucideIcons.scale, [
      'legal-pages/creating-legal-pages',
      'legal-pages/managing-legal-pages',
    ]),
    _group(/*tr*/ 'Content and tools', LucideIcons.layers, [
      'content/collections',
      'content/growth-tools',
    ]),
  ]),
  DocSection(key: 'account', label: /*tr*/ 'Account & Billing', href: docPath('account/plans-and-limits'), groups: [
    _group(/*tr*/ 'Your account', LucideIcons.creditCard, [
      'account/plans-and-limits',
      'account/workspaces-and-teams',
      'account/reselling',
    ]),
  ]),
];

/// Which section an article belongs to; the first section otherwise.
DocSection docSectionForSlug(String slug) =>
    docSections.firstWhere((s) => s.flat.any((e) => e.slug == slug), orElse: () => docSections.first);

DocSection docSectionByKey(String key) => docSections.firstWhere((s) => s.key == key, orElse: () => docSections.first);

/// The pager's neighbours in the section's reading order.
({DocNavItem? previous, DocNavItem? next}) docAdjacent(String slug) {
  final ordered = docSectionForSlug(slug).flat;
  final i = ordered.indexWhere((e) => e.slug == slug);
  if (i == -1) return (previous: null, next: null);
  return (previous: i > 0 ? ordered[i - 1] : null, next: i + 1 < ordered.length ? ordered[i + 1] : null);
}

/// The first article of the guides section: where the overview sends people.
DocNavItem get firstDocArticle => docSections.first.flat.first;

// ── Inline formatting ────────────────────────────────────────────────────────

sealed class DocInline {
  const DocInline(this.text);
  final String text;
}

class DocPlain extends DocInline {
  const DocPlain(super.text);
}

class DocBold extends DocInline {
  const DocBold(super.text);
}

class DocCode extends DocInline {
  const DocCode(super.text);
}

class DocLink extends DocInline {
  const DocLink(super.text, this.href);
  final String href;
}

final _token = RegExp(r'(\*\*[^*]+\*\*|`[^`]+`|\[[^\]]+\]\([^)]+\))');
final _link = RegExp(r'^\[([^\]]+)\]\(([^)]+)\)$');

/// docsInline's tokeniser: **bold**, `code` and [label](href); everything
/// else verbatim.
List<DocInline> parseDocInline(String text) {
  final out = <DocInline>[];
  var last = 0;
  for (final m in _token.allMatches(text)) {
    if (m.start > last) out.add(DocPlain(text.substring(last, m.start)));
    final part = m[0]!;
    if (part.startsWith('**')) {
      out.add(DocBold(part.substring(2, part.length - 2)));
    } else if (part.startsWith('`')) {
      out.add(DocCode(part.substring(1, part.length - 1)));
    } else {
      final l = _link.firstMatch(part)!;
      out.add(DocLink(l[1]!, l[2]!));
    }
    last = m.end;
  }
  if (last < text.length) out.add(DocPlain(text.substring(last)));
  return out;
}

/// toPlainText(): formatting markers stripped.
String docPlainText(String value) => value
    .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m[1]!)
    .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m[1]!)
    .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m[1]!);

/// slugifyHeading(): the heading's anchor id.
String slugifyDocHeading(String text) =>
    docPlainText(text).toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');

class DocHeading {
  const DocHeading(this.id, this.text, this.level);

  final String id;
  final String text;
  final int level;
}

/// collectHeadings(): the article's h2/h3s, in order (the TOC). The id comes
/// from the English heading so anchors stay stable; the text is translated.
List<DocHeading> collectDocHeadings(List<DocBlock> blocks) => [
      for (final b in blocks)
        if (b.type == 'h2' || b.type == 'h3') DocHeading(slugifyDocHeading(b.text), docPlainText(b.text.tr), b.type == 'h2' ? 2 : 3),
    ];

// ── Search ───────────────────────────────────────────────────────────────────

class DocSearchEntry {
  const DocSearchEntry({
    required this.slug,
    required this.title,
    required this.description,
    required this.sectionLabel,
    required this.haystack,
  });

  final String slug;
  final String title;
  final String description;
  final String sectionLabel;
  final String haystack;
}

/// The search corpus: every string a block carries, flattened, in the current
/// language (titles, descriptions and section labels already translated).
/// Rebuilt when the language changes.
List<DocSearchEntry> _searchIndexCache = const [];
String? _searchIndexCode;

List<DocSearchEntry> get _searchIndex {
  if (_searchIndexCode == Translations.code) return _searchIndexCache;
  _searchIndexCode = Translations.code;
  return _searchIndexCache = [
    for (final a in docArticles)
      DocSearchEntry(
        slug: a.slug,
        title: a.title.tr,
        description: a.description.tr,
        sectionLabel: docSectionForSlug(a.slug).label.tr,
        haystack: '${a.title.tr} ${a.description.tr} ${a.blocks.expand((b) => [
              b.text.tr,
              b.title.tr,
              b.caption.tr,
              b.code,
              ...b.items.map((s) => s.tr),
              for (final e in b.entries) ...[e.title.tr, e.text.tr],
              ...b.head.map((s) => s.tr),
              for (final r in b.rows) ...r.map((s) => s.tr),
            ]).where((s) => s.isNotEmpty).map(docPlainText).join(' ')}'
            .toLowerCase(),
      ),
  ];
}

/// searchDocs(): title hits first, then summary hits, then body hits.
List<DocSearchEntry> searchDocs(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  final ranked = <(int, DocSearchEntry)>[];
  for (final e in _searchIndex) {
    if (e.title.toLowerCase().contains(q)) {
      ranked.add((0, e));
    } else if (e.description.toLowerCase().contains(q)) {
      ranked.add((1, e));
    } else if (e.haystack.contains(q)) {
      ranked.add((2, e));
    }
  }
  // Stable: List.sort is not, so sort on (rank, original index).
  final indexed = ranked.indexed.toList()..sort((a, b) => a.$2.$1 != b.$2.$1 ? a.$2.$1 - b.$2.$1 : a.$1 - b.$1);
  return [for (final r in indexed) r.$2.$2];
}
