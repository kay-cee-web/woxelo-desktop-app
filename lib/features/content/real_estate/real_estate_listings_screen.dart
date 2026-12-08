import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show showConfirmDialog;
import '../../shell/page_frame.dart';
import '../widgets/content_collection.dart';
import 'listing_dialog.dart';
import 'real_estate_api.dart';
import 'real_estate_widgets.dart';

/// (AdvancedFeatures)/real-estate-management/page.jsx — route /real-estate-management.
class RealEstateListingsScreen extends ConsumerStatefulWidget {
  const RealEstateListingsScreen({super.key});

  @override
  ConsumerState<RealEstateListingsScreen> createState() => _RealEstateListingsScreenState();
}

DateFormat get _dateFormat => DateFormat('MMM d, y'); // follows the chosen language
final _numberFormat = NumberFormat('#,##0.###', 'en_US');

/// `new Date(x).toLocaleDateString('en-US', { year, month: 'short', day })`.
String webDate(Object? createdAt) {
  if (!truthy(createdAt)) return '—';
  final d = DateTime.tryParse('$createdAt');
  return d == null ? 'Invalid Date'.tr : _dateFormat.format(d.toLocal());
}

/// The page's `normalize(p)`.
Map<String, dynamic> normalizeListing(Map<String, dynamic> p) {
  String dash(Object? v) => truthy(v) ? '$v' : '—';
  final priceNum = num.tryParse('${p['price']}'.trim());
  return {
    'id': p['id'],
    'title': '${p['title'] ?? ''}',
    'image': jsStr(p['image_url']),
    'price': truthy(p['price'])
        ? '${jsStr(p['price_currency'])} ${priceNum == null ? 'NaN' : _numberFormat.format(priceNum)}'
        : '—',
    'propertyType': dash(p['property_type']),
    'propertyStatus': dash(p['property_status']),
    'city': dash(p['city']),
    'country': dash(p['country']),
    'bedrooms': dash(p['bedrooms']),
    'bathrooms': dash(p['bathrooms']),
    'label': dash(p['label']),
    'status': p['status'] == 'Published' || p['status'] == 'published' ? 'Published' : 'Pending',
    'dateCreated': webDate(p['created_at']),
    'raw': p,
  };
}

const _labelDisplay = {
  'featured': (/*tr*/ 'Featured', ChipTone.warning),
  'new': (/*tr*/ 'New', ChipTone.success),
  'hot_deal': (/*tr*/ 'Hot Deal', ChipTone.danger),
  'for_sale': (/*tr*/ 'For Sale', ChipTone.info),
};

/// The property status as drawn: the known ones translated, any other
/// server value with its underscores turned to spaces, as on the web.
String _propertyStatusLabel(String status) => switch (status) {
      'for_sale' => 'for sale'.tr,
      'for_rent' => 'for rent'.tr,
      'sold' => 'sold'.tr,
      'under_contract' => 'under contract'.tr,
      _ => status.replaceAll('_', ' '),
    };

const _propertyStatusTone = {
  'for_sale': ChipTone.info,
  'for_rent': ChipTone.purple,
  'sold': ChipTone.danger,
};

class _RealEstateListingsScreenState extends ConsumerState<RealEstateListingsScreen> {
  String _statusFilter = 'All';
  String _propertyStatusFilter = 'All';
  Object? _deletingId;

  void _openModal([Map<String, dynamic>? listing]) => showRealEstateListingDialog(
        context,
        edit: listing,
        onSaved: () => ref.read(realEstateListingsProvider.notifier).reload(),
      );

