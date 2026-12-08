import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/woxelo_logo.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText, showWoxeloDialog;
import 'docs_blocks.dart';
import 'docs_content.dart';
import 'support_page_shell.dart' show SupportPill;

/// documentation/page.jsx + [...slug]/page.jsx inside (components)/docs/
/// DocsShell.jsx.
///
/// [slug] is the path after /documentation, split into segments:
/// `[]` is the overview, `['website', 'templates']` an article, and anything
/// that names no article is the 404.
///
/// Standalone like the support pages, but with the full docs apparatus: a
/// header (logo → docs home, Ctrl K search, Support, Open Woxelo), section
/// tabs, the section's articles on the left (a drawer below 1024px) and
/// "On this page" on the right (from 1280px).
class DocumentationScreen extends StatefulWidget {
  const DocumentationScreen({super.key, this.slug = const []});

  final List<String> slug;

  /// The [slug] for a /documentation… location.
  static List<String> slugFromPath(String path) {
    final segments = Uri.parse(path).pathSegments.where((s) => s.isNotEmpty).toList();
    return segments.isNotEmpty && segments.first == 'documentation' ? segments.sublist(1) : const [];
  }

  @override
  State<DocumentationScreen> createState() => _DocumentationScreenState();
}

class _DocumentationScreenState extends State<DocumentationScreen> {
  final _scroll = ScrollController();
  final _viewportKey = GlobalKey();
  bool _drawerOpen = false;
  bool _searchOpen = false;
  List<GlobalKey> _headingKeys = const [];
  int _activeHeading = 0;

  String get _slug => widget.slug.join('/');
  DocArticle? get _article => _slug.isEmpty ? null : getDocArticle(_slug);

  @override
  void initState() {
    super.initState();
    _resetArticle();
    _scroll.addListener(_spy);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didUpdateWidget(DocumentationScreen old) {
    super.didUpdateWidget(old);
    if (old.slug.join('/') != _slug) {
      _resetArticle();
      _drawerOpen = false;
      // A new article starts at its top, once it has been laid out.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients && _scroll.position.hasContentDimensions) _scroll.jumpTo(0);
      });
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _scroll.dispose();
    super.dispose();
  }

  void _resetArticle() {
    final article = _article;
    _headingKeys = [for (final _ in collectDocHeadings(article?.blocks ?? const [])) GlobalKey()];
    _activeHeading = 0;
  }

