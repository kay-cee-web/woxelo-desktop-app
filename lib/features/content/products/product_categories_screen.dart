import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, showConfirmDialog;
import '../../shell/page_frame.dart';
import '../widgets/content_collection.dart';
import 'add_category_dialog.dart';
import 'product_widgets.dart';
import 'products_data.dart';
import 'products_screen.dart' show webDate;

/// The `normalize(cat)` row of products-categories/page.jsx.
class CategoryRow {
  CategoryRow(this.raw)
      : id = raw['id'],
        name = truthy(raw['name']) ? '${raw['name']}' : 'Unnamed Category'.tr,
        description = truthy(raw['description']) ? '${raw['description']}' : '',
        storeName = raw['project'] is Map && truthy((raw['project'] as Map)['name'])
            ? '${(raw['project'] as Map)['name']}'
            : 'Project {id}'.trf({'id': truthy(raw['project_id']) ? raw['project_id'] : '—'}),
        platformType = truthy(raw['platform_type']) ? '${raw['platform_type']}' : '—',
        status = truthy(raw['status']) ? '${raw['status']}' : 'Pending',
        dateCreated = webDate(raw['created_at']);

  final Json raw;
  final Object? id;
  final String name;
  final String description;
  final String storeName;
  final String platformType;
  final String status;
  final String dateCreated;
}

/// products-categories/page.jsx — route /products-categories.
class ProductCategoriesScreen extends ConsumerStatefulWidget {
  const ProductCategoriesScreen({super.key});

  @override
  ConsumerState<ProductCategoriesScreen> createState() => _ProductCategoriesScreenState();
}

class _ProductCategoriesScreenState extends ConsumerState<ProductCategoriesScreen> {
  String _status = 'All';
  String _platform = 'All';
  Object? _deletingId;

  void _openModal([Json? category]) {
    final notifier = ref.read(productCategoriesProvider.notifier);
    showAddCategoryDialog(
      context,
      editCategory: category,
      onCreated: notifier.prepend,
      onUpdated: notifier.replace,
    );
  }

  Future<void> _delete(CategoryRow category) async {
    await showConfirmDialog(
      context,
      title: 'Delete category'.tr,
      message: 'This will permanently delete {name}. Products in it will not be deleted. This action cannot be undone.'
          .trf({'name': category.name}),
      confirmLabel: 'Delete category'.tr,
      onConfirm: () async {
        setState(() => _deletingId = category.id);
        try {
          await ref.read(productCategoriesProvider.notifier).delete(category.id!);
          if (mounted) showToast(context, 'Category deleted successfully!'.tr);
        } on ApiException catch (e) {
          if (mounted) showToast(context, e.message, error: true);
        } catch (_) {
          if (mounted) showToast(context, 'Something went wrong'.tr, error: true);
        } finally {
          if (mounted) setState(() => _deletingId = null);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final state = ref.watch(productCategoriesProvider);
    final categories = state.rows.map(CategoryRow.new).toList();
    final published = categories.where((c) => c.status == 'Published').length;
    final pending = categories.where((c) => c.status == 'Pending').length;
    final platforms = categories.map((c) => c.platformType).where((p) => p != '—').toSet().length;

    final filtered = categories
        .where((c) => (_status == 'All' || c.status == _status) && (_platform == 'All' || c.platformType == _platform))
        .toList();

    final items = [
      for (final c in filtered)
        ContentItem(
          id: c.id ?? c.name,
          raw: c,
          title: c.name,
          subtitle: c.storeName,
          excerpt: c.description.isEmpty ? null : c.description,
          icon: LucideIcons.package,
          status: c.status,
          chips: c.platformType != '—' ? [ContentChip(c.platformType, ChipTone.brand)] : const [],
          date: c.dateCreated,
          actions: [
            ContentAction(label: 'Edit category'.tr, icon: LucideIcons.pencil, onTap: () => _openModal(c.raw)),
            ContentAction(
              label: 'Delete category'.tr,
              icon: LucideIcons.trash2,
              danger: true,
              busy: _deletingId != null && '$_deletingId' == '${c.id}',
              onTap: () => _delete(c),
            ),
          ],
        ),
    ];

    return PageFrame(children: [
      ProductsPageHeader(
        crumb: 'Products Categories'.tr,
        title: 'Product Categories'.tr,
        subtitle: "Organize and Manage Product Categories to Streamline Your Store's Structure".tr,
        subtitleLight: Tw.gray800,
        secondaryLabel: 'Product Management'.tr,
        secondaryText: Tw.primary600,
        onSecondary: () => context.go('/product-management'),
        primaryLabel: 'Add Category'.tr,
        onPrimary: () => _openModal(),
      ),
      StatsGrid(children: [
        for (final s in [
          StatData('Total Categories'.tr, '${categories.length}', StatIcons.box, StatTone.purple),
          StatData('Active Categories'.tr, '$published', StatIcons.check, StatTone.teal),
          StatData('Inactive Categories'.tr, '$pending', StatIcons.alert, StatTone.orange),
          StatData('Platform Types'.tr, '$platforms', StatIcons.lines, StatTone.blue100),
        ])
          StatCard(data: s, roundIcon: true),
      ]),
      const SizedBox(height: 24),
      ContentCollection(
        variant: ContentVariant.compact,
        items: items,
        loading: state.loading,
        perPage: 12,
        searchPlaceholder: 'Search categories…'.tr,
        onOpen: (item) => _openModal((item.raw as CategoryRow).raw),
        onClearFilters: () => setState(() {
          _status = 'All';
          _platform = 'All';
        }),
        filters: [
          ContentFilter(
            key: 'status',
            value: _status,
            onChanged: (v) => setState(() => _status = v),
            options: [
              FilterOption(value: 'All', label: 'All'.tr, count: categories.length),
              FilterOption(value: 'Published', label: 'Published'.tr, count: published),
              FilterOption(value: 'Pending', label: 'Pending'.tr, count: pending),
            ],
          ),
          ContentFilter(
            key: 'platformType',
            value: _platform,
            onChanged: (v) => setState(() => _platform = v),
            options: [
              FilterOption(value: 'All', label: 'Any platform'.tr),
              FilterOption(value: 'ecommerce', label: 'Ecommerce'.tr),
              FilterOption(value: 'realestate', label: 'Realestate'.tr),
            ],
          ),
        ],
        emptyState: EmptyState(
          icon: LucideIcons.package,
          title: 'No categories yet'.tr,
          description: 'Group your products into categories so shoppers can browse your store by section.'.tr,
          action: EmptyAction(label: 'Add Category'.tr, icon: LucideIcons.plus, onTap: () => _openModal()),
        ),
      ),
      if (state.error != null && !state.loading)
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Text(state.error!,
              style: TextStyle(fontSize: 14, height: 20 / 14, color: dark ? Tw.red400 : Tw.red600)),
        ),
    ]);
  }
}
