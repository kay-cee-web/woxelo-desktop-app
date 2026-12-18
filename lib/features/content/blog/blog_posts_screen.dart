import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, showConfirmDialog, twText;
import '../../shell/page_frame.dart';
import '../widgets/content_collection.dart';
import 'blog_api.dart';
import 'blog_post_dialog.dart';

/// (AdvancedFeatures)/blog-post-management/page.jsx.
class BlogPostsScreen extends ConsumerStatefulWidget {
  const BlogPostsScreen({super.key});

  @override
  ConsumerState<BlogPostsScreen> createState() => _BlogPostsScreenState();
}

class _BlogPostsScreenState extends ConsumerState<BlogPostsScreen> {
  String _statusFilter = 'All Status';
  String _projectTypeFilter = 'All Types';
  Object? _deletingId;

  Future<void> _openCreate() => _openEditor(null);

  Future<void> _openEditor(BlogPost? post) async {
    final saved = await showBlogPostDialog(context, editing: post);
    if (saved == null || !mounted) return;
    final notifier = ref.read(blogPostsProvider.notifier);
    if (post == null) {
      notifier.added(saved);
      showToast(context, 'Blog post created successfully!'.tr);
    } else {
      notifier.updated(saved);
      showToast(context, 'Blog post updated successfully!'.tr);
    }
  }

  Future<void> _confirmDelete(BlogPost post) async {
    await showConfirmDialog(
      context,
      title: 'Delete blog post'.tr,
      message: 'This will permanently delete {title}. This action cannot be undone.'.trf({'title': post.title}),
      confirmLabel: 'Delete post'.tr,
      onConfirm: () async {
        setState(() => _deletingId = post.id);
        try {
          await ref.read(blogApiProvider).deletePost(post.id!);
          ref.read(blogPostsProvider.notifier).removed(post.id);
          if (mounted) showToast(context, 'Blog post deleted successfully!'.tr);
        } on ApiException catch (e) {
          if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to delete blog post'.tr, error: true);
        } finally {
          if (mounted) setState(() => _deletingId = null);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(blogPostsProvider, (_, next) {
      if (next is AsyncError && !next.isLoading) {
        final e = next.error;
        showToast(context, e is ApiException && e.message.isNotEmpty ? e.message : 'Failed to load blog posts'.tr,
            error: true);
      }
    });
    final async = ref.watch(blogPostsProvider);
    final posts = async.value ?? const <BlogPost>[];
    final loading = async.isLoading;

    final filtered = posts.where((p) {
      final statusMatch = _statusFilter == 'All Status' || p.status == _statusFilter;
      final typeMatch = _projectTypeFilter == 'All Types' || p.projectType.toLowerCase() == _projectTypeFilter.toLowerCase();
      return statusMatch && typeMatch;
    }).toList();

    final items = [
      for (final post in filtered)
        ContentItem(
          id: post.id ?? post.hashCode,
          raw: post,
          title: post.title,
          excerpt: post.descriptionPreview.isNotEmpty
              ? post.descriptionPreview
              : (post.contentPreview.isNotEmpty ? post.contentPreview : null),
          image: post.image.isEmpty ? null : post.image,
          status: post.status,
          badges: post.label.isNotEmpty ? [ContentChip(post.label)] : const [],
          date: post.dateCreated,
          actions: [
            ContentAction(label: 'Edit post'.tr, icon: LucideIcons.pencil, onTap: () => _openEditor(post)),
            ContentAction(
              label: 'Delete post'.tr,
              icon: LucideIcons.trash2,
              danger: true,
              busy: _deletingId != null && '$_deletingId' == '${post.id}',
              onTap: () => _confirmDelete(post),
            ),
          ],
        ),
    ];

    return PageFrame(children: [
      _Header(
        onCategories: () => context.go('/blog-post-categories'),
        onCreate: _openCreate,
      ),
      _StatsRow(cards: [
        _StatCard('Total Blogs'.tr, '${filtered.length}', Icons.assessment, _Tone.purple),
        _StatCard('Published Blogs'.tr, '${filtered.where((p) => p.status == 'Published').length}', Icons.check, _Tone.teal),
        _StatCard('Draft Blogs'.tr, '${filtered.where((p) => p.status == 'Draft').length}', Icons.edit, _Tone.orange),
        _StatCard('Comments'.tr, '0', Icons.comment, _Tone.blue),
      ]),
      const SizedBox(height: 24),
      ContentCollection(
        items: items,
        loading: loading,
        filters: [
          ContentFilter(
            key: 'status',
            value: _statusFilter,
            onChanged: (v) => setState(() => _statusFilter = v),
            options: [
              FilterOption(label: 'All'.tr, value: 'All Status', count: posts.length),
              FilterOption(label: 'Published'.tr, value: 'Published', count: posts.where((p) => p.status == 'Published').length),
              FilterOption(label: 'Draft'.tr, value: 'Draft', count: posts.where((p) => p.status == 'Draft').length),
            ],
          ),
          ContentFilter(
            key: 'project_type',
            value: _projectTypeFilter,
            onChanged: (v) => setState(() => _projectTypeFilter = v),
            options: [
              FilterOption(label: 'All types'.tr, value: 'All Types'),
              FilterOption(label: 'Website'.tr, value: 'Website'),
              FilterOption(label: 'Mobile App'.tr, value: 'Mobile App'),
            ],
          ),
        ],
        onClearFilters: () => setState(() {
          _statusFilter = 'All Status';
          _projectTypeFilter = 'All Types';
        }),
        onOpen: (item) => _openEditor(item.raw! as BlogPost),
        searchPlaceholder: 'Search posts by title or content…'.tr,
        perPage: 8,
        emptyState: EmptyState(
          icon: LucideIcons.fileText,
          title: 'No blog posts yet'.tr,
          description:
              'Publish your first post to start building an audience — write it yourself or let the AI draft it for you.'.tr,
          action: EmptyAction(label: 'Create Blog Post'.tr, icon: LucideIcons.squarePen, onTap: _openCreate),
        ),
      ),
      const SizedBox(height: 24),
    ]);
  }
}

/// The page header. Same as ContentPageHeader except the primary button,
/// which on this page is `bg-primary-600 hover:bg-primary-700` (blue → navy).
class _Header extends StatelessWidget {
  const _Header({required this.onCategories, required this.onCreate});

  final VoidCallback onCategories;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 48),
      child: PhoneStack(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Breadcrumb(items: [Crumb('Blog Post Management'.tr)]),
            Text('Blog Post Management'.tr,
                style: TextStyle(
                    fontSize: 30, height: 36 / 30, fontWeight: FontWeight.w700, color: dark ? Colors.white : AppColors.gray900)),
            const SizedBox(height: 4),
            Text('Efficiently Create, Organize, and Publish Content to Engage Your Audience and Drive Traffic'.tr,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: dark ? AppColors.gray400 : AppColors.gray800)),
          ]),
        ),
        const SizedBox(width: 16),
        Wrap(spacing: 12, runSpacing: 8, children: [
          _HeaderPill(label: 'Blog Post Categories'.tr, icon: LucideIcons.list, primary: false, onTap: onCategories),
          _HeaderPill(label: 'Create Blog Post'.tr, icon: LucideIcons.squarePen, primary: true, onTap: onCreate),
        ]),
      ]),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({required this.label, required this.icon, required this.primary, required this.onTap});

  final String label;
  final IconData icon;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) {
        final Color bg;
        final Color fg;
        if (primary) {
          bg = hover ? AppColors.primary700 : AppColors.primary;
          fg = Colors.white;
        } else {
          bg = hover
              ? (dark ? const Color(0x1A1D1D67) : AppColors.primary700)
              : (dark ? AppColors.darkCard : AppColors.primary50);
          fg = hover && !dark ? Colors.white : (dark ? AppColors.primary400 : AppColors.primary700);
        }
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            boxShadow: primary ? Tw.shadowLg : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 20, color: fg),
            const SizedBox(width: 8),
            Flexible(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg))),
          ]),
        );
      },
    );
  }
}