  /// Ctrl K / ⌘K anywhere in the docs, while this page is on top.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.keyK) return false;
    final kb = HardwareKeyboard.instance;
    if (!kb.isControlPressed && !kb.isMetaPressed) return false;
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    _openSearch();
    return true;
  }

  /// DocsToc's scroll-spy: the last heading above the top 35% of the reading
  /// area is the section being read.
  void _spy() {
    final viewport = _viewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (viewport == null || !viewport.hasSize) return;
    final line = viewport.size.height * .35;
    var active = 0;
    for (final (i, key) in _headingKeys.indexed) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final y = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (y <= line) active = i;
    }
    if (active != _activeHeading) setState(() => _activeHeading = active);
  }

  void _scrollToHeading(int i) {
    final ctx = _headingKeys[i].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), curve: Curves.easeOut).then((_) {
      if (mounted) setState(() => _activeHeading = i);
    });
  }

  /// A link anywhere in the docs: docs routes replace this page (so the docs
  /// take one place in the history), other app routes open in the app,
  /// everything else in the browser.
  void _open(String href) {
    if (href.isEmpty) return;
    if (href == '/documentation' || href.startsWith('/documentation/')) {
      setState(() => _drawerOpen = false);
      context.pushReplacement(href);
    } else if (href.startsWith('/')) {
      AppLinks.open(context, href);
    } else {
      AppLinks.openExternal(href);
    }
  }

  Future<void> _openSearch() async {
    if (_searchOpen) return;
    _searchOpen = true;
    final slug = await showWoxeloDialog<String>(
      context,
      barrierColor: const Color(0x66030712),
      builder: (_) => const DocsSearchDialog(),
    );
    _searchOpen = false;
    if (slug != null && mounted) _open(docPath(slug));
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final width = MediaQuery.sizeOf(context).width;
    final lg = width >= 1024;
    final xl = width >= 1280;
    final article = _article;
    final notFound = _slug.isNotEmpty && article == null;
    final section = article != null ? docSectionForSlug(_slug) : docSections.first;
    final headings = collectDocHeadings(article?.blocks ?? const []);
    final gutter = width >= 640 ? 32.0 : 20.0;

    final Widget content;
    if (notFound) {
      content = _NotFound(onOpen: _open);
    } else if (article == null) {
      content = _DocsHome(onOpen: _open);
    } else {
      content = _ArticleView(
        key: ValueKey(_slug),
        article: article,
        section: section,
        headingKeys: _headingKeys,
        onOpen: _open,
      );
    }

    return Material(
      color: dark ? AppColors.darkPage : Colors.white,
      child: Stack(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _header(dark, section, lg: lg, gutter: gutter, wide: width >= 640),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1408),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: gutter),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (lg) ...[
                      SizedBox(
                        width: 240,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(top: 40, bottom: 40),
                          child: DocsSidebar(section: section, activeSlug: _slug, onOpen: _open),
                        ),
                      ),
                      const SizedBox(width: 40),
                    ],
                    Expanded(
                      child: KeyedSubtree(
                        key: _viewportKey,
                        child: SingleChildScrollView(
                          controller: _scroll,
                          padding: const EdgeInsets.only(top: 40),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Align(
                              alignment: Alignment.topLeft,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 768),
                                child: content,
                              ),
                            ),
                            const SizedBox(height: 80),
                            _footer(dark),
                          ]),
                        ),
                      ),
                    ),
                    if (xl) ...[
                      const SizedBox(width: 40),
                      SizedBox(
                        width: 224,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(top: 40, bottom: 40),
                          child: DocsToc(headings: headings, active: _activeHeading, onTap: _scrollToHeading),
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ]),
        if (_drawerOpen && !lg) ..._drawer(dark, section, width),
      ]),
    );
  }

  Widget _header(bool dark, DocSection section, {required bool lg, required double gutter, required bool wide}) {
    return Container(
      decoration: BoxDecoration(
        color: (dark ? AppColors.darkPage : Colors.white).withValues(alpha: .9),
        border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1408),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(children: [
                  if (!lg) ...[
                    Hoverable(
                      tooltip: 'Open the documentation menu'.tr,
                      onTap: () => setState(() => _drawerOpen = true),
                      builder: (hover) => Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: hover ? (dark ? AppColors.darkCard : Tw.gray100) : null,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(LucideIcons.menu, size: 20, color: dark ? Tw.gray400 : Tw.gray500),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Hoverable(
                    tooltip: 'Woxelo documentation home'.tr,
                    onTap: () => _open('/documentation'),
                    builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
                      SizedBox(
                        width: wide ? 112 : 96,
                        child: const Align(alignment: Alignment.centerLeft, child: WoxeloLogo(height: 28)),
                      ),
                      if (wide) ...[
                        const SizedBox(width: 8),
                        Text('docs'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.gray400)),
                      ],
                    ]),
                  ),
                  const SizedBox(width: 16),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: _SearchTrigger(onTap: _openSearch, showKbd: wide),
                    ),
                  ),
                  if (wide) ...[
                    const Spacer(),
                    Hoverable(
                      onTap: () => AppLinks.open(context, '/community-and-support'),
                      builder: (hover) {
                        final color = hover ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray500);
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(LucideIcons.lifeBuoy, size: 16, color: color),
                            const SizedBox(width: 6),
                            Text('Support'.tr, style: twText(14, weight: FontWeight.w500, color: color)),
                          ]),
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    Hoverable(
                      onTap: () => context.go('/'),
                      builder: (hover) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: hover ? Tw.primary700 : Tw.primary600,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('Open Woxelo'.tr, style: twText(14, weight: FontWeight.w600, color: Colors.white)),
                          const SizedBox(width: 6),
                          const Icon(LucideIcons.arrowUpRight, size: 16, color: Colors.white),
                        ]),
                      ),
                    ),
                  ],
                ]),
              ),
              // ── Section tabs ──
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  for (final (i, tab) in docSections.indexed) ...[
                    if (i > 0) const SizedBox(width: 4),
                    _Tab(section: tab, active: tab.key == section.key, onTap: () => _open(tab.href)),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _footer(bool dark) => Container(
        padding: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100))),
        child: Row(children: [
          Expanded(
            child: Text('© {year} Woxelo. All rights reserved.'.trf({'year': DateTime.now().year}),
                style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
          ),
          Hoverable(
            onTap: () => AppLinks.open(context, '/community-and-support'),
            builder: (hover) => Text('Community & Support'.tr,
                style: twText(12,
                    color: hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray500 : Tw.gray400))),
          ),
        ]),
      );

  List<Widget> _drawer(bool dark, DocSection section, double width) => [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => setState(() => _drawerOpen = false),
            child: const ColoredBox(color: Color(0x66030712)),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: math.min(288, width * .85),
          child: Material(
            color: dark ? AppColors.darkPage : Colors.white,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Text(section.label.tr,
                        style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                  ),
                  Hoverable(
                    tooltip: 'Close the documentation menu'.tr,
                    onTap: () => setState(() => _drawerOpen = false),
                    builder: (hover) => Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: hover ? (dark ? AppColors.darkCard : Tw.gray100) : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(LucideIcons.x, size: 16, color: dark ? Tw.gray400 : Tw.gray500),
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                DocsSidebar(section: section, activeSlug: _slug, onOpen: _open),
              ]),
            ),
          ),
        ),
      ];
}

