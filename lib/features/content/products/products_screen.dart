import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, showConfirmDialog;
import '../../shell/page_frame.dart';
import '../widgets/content_collection.dart';
import 'add_product_dialog.dart';
import 'product_widgets.dart';
import 'products_data.dart';

/// `toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric' })`.
String webDate(Object? createdAt) {
  if (!truthy(createdAt)) return '—';
  final d = DateTime.tryParse('$createdAt');
  return d == null ? 'Invalid Date'.tr : DateFormat('MMM d, y').format(d.toLocal());
}

/// `Number(x).toLocaleString()`.
String webNumber(Object? v) {
  final n = v is num ? v : num.tryParse('$v'.trim());
  return n == null ? 'NaN' : NumberFormat('#,##0.###', 'en_US').format(n);
}

/// page.jsx's LABEL_TONE.
const _labelTone = {
  'featured': ChipTone.purple,
  'new': ChipTone.info,
  'sale': ChipTone.danger,
  'best seller': ChipTone.warning,
  'trending': ChipTone.brand,
};

/// The `normalized` product row the web page builds from the API record.
class ProductRow {
  ProductRow(this.raw)
      : id = raw['id'],
        name = truthy(raw['name']) ? '${raw['name']}' : 'Untitled'.tr,
        image = truthy(raw['feature_image_url']) ? '${raw['feature_image_url']}' : '',
        description = truthy(raw['description']) ? '${raw['description']}' : null,
        sku = truthy(raw['sku']) ? '${raw['sku']}' : '—',
        price = truthy(raw['base_price']) ? webNumber(raw['base_price']) : '0',
        discount = truthy(raw['discount_price']) ? webNumber(raw['discount_price']) : null,
        currency = truthy(raw['currrency']) ? '${raw['currrency']}' : 'USD',
        label = truthy(raw['productlabel']) ? '${raw['productlabel']}' : '—',
        sizes = truthy(raw['product_sizes'])
            ? '${raw['product_sizes']}'
            : (truthy(raw['sizes']) ? '${raw['sizes']}' : '—'),
        tags = truthy(raw['tags']) ? '${raw['tags']}' : '—',
        status = truthy(raw['status']) ? '${raw['status']}' : 'Pending',
        dateCreated = webDate(raw['created_at']);

  final Json raw;
  final Object? id;
  final String name;
  final String image;
  final String? description;
  final String sku;
  final String price;
  final String? discount;
  final String currency;
  final String label;
  final String sizes;
  final String tags;
  final String status;
  final String dateCreated;
}

/// product-management/page.jsx — route /product-management.
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  String _status = 'All';
  String _label = 'All';
  Object? _deletingId;

  void _openModal([Json? product]) => showAddProductDialog(
        context,
        editProduct: product,
        onSaved: () => ref.read(productsProvider.notifier).load(),
      );

  Future<void> _delete(ProductRow product) async {
    await showConfirmDialog(
      context,
      title: 'Delete product'.tr,
      message: 'This will permanently delete {name}. This action cannot be undone.'.trf({'name': product.name}),
      confirmLabel: 'Delete product'.tr,
      onConfirm: () async {
        setState(() => _deletingId = product.id);
        try {
          await ref.read(productsProvider.notifier).delete(product.id!);
          if (mounted) showToast(context, 'Product deleted successfully!'.tr);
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
    final state = ref.watch(productsProvider);
    final products = state.rows.map(ProductRow.new).toList();
    final total = state.total != 0 ? state.total : products.length;
    final activeCount = products.where((p) => p.status == 'Published').length;

    final filtered = products
        .where((p) => (_status == 'All' || p.status == _status) && (_label == 'All' || p.label == _label))
        .toList();

    final items = [
      for (final p in filtered)
        ContentItem(
          id: p.id ?? p.name,
          raw: p,
          title: p.name,
          subtitle: p.sku != '—' ? 'SKU {sku}'.trf({'sku': p.sku}) : null,
          excerpt: p.description,
          image: p.image,
          placeholderIcon: LucideIcons.package,
          status: p.status,
          badges: p.label != '—' ? [ContentChip(p.label, _labelTone[p.label.toLowerCase()] ?? ChipTone.neutral)] : const [],
          meta: [
            if (p.sizes != '—') ContentMeta(p.sizes, LucideIcons.ruler),
            if (p.tags != '—') ContentMeta(p.tags.split(',').take(2).join(', '), LucideIcons.tag),
          ],
          price: ContentPrice('${p.currency} ${p.discount ?? p.price}', p.discount != null ? '${p.currency} ${p.price}' : null),
          date: p.dateCreated,
          actions: [
            ContentAction(label: 'Edit product'.tr, icon: LucideIcons.pencil, onTap: () => _openModal(p.raw)),
            ContentAction(
              label: 'Delete product'.tr,
              icon: LucideIcons.trash2,
              danger: true,
              busy: _deletingId != null && '$_deletingId' == '${p.id}',
              onTap: () => _delete(p),
            ),
          ],
        ),
    ];

    return PageFrame(children: [
      ProductsPageHeader(
        crumb: 'Product Management'.tr,
        title: 'Product Management'.tr,
        subtitle: 'Seamlessly Add, Edit, and Showcase Products Across Your Store'.tr,
        subtitleLight: Tw.gray700,
        secondaryLabel: 'Product Categories'.tr,
        secondaryText: Tw.primary700,
        onSecondary: () => context.go('/products-categories'),
        primaryLabel: 'Add Product'.tr,
        onPrimary: () => _openModal(),
      ),
      if (state.loading)
        const StatsShimmer()
      else
        StatsGrid(children: [
          for (final s in [
            StatData('Products'.tr, '$total', StatIcons.box, StatTone.purple),
            StatData('Published'.tr, '$activeCount', StatIcons.check, StatTone.teal),
            StatData('Revenue'.tr, '0.00', StatIcons.dollar, StatTone.orange),
            StatData('Customers'.tr, '0', StatIcons.person, StatTone.blue50),
          ])
            StatCard(data: s),
        ]),
      const SizedBox(height: 24),
      ContentCollection(
        items: items,
        loading: state.loading,
        perPage: 8,
        searchPlaceholder: 'Search products by name or SKU…'.tr,
        onOpen: (item) => _openModal((item.raw as ProductRow).raw),
        onClearFilters: () => setState(() {
          _status = 'All';
          _label = 'All';
        }),
        filters: [
          ContentFilter(
            key: 'status',
            value: _status,
            onChanged: (v) => setState(() => _status = v),
            options: [
              FilterOption(value: 'All', label: 'All'.tr, count: products.length),
              FilterOption(value: 'Published', label: 'Published'.tr, count: activeCount),
              FilterOption(value: 'Pending', label: 'Pending'.tr, count: products.where((p) => p.status == 'Pending').length),
            ],
          ),
          ContentFilter(
            key: 'label',
            value: _label,
            onChanged: (v) => setState(() => _label = v),
            options: [
              FilterOption(value: 'All', label: 'Any label'.tr),
              FilterOption(value: 'Featured', label: 'Featured'.tr),
              FilterOption(value: 'New', label: 'New'.tr),
              FilterOption(value: 'Sale', label: 'Sale'.tr),
            ],
          ),
        ],
        emptyState: EmptyState(
          icon: LucideIcons.package,
          title: 'No products yet'.tr,
          description:
              'Add your first product with a photo, price and description, and it will show up across your store.'.tr,
          action: EmptyAction(label: 'Add Product'.tr, icon: LucideIcons.plus, onTap: () => _openModal()),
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