  Future<void> _delete(Map<String, dynamic> listing) async {
    String? failure;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete listing'.tr,
      message: 'This will permanently delete {name}. This action cannot be undone.'.trf({'name': listing['title']}),
      confirmLabel: 'Delete listing'.tr,
      danger: true,
      onConfirm: () async {
        setState(() => _deletingId = listing['id']);
        try {
          await ref.read(realEstateApiProvider).deleteProperty(listing['id']);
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
      showToast(context, 'Listing deleted successfully!'.tr);
      ref.read(realEstateListingsProvider.notifier).remove(listing['id']);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(realEstateListingsProvider);
    final loading = async.isLoading;
    final data = async.value ?? const RealEstateList();
    final listings = data.rows.map(normalizeListing).toList();

    final total = data.total != 0 ? data.total : listings.length;
    final published = listings.where((l) => l['status'] == 'Published').length;
    final pending = listings.where((l) => l['status'] == 'Pending').length;

    final filtered = listings.where((l) {
      final statusMatch = _statusFilter == 'All' || l['status'] == _statusFilter;
      final propertyMatch = _propertyStatusFilter == 'All' || l['propertyStatus'] == _propertyStatusFilter;
      return statusMatch && propertyMatch;
    });

    final items = [
      for (final (i, l) in filtered.indexed) _item(i, l),
    ];

    final stats = [
      ReStat(title: 'Listings'.tr, value: '$total', icon: (c) => SvgGlyph(ReGlyphs.home, color: c), tone: statPurple),
      ReStat(title: 'Published'.tr, value: '$published', icon: (c) => SvgGlyph(ReGlyphs.check, color: c), tone: statTeal),
      ReStat(title: 'Leads'.tr, value: '0', icon: (c) => SvgGlyph(ReGlyphs.mail, color: c), tone: statOrange),
      ReStat(title: 'Reviews'.tr, value: '0', icon: (c) => SvgGlyph(ReGlyphs.star, color: c), tone: statBlue),
    ];

    return PageFrame(children: [
      RePageHeader(
        crumbs: [Crumb('Real Estate Management'.tr)],
        title: 'Real Estate Listing Management'.tr,
        subtitle:
            'Streamline Property Operations and Enhance Tenant Experiences: Manage listings, track maintenance, and optimize property performance with ease.'.tr,
        secondary: ReHeaderButton(
          label: 'Real Estate Listing Categories'.tr,
          icon: LucideIcons.list,
          onTap: () => context.go('/real-estate-categories'),
        ),
        primary: ReHeaderButton(
          label: 'Create Real Estate Listing'.tr,
          icon: LucideIcons.squarePen,
          onTap: _openModal,
        ),
      ),
      if (loading) const ReStatsShimmer() else ReStatGrid(children: [for (final s in stats) ReStatCard(stat: s)]),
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
              FilterOption(label: 'All'.tr, value: 'All', count: listings.length),
              FilterOption(label: 'Published'.tr, value: 'Published', count: published),
              FilterOption(label: 'Pending'.tr, value: 'Pending', count: pending),
            ],
          ),
          ContentFilter(
            key: 'property_status',
            value: _propertyStatusFilter,
            onChanged: (v) => setState(() => _propertyStatusFilter = v),
            options: [
              FilterOption(label: 'Any type'.tr, value: 'All'),
              FilterOption(label: 'For Sale'.tr, value: 'for_sale'),
              FilterOption(label: 'For Rent'.tr, value: 'for_rent'),
              FilterOption(label: 'Sold'.tr, value: 'sold'),
            ],
          ),
        ],
        onClearFilters: () => setState(() {
          _statusFilter = 'All';
          _propertyStatusFilter = 'All';
        }),
        onOpen: (item) => _openModal(item.raw as Map<String, dynamic>),
        searchPlaceholder: 'Search listings by title or location…'.tr,
        perPage: 8,
        emptyState: EmptyState(
          icon: LucideIcons.house,
          title: 'No listings yet'.tr,
          description: 'Create your first property listing — add photos, price and location, and publish it to your site.'.tr,
          action: EmptyAction(label: 'Create Listing'.tr, icon: LucideIcons.squarePen, onTap: _openModal),
        ),
      ),
      if (data.error != null && !loading) ReLoadError(data.error!),
    ]);
  }

  ContentItem _item(int index, Map<String, dynamic> l) {
    final location = [l['city'], l['country']].where((p) => p != null && p != '—' && p != '').join(', ');
    final label = l['label'] as String;
    final labelEntry = _labelDisplay[label];
    final propertyStatus = l['propertyStatus'] as String;
    return ContentItem(
      id: l['id'] ?? 'listing-$index',
      title: l['title'] as String,
      subtitle: location.isEmpty ? null : location,
      image: (l['image'] as String).isEmpty ? null : l['image'] as String,
      placeholderIcon: LucideIcons.house,
      status: l['status'] as String,
      badges: labelEntry != null ? [ContentChip(labelEntry.$1.tr, labelEntry.$2)] : (label != '—' ? [ContentChip(label)] : const []),
      chips: [
        if (propertyStatus != '—')
          ContentChip(_propertyStatusLabel(propertyStatus), _propertyStatusTone[propertyStatus] ?? ChipTone.neutral),
        if (l['propertyType'] != '—') ContentChip(l['propertyType'] as String),
      ],
      meta: [
        if (l['bedrooms'] != '—') ContentMeta('{n} bd'.trf({'n': l['bedrooms']}), LucideIcons.bedDouble),
        if (l['bathrooms'] != '—') ContentMeta('{n} ba'.trf({'n': l['bathrooms']}), LucideIcons.bath),
        if (location.isNotEmpty) ContentMeta(location, LucideIcons.mapPin),
      ],
      price: l['price'] != '—' ? ContentPrice(l['price'] as String) : null,
      date: l['dateCreated'] as String,
      actions: [
        ContentAction(label: 'Edit listing'.tr, icon: LucideIcons.pencil, onTap: () => _openModal(l)),
        ContentAction(
          label: 'Delete listing'.tr,
          icon: LucideIcons.trash2,
          danger: true,
          busy: _deletingId != null && '$_deletingId' == '${l['id']}',
          onTap: () => _delete(l),
        ),
      ],
      raw: l,
    );
  }
}