class _SearchTrigger extends StatelessWidget {
  const _SearchTrigger({required this.onTap, required this.showKbd});

  final VoidCallback onTap;
  final bool showKbd;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Semantics(
      button: true,
      label: 'Search the documentation'.tr,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hover ? (dark ? Tw.primary600 : AppColors.primary300) : (dark ? AppColors.darkBorder : Tw.gray200),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, c) => Row(children: [
              const Icon(LucideIcons.search, size: 16, color: Tw.gray400),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Search…'.tr, maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(14, color: Tw.gray400)),
              ),
              // The hint only when there is room for it.
              if (showKbd && c.maxWidth >= 160) _Kbd('Ctrl K', dark: dark),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Kbd extends StatelessWidget {
  const _Kbd(this.label, {required this.dark});

  final String label;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
        ),
        child: Text(label, style: twText(10, color: Tw.gray400, lineHeight: 15).copyWith(fontFamily: 'Consolas')),
      );
}

class _Tab extends StatelessWidget {
  const _Tab({required this.section, required this.active, required this.onTap});

  final DocSection section;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active ? Tw.primary600 : (hover ? (dark ? AppColors.darkCard : Tw.gray100) : null),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(section.label.tr,
            style: twText(14,
                weight: FontWeight.w600,
                color: active
                    ? Colors.white
                    : (hover ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray500)))),
      ),
    );
  }
}

/// DocsSidebar: the active section's groups and articles.
class DocsSidebar extends StatelessWidget {
  const DocsSidebar({super.key, required this.section, required this.activeSlug, required this.onOpen});

  final DocSection section;
  final String activeSlug;
  final DocLinkHandler onOpen;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Semantics(
      label: '{section} contents'.trf({'section': section.label.tr}),
      container: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (gi, group) in section.groups.indexed) ...[
          if (gi > 0) const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Icon(group.icon, size: 16, color: Tw.gray400),
              const SizedBox(width: 8),
              Expanded(
                child: Text(group.title.tr,
                    style: twText(13, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 18)
                        .copyWith(letterSpacing: -.3)),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          for (final item in group.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Semantics(
                selected: item.slug == activeSlug,
                child: Hoverable(
                  onTap: () => onOpen(docPath(item.slug)),
                  builder: (hover) {
                    final active = item.slug == activeSlug;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: active
                            ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50)
                            : (hover ? (dark ? AppColors.darkCard : Tw.gray50) : null),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(item.title.tr,
                          style: twText(14,
                              weight: active ? FontWeight.w600 : FontWeight.w400,
                              color: active
                                  ? (dark ? Tw.primary400 : Tw.primary600)
                                  : (hover ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray500)))),
                    );
                  },
                ),
              ),
            ),
        ],
      ]),
    );
  }
}

