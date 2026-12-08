import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/tw_breakpoints.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'help_center_api.dart';
import 'help_center_widgets.dart';
import 'support_page_shell.dart';

String _postPath(String id) => '/help-center/post/$id';
String _categoryPath(String id) => '/help-center/category/$id';

String _articleCount(int n) => n == 1 ? '1 article'.tr : '{n} articles'.trf({'n': n});

/// " · last update 8.3 months ago" after the article count; '' without a date.
String _lastUpdate(String date) {
  if (date.isEmpty) return '';
  final text = 'last update {when}'.trf({'when': helpMonthsAgo(date)});
  return ' · $text';
}

/// Shared by the index and a category: posts + categories, loading, error.
mixin _HelpCenterData<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  List<HelpPost> posts = const [];
  List<HelpCategory> categories = const [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await loadHelpCenter(ref.read(helpCenterApiProvider));
      if (!mounted) return;
      setState(() {
        posts = r.posts;
        categories = r.categories;
        error = null;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        posts = const [];
        categories = const [];
        error = helpErrorMessage(e, 'Failed to fetch helpcenter posts'.tr);
        loading = false;
      });
    }
  }
}

/// Rows of equal-height cells: grid-cols-[base] sm:… lg:… gap-4.
class _Grid extends StatelessWidget {
  const _Grid({required this.cols, required this.children});

  final int cols;
  final List<Widget> children;
  static const gap = 16.0;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var r = 0; r < children.length; r += cols) ...[
          if (r > 0) SizedBox(height: gap),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var c = 0; c < cols; c++) ...[
                if (c > 0) SizedBox(width: gap),
                Expanded(child: r + c < children.length ? children[r + c] : const SizedBox()),
              ],
            ]),
          ),
        ],
      ]);
}

Widget _h1(BuildContext context, String text, {required double big, required double small, double leading = 1.1}) {
  final dark = context.isDark;
  final size = MediaQuery.sizeOf(context).width >= 640 ? big : small;
  return Text(text,
      style: twText(size, weight: FontWeight.w800, color: dark ? Tw.white : Tw.gray900, lineHeight: size * leading)
          .copyWith(letterSpacing: -.025 * size));
}

Widget _h2(BuildContext context, String text) => Text(text,
    style: twText(20, weight: FontWeight.w700, color: context.isDark ? Tw.white : Tw.gray900, lineHeight: 28)
        .copyWith(letterSpacing: -.5));

// ── /help-center ─────────────────────────────────────────────────────────────

/// help-center/HelpCenterView.jsx: search everything, or pick a category.
/// [query] is `?q=`, which /community-and-support hands over.
class HelpCenterScreen extends ConsumerStatefulWidget {
  const HelpCenterScreen({super.key, this.query});

  final String? query;

  @override
  ConsumerState<HelpCenterScreen> createState() => _HelpCenterScreenState();
}

class _HelpCenterScreenState extends ConsumerState<HelpCenterScreen> with _HelpCenterData {
  late final _search = TextEditingController(text: widget.query ?? '');

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final q = _search.text;
    final searching = q.trim().isNotEmpty;
    final results = searching ? posts.where((p) => p.matches(q)).toList() : const <HelpPost>[];
    final big = MediaQuery.sizeOf(context).width >= 640;

    return SupportPageShell(
      backFallback: '/community-and-support',
      children: [
        SupportContainer(
          child: Padding(
            padding: EdgeInsets.only(top: big ? 64 : 40),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SupportPill(label: 'Help Center'.tr),
              const SizedBox(height: 24),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 672),
                child: _h1(context, 'Good day. How can we help?'.tr, big: 48, small: 36),
              ),
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 512),
                child: Text(
                  'Step-by-step guides for building, editing and publishing with Woxelo — start with a search, or pick the area you are working in.'.tr,
                  style: twText(14, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 22.75),
                ),
              ),
              const SizedBox(height: 28),
              HelpSearchBar(controller: _search, onChanged: (_) => setState(() {})),
            ]),
          ),
        ),
        if (error != null) HelpErrorBox(message: error!),
        const SizedBox(height: 40),
        SupportContainer(child: searching ? _results(q, results) : _categories()),
      ],
    );
  }

  Widget _results(String q, List<HelpPost> results) {
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
          results.length == 1
              ? '1 result for “{query}”'.trf({'query': q})
              : '{count} results for “{query}”'.trf({'count': results.length, 'query': q}),
          style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
      const SizedBox(height: 16),
      if (results.isEmpty)
        HelpEmptyBox(message: 'No articles match that search yet.'.tr)
      else
        HelpListBox(children: [
          for (final (i, p) in results.indexed)
            HelpPostRow(post: p, divider: i < results.length - 1, onTap: () => supportPush(context, _postPath(p.id))),
        ]),
    ]);
  }

  Widget _categories() {
    final cols = twColumns(context, base: 1, sm: 2, lg: 3);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _h2(context, 'Browse by area'.tr),
      const SizedBox(height: 24),
      if (!loading && categories.isEmpty)
        HelpEmptyBox(message: 'No help areas published yet.'.tr)
      else
        _Grid(
          cols: cols,
          children: loading
              ? [for (var i = 0; i < 3; i++) const _CategorySkeleton()]
              : [
                  for (final c in categories)
                    _CategoryCard(category: c, onTap: () => supportPush(context, _categoryPath(c.id))),
                ],
        ),
    ]);
  }
}