// ── Stats cards ──────────────────────────────────────────────────────────────

enum _Tone { purple, teal, orange, blue }

/// (bg light, bg dark /30, icon light 600, icon dark 400)
const _tones = {
  _Tone.purple: (Color(0xFFF3E8FF), Color(0x4D581C87), Color(0xFF9333EA), Color(0xFFC084FC)),
  _Tone.teal: (Color(0xFFCCFBF1), Color(0x4D134E4A), Color(0xFF0D9488), Color(0xFF2DD4BF)),
  _Tone.orange: (Color(0xFFFFEDD5), Color(0x4D7C2D12), Color(0xFFEA580C), Color(0xFFFB923C)),
  _Tone.blue: (Color(0xFFDBEAFE), Color(0x4D1E3A8A), Color(0xFF2563EB), Color(0xFF60A5FA)),
};

class _StatCard {
  const _StatCard(this.title, this.value, this.icon, this.tone);

  final String title;
  final String value;
  final IconData icon;
  final _Tone tone;
}

/// `grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6`.
class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.cards});

  final List<_StatCard> cards;

  @override
  Widget build(BuildContext context) {
    final cols = twColumns(context, md: 2, lg: 4);
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += cols) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 24));
      rows.add(Row(children: [
        for (var c = 0; c < cols; c++) ...[
          if (c > 0) const SizedBox(width: 24),
          Expanded(child: i + c < cards.length ? _StatTile(card: cards[i + c]) : const SizedBox()),
        ],
      ]));
    }
    return Column(children: rows);
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.card});

  final _StatCard card;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (bgLight, bgDark, fgLight, fgDark) = _tones[card.tone]!;
    // cursor-pointer + hover:shadow, no click handler on the web either.
    return Hoverable(
      onTap: () {},
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? AppColors.darkBorder : AppColors.gray200),
          boxShadow: hover ? Tw.shadow : null,
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(card.title,
                  style: twText(14, weight: FontWeight.w600, color: dark ? AppColors.gray400 : AppColors.gray600)),
              const SizedBox(height: 4),
              Text(card.value,
                  style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Colors.white : AppColors.gray900)),
            ]),
          ),
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: dark ? bgDark : bgLight, borderRadius: BorderRadius.circular(8)),
            child: Icon(card.icon, size: 26, color: dark ? fgDark : fgLight),
          ),
        ]),
      ),
    );
  }
}