/// DocsToc: "On this page", hidden for fewer than two headings.
class DocsToc extends StatelessWidget {
  const DocsToc({super.key, required this.headings, required this.active, required this.onTap});

  final List<DocHeading> headings;
  final int active;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    if (headings.length < 2) return const SizedBox.shrink();
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Icon(LucideIcons.list, size: 14, color: Tw.gray400),
        const SizedBox(width: 8),
        Flexible(
          child: Text('ON THIS PAGE'.tr,
              style: twText(12, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900).copyWith(letterSpacing: .3)),
        ),
      ]),
      const SizedBox(height: 16),
      Container(
        decoration: BoxDecoration(border: Border(left: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, h) in headings.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
              child: Hoverable(
                onTap: () => onTap(i),
                builder: (hover) {
                  final on = i == active;
                  return Container(
                    padding: EdgeInsets.only(left: h.level == 3 ? 28 : 16),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          width: 1,
                          color: on ? (dark ? Tw.primary400 : Tw.primary600) : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Text(h.text,
                        style: twText(13,
                            weight: on ? FontWeight.w600 : FontWeight.w400,
                            lineHeight: 17.9,
                            color: on
                                ? (dark ? Tw.primary400 : Tw.primary600)
                                : (hover ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray500)))),
                  );
                },
              ),
            ),
        ]),
      ),
    ]);
  }
}

/// DocsSearchDialog: the Ctrl K palette. Pops with the chosen article's slug.
class DocsSearchDialog extends StatefulWidget {
  const DocsSearchDialog({super.key});

  @override
  State<DocsSearchDialog> createState() => _DocsSearchDialogState();
}

class _DocsSearchDialogState extends State<DocsSearchDialog> {
  static const _max = 8;
  final _query = TextEditingController();
  int _cursor = 0;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<DocSearchEntry> get _results => searchDocs(_query.text).take(_max).toList();

  void _move(int by) {
    final n = _results.length;
    if (n == 0) return;
    setState(() => _cursor = (math.min(_cursor, n - 1) + by + n) % n);
  }

  void _choose(String slug) => Navigator.of(context).pop(slug);

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final results = _results;
    final active = results.isEmpty ? 0 : math.min(_cursor, results.length - 1);
    final q = _query.text.trim();
    final hint = twText(12, color: dark ? Tw.gray500 : Tw.gray400);
    final height = MediaQuery.sizeOf(context).height;

    return SizedBox.expand(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.only(top: height * .12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 576),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
                const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
                const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop(),
              },
              child: Semantics(
                label: 'Search the documentation'.tr,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: dark ? AppColors.darkCard : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
                    boxShadow: Tw.shadow2xl,
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    // ── Query ──
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration:
                          BoxDecoration(border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100))),
                      child: Row(children: [
                        const Icon(LucideIcons.search, size: 16, color: Tw.gray400),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _query,
                            autofocus: true,
                            onChanged: (_) => setState(() => _cursor = 0),
                            onSubmitted: (_) {
                              if (results.isNotEmpty) _choose(results[active].slug);
                            },
                            style: twText(14, color: dark ? Tw.white : Tw.gray800),
                            decoration: InputDecoration(
                              isCollapsed: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 16),
                              hintText: 'Search the docs…'.tr,
                              hintStyle: twText(14, color: Tw.gray400),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _Kbd('ESC', dark: dark),
                      ]),
                    ),
                    // ── Results ──
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: height * .52),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(8),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if (q.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
                              child: Text('Start typing — try "custom domain", "publish" or "privacy policy".'.tr,
                                  textAlign: TextAlign.center, style: hint),
                            ),
                          if (q.isNotEmpty && results.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
                              child: Text('Nothing matched "{query}". Try a shorter phrase.'.trf({'query': q}),
                                  textAlign: TextAlign.center, style: hint),
                            ),
                          for (final (i, r) in results.indexed)
                            MouseRegion(
                              onEnter: (_) => setState(() => _cursor = i),
                              child: Hoverable(
                                onTap: () => _choose(r.slug),
                                builder: (hover) => Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: i == active
                                        ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50)
                                        : (hover ? (dark ? AppColors.darkPage : Tw.gray50) : null),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 2),
                                      child: Icon(LucideIcons.fileText, size: 16, color: Tw.gray400),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(r.title,
                                            style: twText(14,
                                                weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                                        const SizedBox(height: 2),
                                        Text('${r.sectionLabel} · ${r.description}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                                      ]),
                                    ),
                                    if (i == active) ...[
                                      const SizedBox(width: 12),
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Icon(LucideIcons.cornerDownLeft,
                                            size: 14, color: dark ? Tw.primary400 : Tw.primary600),
                                      ),
                                    ],
                                  ]),
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Views ────────────────────────────────────────────────────────────────────