class _CategorySkeleton extends StatelessWidget {
  const _CategorySkeleton();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: const Column(children: [
        SupportSkeleton(width: 48, height: 48, radius: 8),
        SizedBox(height: 16),
        SupportSkeleton(width: 128, height: 16),
        SizedBox(height: 16),
        SupportSkeleton(width: 96, height: 12),
      ]),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category, required this.onTap});

  final HelpCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final name = helpCategoryLabel(category);
    final count = category.posts.length;
    final updated = _lastUpdate(category.latestUpdatedAt);
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hover ? (dark ? Tw.primary600 : AppColors.primary300) : (dark ? AppColors.darkBorder : Tw.gray200),
          ),
          boxShadow: hover ? Tw.shadowMd : null,
        ),
        child: Column(children: [
          HelpCategoryIcon(name: name, icon: category.icon),
          const SizedBox(height: 16),
          Text(name,
              textAlign: TextAlign.center,
              style: twText(14,
                  weight: FontWeight.w700,
                  color: hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.white : Tw.gray900))),
          if (category.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(category.description,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5)),
          ],
          const SizedBox(height: 8),
          Text('${_articleCount(count)}$updated',
              textAlign: TextAlign.center, style: twText(11, color: dark ? Tw.gray500 : Tw.gray400, lineHeight: 16)),
        ]),
      ),
    );
  }
}

// ── /help-center/category/:id ────────────────────────────────────────────────

/// help-center/category/[id]/page.jsx: what the category covers on the left,
/// its articles on the right, with a search scoped to it.
class HelpCenterCategoryScreen extends ConsumerStatefulWidget {
  const HelpCenterCategoryScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<HelpCenterCategoryScreen> createState() => _HelpCenterCategoryScreenState();
}

/// Shown when the API has no description of its own for the category.
const helpCategoryFallbackDescription =
    /*tr*/ 'Woxelo provides everything you need to build, manage, and optimize your online presence. '
    'Here you will find step-by-step guides covering website creation, editing, design '
    'customization, integrations, performance tools, and troubleshooting.';

class _HelpCenterCategoryScreenState extends ConsumerState<HelpCenterCategoryScreen> with _HelpCenterData {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final category = categories.where((c) => c.id == widget.id).firstOrNull;
    final categoryPosts = posts.where((p) => p.categoryId == widget.id).toList();
    final q = _search.text;
    final filtered = q.trim().isEmpty ? categoryPosts : categoryPosts.where((p) => p.matches(q)).toList();
    final name = helpCategoryLabel(category);
    final big = MediaQuery.sizeOf(context).width >= 640;
    final wide = MediaQuery.sizeOf(context).width >= 1024;
    final updated = _lastUpdate(category?.latestUpdatedAt ?? '');

