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
import 'category_dialog.dart';
import 'real_estate_api.dart';
import 'real_estate_listings_screen.dart' show webDate;
import 'real_estate_widgets.dart';

/// (AdvancedFeatures)/real-estate-categories/page.jsx — route /real-estate-categories.
class RealEstateCategoriesScreen extends ConsumerStatefulWidget {
  const RealEstateCategoriesScreen({super.key});

  @override
  ConsumerState<RealEstateCategoriesScreen> createState() => _RealEstateCategoriesScreenState();
}

/// The page's `normalize(cat)`.
Map<String, dynamic> normalizeCategory(Map<String, dynamic> cat) => {
      'id': cat['id'],
      'name': truthy(cat['name']) ? '${cat['name']}' : 'Unnamed'.tr,
      'description': jsStr(cat['description']),
      'project_id': truthy(cat['project_id']) ? '${cat['project_id']}' : '—',
      'status': cat['status'] == 'Published' || cat['status'] == 'published' ? 'Published' : 'Pending',
      'dateCreated': webDate(cat['created_at']),
      'raw': cat,
    };

class _RealEstateCategoriesScreenState extends ConsumerState<RealEstateCategoriesScreen> {
  String _statusFilter = 'All';
  Object? _deletingId;

  RealEstateCategoriesController get _notifier => ref.read(realEstateCategoriesProvider.notifier);

  void _openModal([Map<String, dynamic>? category]) => showRealEstateCategoryDialog(
        context,
        edit: category == null ? null : category['raw'] as Map<String, dynamic>,
        onCreated: _notifier.added,
        onUpdated: _notifier.updated,
      );

  Future<void> _delete(Map<String, dynamic> category) async {
    String? failure;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete category'.tr,
      message:
          'This will permanently delete {name}. Listings in it will not be deleted. This action cannot be undone.'.trf({'name': category['name']}),
      confirmLabel: 'Delete category'.tr,
      danger: true,
      onConfirm: () async {
        setState(() => _deletingId = category['id']);
        try {
          await ref.read(realEstateApiProvider).deleteCategory(category['id']);
        } on ApiException catch (e) {
          failure = e.message;
        } catch (_) {
          failure = 'Something went wrong'.tr;
        } finally {
          if (mounted) setState(() => _deletingId = null);
        }
      },
    );
    if (!confirmed || !mounted) return;
    if (failure != null) {
      showToast(context, failure!, error: true);
    } else {
      showToast(context, 'Category deleted successfully!'.tr);
      _notifier.remove(category['id']);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(realEstateCategoriesProvider);
    final loading = async.isLoading;
    final data = async.value ?? const RealEstateList();
    final categories = data.rows.map(normalizeCategory).toList();
    final published = categories.where((c) => c['status'] == 'Published').length;
    final pending = categories.where((c) => c['status'] == 'Pending').length;

    final stats = [
      ReStat(
        title: 'Total Categories'.tr,
        value: '${categories.length}',
        icon: (c) => Icon(LucideIcons.building2, size: 24, color: c),
        tone: statPurple,
      ),
      ReStat(title: 'Published'.tr, value: '$published', icon: (c) => SvgGlyph(ReGlyphs.check, color: c), tone: statTeal),
      ReStat(title: 'Pending'.tr, value: '$pending', icon: (c) => SvgGlyph(ReGlyphs.alert, color: c), tone: statOrange),
      ReStat(title: 'Total Listings'.tr, value: '0', icon: (c) => SvgGlyph(ReGlyphs.home, color: c), tone: statBlue),
    ];

    final items = [
      for (final (i, c) in categories.where((c) => _statusFilter == 'All' || c['status'] == _statusFilter).indexed)
        ContentItem(
          id: c['id'] ?? 'category-$i',
          title: c['name'] as String,
          subtitle: c['project_id'] != '—' ? 'Project {id}'.trf({'id': c['project_id']}) : null,
          excerpt: (c['description'] as String).isEmpty ? null : c['description'] as String,
          icon: LucideIcons.building2,
          status: c['status'] as String,
          date: c['dateCreated'] as String,
          actions: [
            ContentAction(label: 'Edit category'.tr, icon: LucideIcons.pencil, onTap: () => _openModal(c)),
            ContentAction(
              label: 'Delete category'.tr,
              icon: LucideIcons.trash2,
              danger: true,
              busy: _deletingId != null && '$_deletingId' == '${c['id']}',
              onTap: () => _delete(c),
            ),
          ],
          raw: c,
        ),
    ];

    return PageFrame(children: [
      RePageHeader(
        crumbs: [Crumb('Real Estate Categories'.tr)],
        title: 'Real Estate Categories'.tr,
        subtitle:
            'Organize and Filter Properties with Ease: Group listings by type, location, and price to help buyers and renters find the perfect property effortlessly.'.tr,
        secondary: ReHeaderButton(
          label: 'Real Estate Management'.tr,
          icon: LucideIcons.list,
          onTap: () => context.go('/real-estate-management'),
        ),
        primary: ReHeaderButton(
          label: 'Create Category'.tr,
          icon: LucideIcons.plus,
          horizontalPadding: 16,
          onTap: _openModal,
        ),
      ),
      ReStatGrid(children: [for (final s in stats) ReStatCard(stat: s, verticalPadding: 40)]),
      const SizedBox(height: 24),
      ContentCollection(
        variant: ContentVariant.compact,
        items: items,
        loading: loading,
        filters: [
          ContentFilter(
            key: 'status',
            value: _statusFilter,
            onChanged: (v) => setState(() => _statusFilter = v),
            options: [
              FilterOption(label: 'All'.tr, value: 'All', count: categories.length),
              FilterOption(label: 'Published'.tr, value: 'Published', count: published),
              FilterOption(label: 'Pending'.tr, value: 'Pending', count: pending),
            ],
          ),
        ],
        onClearFilters: () => setState(() => _statusFilter = 'All'),
        onOpen: (item) => _openModal(item.raw as Map<String, dynamic>),
        searchPlaceholder: 'Search categories…'.tr,
        perPage: 12,
        emptyState: EmptyState(
          icon: LucideIcons.building2,
          title: 'No categories yet'.tr,
          description:
              'Group your listings by type, location or price so buyers and renters can narrow down what they want.'.tr,
          action: EmptyAction(label: 'Create Category'.tr, icon: LucideIcons.plus, onTap: _openModal),
        ),
      ),
      if (data.error != null && !loading) ReLoadError(data.error!),
    ]);
  }
}