Widget _primaryButton(String label, VoidCallback onTap, {IconData? trailing}) => Hoverable(
      onTap: onTap,
      builder: (hover) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(color: hover ? Tw.primary700 : Tw.primary600, borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(label, style: twText(14, weight: FontWeight.w600, color: Colors.white))),
          if (trailing != null) ...[const SizedBox(width: 8), Icon(trailing, size: 16, color: Colors.white)],
        ]),
      ),
    );

class _DocsHome extends StatelessWidget {
  const _DocsHome({required this.onOpen});

  final DocLinkHandler onOpen;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final big = MediaQuery.sizeOf(context).width >= 640;
    final guides = docSections.first;
    final first = firstDocArticle;
    final cols = big ? 2 : 1;
    final h2 = twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 28).copyWith(letterSpacing: -.5);

    Widget grid(List<Widget> cells) => Column(children: [
          for (var r = 0; r < cells.length; r += cols) ...[
            if (r > 0) const SizedBox(height: 16),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var c = 0; c < cols; c++) ...[
                  if (c > 0) const SizedBox(width: 16),
                  Expanded(child: r + c < cells.length ? cells[r + c] : const SizedBox()),
                ],
              ]),
            ),
          ],
        ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // ── Hero ──
      SupportPill(label: 'Documentation'.tr),
      const SizedBox(height: 24),
      Text('Everything Woxelo can build, and how to build it'.tr,
          style: twText(big ? 48 : 36,
                  weight: FontWeight.w800, color: dark ? Tw.white : Tw.gray900, lineHeight: (big ? 48 : 36) * 1.1)
              .copyWith(letterSpacing: big ? -1.2 : -.9)),
      const SizedBox(height: 20),
      Text(
        'Step-by-step guides for every builder — websites, mobile apps, legal pages and the tools around them. '
        'New here? Start with the quick start; it takes you from an empty prompt box to a published site.'.tr,
        style: twText(15, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 28),
      ),
      const SizedBox(height: 28),
      Wrap(spacing: 12, runSpacing: 12, children: [
        _primaryButton('Quick start'.tr, () => onOpen(docPath('getting-started/quick-start')), trailing: LucideIcons.arrowRight),
        Hoverable(
          onTap: () => onOpen(docPath(first.slug)),
          builder: (hover) {
            final accent = dark ? Tw.primary400 : Tw.primary600;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: hover ? (dark ? Tw.primary600 : AppColors.primary300) : (dark ? AppColors.darkBorder : Tw.gray200),
                ),
              ),
              child: Text(first.title.tr,
                  style: twText(14, weight: FontWeight.w600, color: hover ? accent : (dark ? Tw.gray300 : Tw.gray700))),
            );
          },
        ),
      ]),

      // ── The full map ──
      const SizedBox(height: 64),
      Text('Browse the guides'.tr, style: h2),
      const SizedBox(height: 24),
      grid([
        for (final group in guides.groups)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: dark ? AppColors.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: Tw.primary600, borderRadius: BorderRadius.circular(8)),
                  child: Icon(group.icon, size: 16, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(group.title.tr,
                      style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)
                          .copyWith(letterSpacing: -.35)),
                ),
              ]),
              const SizedBox(height: 16),
              for (final item in group.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Hoverable(
                    onTap: () => onOpen(docPath(item.slug)),
                    builder: (hover) => Text(item.title.tr,
                        style: twText(14,
                            color: hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray500))),
                  ),
                ),
            ]),
          ),
      ]),

      // ── When the docs are not enough ──
      const SizedBox(height: 64),
      Text('Not finding it here?'.tr, style: h2),
      const SizedBox(height: 24),
      grid([
        _EscapeCard(
          icon: LucideIcons.messagesSquare,
          title: 'Help center'.tr,
          text: 'Searchable answers to the questions people ask most.'.tr,
          onTap: () => onOpen('/help-center'),
        ),
        _EscapeCard(
          icon: LucideIcons.lifeBuoy,
          title: 'Community & support'.tr,
          text: 'Ask the community, or write to a real person on the Woxelo team.'.tr,
          onTap: () => onOpen('/community-and-support'),
        ),
      ]),
    ]);
  }
}