    final aside = Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: loading
          ? const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SupportSkeleton(width: 48, height: 48, radius: 8),
              SizedBox(height: 12),
              SupportSkeleton(width: 128, height: 16),
              SizedBox(height: 12),
              SupportSkeleton(height: 12),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              HelpCategoryIcon(name: name, icon: category?.icon ?? ''),
              const SizedBox(height: 16),
              Text(name, style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.only(top: 16),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(LucideIcons.info, size: 14, color: Tw.primary500),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (category?.description ?? '').isNotEmpty ? category!.description : helpCategoryFallbackDescription.tr,
                      style: twText(11, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 17.9),
                    ),
                  ),
                ]),
              ),
            ]),
    );

    final Widget list;
    if (loading) {
      list = Column(children: [for (var i = 0; i < 5; i++) const _PostSkeleton()]);
    } else if (filtered.isEmpty) {
      list = Padding(
        padding: const EdgeInsets.symmetric(vertical: 80, horizontal: 16),
        child: Column(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? AppColors.darkPage : Tw.gray100),
            child: const Icon(LucideIcons.fileText, size: 20, color: Tw.gray400),
          ),
          const SizedBox(height: 12),
          Text(q.isNotEmpty ? 'No articles match that search.'.tr : 'No articles in this area yet.'.tr,
              textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.gray500 : Tw.gray400)),
        ]),
      );
    } else {
      list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, p) in filtered.indexed)
          HelpPostRow(
            post: p,
            chevron: true,
            cardBackground: false,
            divider: i < filtered.length - 1,
            onTap: () => supportPush(context, _postPath(p.id)),
          ),
      ]);
    }
    final articles = HelpListBox(filled: true, children: [list]);

    return SupportPageShell(
      backFallback: '/help-center',
      children: [
        SupportContainer(
          child: Padding(
            padding: EdgeInsets.only(top: big ? 56 : 40),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SupportPill(label: 'Help Center'.tr, onTap: () => supportPush(context, '/help-center')),
              const SizedBox(height: 24),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 672),
                child: _h1(context, loading ? 'Loading…'.tr : name, big: 36, small: 30),
              ),
              const SizedBox(height: 16),
              Text('${_articleCount(categoryPosts.length)}$updated',
                  style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
              const SizedBox(height: 28),
              HelpSearchBar(controller: _search, onChanged: (_) => setState(() {})),
            ]),
          ),
        ),
        if (error != null) HelpErrorBox(message: error!),
        const SizedBox(height: 40),
        SupportContainer(
          child: wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 288, child: aside),
                  const SizedBox(width: 20),
                  Expanded(child: articles),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [aside, const SizedBox(height: 20), articles]),
        ),
      ],
    );
  }
}

