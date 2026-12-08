import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show showConfirmDialog;
import '../../shell/page_frame.dart';
import '../widgets/content_collection.dart';
import '../widgets/content_page_header.dart';
import 'blog_api.dart';
import 'blog_category_dialog.dart';

/// (AdvancedFeatures)/blog-post-categories/page.jsx.
class BlogCategoriesScreen extends ConsumerStatefulWidget {
  const BlogCategoriesScreen({super.key});

  @override
  ConsumerState<BlogCategoriesScreen> createState() => _BlogCategoriesScreenState();
}

class _BlogCategoriesScreenState extends ConsumerState<BlogCategoriesScreen> {
  String _statusFilter = 'All';
  Object? _deletingId;

  Future<void> _openCreate() => _openEditor(null);

  Future<void> _openEditor(BlogCategory? category) async {
    final saved = await showBlogCategoryDialog(context, editing: category);
    if (saved == null || !mounted) return;
    final notifier = ref.read(blogCategoriesProvider.notifier);
    if (category == null) {
      notifier.added(saved);
      showToast(context, 'Blog category created successfully!'.tr);
    } else {
      notifier.updated(saved);
      showToast(context, 'Blog category updated successfully!'.tr);
    }
  }

  Future<void> _confirmDelete(BlogCategory category) async {
    await showConfirmDialog(
      context,
      title: 'Delete category'.tr,
      message:
          'This will permanently delete {name}. Posts in it will not be deleted. This action cannot be undone.'
              .trf({'name': category.name}),
      confirmLabel: 'Delete category'.tr,
      onConfirm: () async {
        setState(() => _deletingId = category.id);
        try {
          await ref.read(blogApiProvider).deleteCategory(category.id!);
          ref.read(blogCategoriesProvider.notifier).removed(category.id);
          if (mounted) showToast(context, 'Category deleted successfully!'.tr);
        } on ApiException catch (e) {
          if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to delete category'.tr, error: true);
        } finally {
          if (mounted) setState(() => _deletingId = null);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(blogCategoriesProvider, (_, next) {
      if (next is AsyncError && !next.isLoading) {
        final e = next.error;
        showToast(context, e is ApiException && e.message.isNotEmpty ? e.message : 'Failed to load categories'.tr,
            error: true);
      }
    });
    final async = ref.watch(blogCategoriesProvider);
    final categories = async.value ?? const <BlogCategory>[];
    final filtered = categories.where((c) => _statusFilter == 'All' || c.status == _statusFilter).toList();

    final items = [
      for (final category in filtered)
        ContentItem(
          id: category.id ?? category.hashCode,
          raw: category,
          title: category.name,
          excerpt: category.description != '—' && category.description.isNotEmpty ? category.description : null,
          status: category.status,
          date: category.dateCreated,
          actions: [
            ContentAction(label: 'Edit category'.tr, icon: LucideIcons.pencil, onTap: () => _openEditor(category)),
            ContentAction(
              label: 'Delete category'.tr,
              icon: LucideIcons.trash2,
              danger: true,
              busy: _deletingId != null && '$_deletingId' == '${category.id}',
              onTap: () => _confirmDelete(category),
            ),
          ],
        ),
    ];

    return PageFrame(children: [
      ContentPageHeader(
        crumbs: [Crumb('Blog Post Categories'.tr)],
        title: 'Blog Post Categories'.tr,
        subtitle: 'Organize Your Blog Posts by Creating Categories to Improve Navigation and Content Discovery'.tr,
        secondary: PillButton(
          label: 'Blog Posts'.tr,
          icon: LucideIcons.list,
          onTap: () => context.go('/blog-post-management'),
        ),
        primary: PillButton(label: 'Create Category'.tr, icon: LucideIcons.squarePen, onTap: _openCreate),
      ),
      ContentCollection(
        variant: ContentVariant.compact,
        items: items,
        loading: async.isLoading,
        filters: [
          ContentFilter(
            key: 'status',
            value: _statusFilter,
            onChanged: (v) => setState(() => _statusFilter = v),
            options: [
              FilterOption(label: 'All'.tr, value: 'All', count: categories.length),
              FilterOption(
                  label: 'Published'.tr, value: 'Published', count: categories.where((c) => c.status == 'Published').length),
              FilterOption(label: 'Pending'.tr, value: 'Pending', count: categories.where((c) => c.status == 'Pending').length),
            ],
          ),
        ],
        onClearFilters: () => setState(() => _statusFilter = 'All'),
        onOpen: (item) => _openEditor(item.raw! as BlogCategory),
        searchPlaceholder: 'Search categories…'.tr,
        perPage: 12,
        emptyState: EmptyState(
          icon: LucideIcons.folderTree,
          title: 'No categories yet'.tr,
          description:
              'Group your posts into categories so readers can browse by topic instead of scrolling one long feed.'.tr,
          action: EmptyAction(label: 'Create Category'.tr, icon: LucideIcons.squarePen, onTap: _openCreate),
        ),
      ),
      const SizedBox(height: 24),
    ]);
  }
}