class _EscapeCard extends StatelessWidget {
  const _EscapeCard({required this.icon, required this.title, required this.text, required this.onTap});

  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hover ? (dark ? Tw.primary600 : AppColors.primary300) : (dark ? AppColors.darkBorder : Tw.gray200),
          ),
          boxShadow: hover ? Tw.shadowMd : null,
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 20, color: Tw.gray400)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: twText(14,
                      weight: FontWeight.w700,
                      color: hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.white : Tw.gray900))),
              const SizedBox(height: 4),
              Text(text, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ArticleView extends StatelessWidget {
  const _ArticleView({
    super.key,
    required this.article,
    required this.section,
    required this.headingKeys,
    required this.onOpen,
  });

  final DocArticle article;
  final DocSection section;
  final List<GlobalKey> headingKeys;
  final DocLinkHandler onOpen;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final big = MediaQuery.sizeOf(context).width >= 640;
    final adjacent = docAdjacent(article.slug);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(section.label.tr.toUpperCase(),
          style: twText(12, weight: FontWeight.w600, color: dark ? Tw.primary400 : Tw.primary600).copyWith(letterSpacing: .3)),
      const SizedBox(height: 12),
      Text(article.title.tr,
          style: twText(big ? 36 : 30,
                  weight: FontWeight.w800, color: dark ? Tw.white : Tw.gray900, lineHeight: (big ? 36 : 30) * 1.25)
              .copyWith(letterSpacing: big ? -.9 : -.75)),
      const SizedBox(height: 12),
      Text(article.description.tr, style: twText(16, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 28)),
      const SizedBox(height: 40),
      DocsBlocks(blocks: article.blocks, onLink: onOpen, headingKeys: headingKeys),
      DocsFeedback(key: ValueKey('feedback-${article.slug}'), onOpen: onOpen),
      DocsPager(previous: adjacent.previous, next: adjacent.next, onOpen: onOpen),
    ]);
  }
}

/// DocsFeedback: "Was this page helpful?". No endpoint yet, so the vote is
/// logged; a No also offers a real person.
class DocsFeedback extends StatefulWidget {
  const DocsFeedback({super.key, required this.onOpen});

  final DocLinkHandler onOpen;

  @override
  State<DocsFeedback> createState() => _DocsFeedbackState();
}