class _PostSkeleton extends StatelessWidget {
  const _PostSkeleton();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100))),
      child: Row(children: [
        const SupportSkeleton(width: 32, height: 32, radius: 8),
        const SizedBox(width: 16),
        Expanded(
          child: LayoutBuilder(
            builder: (_, c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SupportSkeleton(width: c.maxWidth * .75, height: 16),
              const SizedBox(height: 8),
              SupportSkeleton(width: c.maxWidth / 3, height: 12),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ── /help-center/post/:id ────────────────────────────────────────────────────

/// help-center/post/[id]/page.jsx: one article, its tags, and up to six
/// related articles from the same category.
class HelpCenterPostScreen extends ConsumerStatefulWidget {
  const HelpCenterPostScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<HelpCenterPostScreen> createState() => _HelpCenterPostScreenState();
}

class _HelpCenterPostScreenState extends ConsumerState<HelpCenterPostScreen> {
  HelpPost? _post;
  List<HelpPost> _related = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(HelpCenterPostScreen old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _load();
  }

  /// Called from initState / didUpdateWidget, where the next build is
  /// already coming, so the flags are set without setState.
  Future<void> _load() async {
    final id = widget.id;
    _loading = true;
    _error = null;
    final api = ref.read(helpCenterApiProvider);
    // Both at once; the list only feeds "Related articles", so its failure is
    // silent.
    final allFuture = api.fetchPosts().then<List<HelpPost>?>((v) => v, onError: (Object _) => null);
    try {
      final post = await api.fetchPostById(id);
      final all = await allFuture;
      if (!mounted || id != widget.id) return;
      setState(() {
        _post = post;
        if (all != null) {
          _related = all.where((p) => p.categoryId == post.categoryId && p.id != id).take(6).toList();
        }
        _loading = false;
      });
    } catch (e) {
      await allFuture;
      if (!mounted || id != widget.id) return;
      setState(() {
        _error = helpErrorMessage(e, 'Failed to load article.'.tr);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    if (_error != null) {
      return SupportPageShell(
        backFallback: '/help-center',
        children: [
          SupportContainer(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 96),
              child: Column(children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
                  ),
                  child: const Icon(LucideIcons.fileText, size: 24, color: Tw.red500),
                ),
                const SizedBox(height: 16),
                Text(_error!,
                    textAlign: TextAlign.center,
                    style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
                const SizedBox(height: 16),
                Hoverable(
                  onTap: () => supportPush(context, '/help-center'),
                  builder: (hover) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: hover ? Tw.primary700 : Tw.primary600,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('Back to Help Center'.tr, style: twText(14, weight: FontWeight.w600, color: Colors.white)),
                  ),
                ),
              ]),
            ),
          ),
        ],
      );
    }

    final post = _post;
    if (_loading || post == null) {
      return const SupportPageShell(
        backFallback: '/help-center',
        children: [
          SupportContainer(
            child: Padding(
              padding: EdgeInsets.only(top: 56),
              child: _ArticleSkeleton(),
            ),
          ),
        ],
      );
    }

    final tags = post.tagList;
    final big = MediaQuery.sizeOf(context).width >= 640;
    final relCols = twColumns(context, base: 1, sm: 2);
    return SupportPageShell(
      backFallback: '/help-center',
      children: [
        // ── Header ──
        SupportContainer(
          child: Padding(
            padding: EdgeInsets.only(top: big ? 56 : 40),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SupportPill(label: 'Help Center'.tr, onTap: () => supportPush(context, '/help-center')),
              const SizedBox(height: 24),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 768),
                child: _h1(context, post.title, big: 36, small: 30, leading: 1.15),
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('Last updated {when}'.trf({'when': helpMonthsAgo(post.updatedAt)}),
                    style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
                for (final t in tags.take(4))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(
                      color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(t,
                        style: twText(10, weight: FontWeight.w500, color: dark ? Tw.primary400 : Tw.primary600, lineHeight: 15)),
                  ),
              ]),
            ]),
          ),
        ),

        // ── Body ──
        const SizedBox(height: 32),
        SupportContainer(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: dark ? AppColors.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (post.imageUrl.isNotEmpty)
                Image.network(
                  post.imageUrl,
                  fit: BoxFit.cover,
                  semanticLabel: post.title,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: big ? 40 : 24, vertical: 36),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 768),
                      child: HelpArticleBody(html: post.description),
                    ),
                  ),
                  if (tags.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 48),
                      padding: const EdgeInsets.only(top: 32),
                      decoration:
                          BoxDecoration(border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100))),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('TAGS'.tr,
                            style: twText(11, weight: FontWeight.w600, color: dark ? Tw.gray500 : Tw.gray400)
                                .copyWith(letterSpacing: .55)),
                        const SizedBox(height: 12),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final t in tags)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              decoration: BoxDecoration(
                                color: dark ? AppColors.darkPage : Tw.gray100,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text('#$t', style: twText(12, color: dark ? Tw.gray400 : Tw.gray600)),
                            ),
                        ]),
                      ]),
                    ),
                ]),
              ),
            ]),
          ),
        ),

        // ── Related ──
        if (_related.isNotEmpty) ...[
          const SizedBox(height: 48),
          SupportContainer(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _h2(context, 'Related articles'.tr),
              const SizedBox(height: 20),
              _Grid(cols: relCols, children: [
                for (final r in _related) _RelatedCard(post: r, onTap: () => supportPush(context, _postPath(r.id))),
              ]),
            ]),
          ),
        ],

        // ── Back to the index ──
        const SizedBox(height: 40),
        SupportContainer(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Hoverable(
              onTap: () => supportPush(context, '/help-center'),
              builder: (hover) {
                final color = hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray500);
                return Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(LucideIcons.arrowLeft, size: 16, color: color),
                  const SizedBox(width: 8),
                  Text('All articles'.tr, style: twText(14, weight: FontWeight.w500, color: color)),
                ]);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ArticleSkeleton extends StatelessWidget {
  const _ArticleSkeleton();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SupportSkeleton(width: 128, height: 16),
          const SizedBox(height: 16),
          SupportSkeleton(width: c.maxWidth * .75, height: 40),
          const SizedBox(height: 16),
          const SupportSkeleton(height: 256, radius: 12),
        ]),
      );
}

class _RelatedCard extends StatelessWidget {
  const _RelatedCard({required this.post, required this.onTap});

  final HelpPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hover ? (dark ? Tw.primary600 : AppColors.primary300) : (dark ? AppColors.darkBorder : Tw.gray200),
          ),
          boxShadow: hover ? Tw.shadowMd : null,
        ),
        child: Row(children: [
          const HelpFileBadge(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(post.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14,
                      weight: FontWeight.w600,
                      color: hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.white : Tw.gray900))),
              const SizedBox(height: 2),
              Text('Last update {when}'.trf({'when': helpMonthsAgo(post.updatedAt)}),
                  style: twText(11, color: dark ? Tw.gray500 : Tw.gray400, lineHeight: 16)),
            ]),
          ),
          const SizedBox(width: 12),
          AnimatedSlide(
            duration: const Duration(milliseconds: 150),
            offset: Offset(hover ? .125 : 0, 0),
            child: Icon(LucideIcons.arrowRight, size: 16, color: hover ? Tw.primary500 : Tw.gray300),
          ),
        ]),
      ),
    );
  }
}