class _DocsFeedbackState extends State<DocsFeedback> {
  String? _vote;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget button(String label, IconData icon, String value) => Hoverable(
          onTap: () {
            debugPrint('Docs feedback: $value');
            setState(() => _vote = value);
          },
          builder: (hover) {
            final color = hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray500);
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: hover ? (dark ? Tw.primary600 : AppColors.primary300) : (dark ? AppColors.darkBorder : Tw.gray200),
                ),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 6),
                Text(label, style: twText(12, weight: FontWeight.w600, color: color)),
              ]),
            );
          },
        );

    return Container(
      margin: const EdgeInsets.only(top: 48),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(color: dark ? AppColors.darkCard : Tw.gray50, borderRadius: BorderRadius.circular(12)),
      child: _vote != null
          ? DocsText(
              _vote == 'no'
                  ? 'Thanks — that helps us decide what to rewrite next. In the meantime, [ask a real person](/community-and-support).'.tr
                  : 'Thanks — that helps us decide what to rewrite next.'.tr,
              onLink: widget.onOpen,
              style: twText(14, color: dark ? Tw.gray300 : Tw.gray600),
            )
          : Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Was this page helpful?'.tr,
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              Row(mainAxisSize: MainAxisSize.min, children: [
                button('Yes'.tr, LucideIcons.thumbsUp, 'yes'),
                const SizedBox(width: 8),
                button('No'.tr, LucideIcons.thumbsDown, 'no'),
              ]),
            ]),
    );
  }
}

/// DocsPager: previous / next in the section's reading order.
class DocsPager extends StatelessWidget {
  const DocsPager({super.key, this.previous, this.next, required this.onOpen});

  final DocNavItem? previous;
  final DocNavItem? next;
  final DocLinkHandler onOpen;

  @override
  Widget build(BuildContext context) {
    if (previous == null && next == null) return const SizedBox.shrink();
    final dark = context.isDark;
    final row = MediaQuery.sizeOf(context).width >= 640;

    Widget card(DocNavItem item, {required bool isNext}) => Hoverable(
          onTap: () => onOpen(docPath(item.slug)),
          builder: (hover) {
            final label = twText(11, weight: FontWeight.w600, color: Tw.gray400).copyWith(letterSpacing: .3);
            return AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hover ? (dark ? Tw.primary600 : AppColors.primary300) : (dark ? AppColors.darkBorder : Tw.gray200),
                ),
                boxShadow: hover ? Tw.shadowMd : null,
              ),
              child: Column(
                crossAxisAlignment: isNext && row ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    if (!isNext) ...[const Icon(LucideIcons.arrowLeft, size: 12, color: Tw.gray400), const SizedBox(width: 6)],
                    Text(isNext ? 'NEXT'.tr : 'PREVIOUS'.tr, style: label),
                    if (isNext) ...[const SizedBox(width: 6), const Icon(LucideIcons.arrowRight, size: 12, color: Tw.gray400)],
                  ]),
                  const SizedBox(height: 4),
                  Text(item.title.tr,
                      textAlign: isNext && row ? TextAlign.right : TextAlign.left,
                      style: twText(14,
                          weight: FontWeight.w700,
                          color: hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.white : Tw.gray900))),
                ],
              ),
            );
          },
        );

    final prev = previous == null ? null : card(previous!, isNext: false);
    final nxt = next == null ? null : card(next!, isNext: true);
    return Semantics(
      label: 'Article navigation'.tr,
      container: true,
      child: Container(
        margin: const EdgeInsets.only(top: 56),
        padding: const EdgeInsets.only(top: 32),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100))),
        child: row
            ? IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: prev ?? const SizedBox()),
                  const SizedBox(width: 12),
                  Expanded(child: nxt ?? const SizedBox()),
                ]),
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ?prev,
                if (prev != null && nxt != null) const SizedBox(height: 12),
                ?nxt,
              ]),
      ),
    );
  }
}

/// An unknown slug. The web closes the route (a real 404 from the app); here
/// the docs frame stays so the reader can carry on from the sidebar.
class _NotFound extends StatelessWidget {
  const _NotFound({required this.onOpen});

  final DocLinkHandler onOpen;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('404', style: twText(12, weight: FontWeight.w600, color: dark ? Tw.primary400 : Tw.primary600)),
        const SizedBox(height: 12),
        Text('Page not found'.tr,
            style: twText(30, weight: FontWeight.w800, color: dark ? Tw.white : Tw.gray900, lineHeight: 37.5)),
        const SizedBox(height: 12),
        Text('This documentation page does not exist.'.tr,
            style: twText(16, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 28)),
        const SizedBox(height: 28),
        _primaryButton('Back to the documentation'.tr, () => onOpen('/documentation'), trailing: LucideIcons.arrowRight),
      ]),
    );
  }
}
