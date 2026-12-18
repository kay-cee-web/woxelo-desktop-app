import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/hoverable.dart';
import '../../gallery/image_gallery.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText, SpinIcon, DashedBorderPainter;
import 'category_dialog.dart';
import 'real_estate_api.dart';
import 'real_estate_widgets.dart';

/// real-estate-management/CreateRealEstateListingModal.jsx: the three-step
/// listing drawer, its AI writer, image library hooks and localStorage draft.

const countriesCities = <String, List<String>>{
  /*tr*/ 'United States': [
    'New York',
    'Los Angeles',
    'Chicago',
    'Houston',
    'Phoenix',
    'Philadelphia',
    'San Antonio',
    'San Diego',
    'Dallas',
    'San Jose',
    'Austin',
    'Jacksonville',
    'Miami',
    'Seattle',
    'Denver',
  ],
  /*tr*/ 'United Kingdom': [
    'London',
    'Birmingham',
    'Manchester',
    'Glasgow',
    'Liverpool',
    'Leeds',
    'Sheffield',
    'Edinburgh',
    'Bristol',
    'Cardiff',
  ],
  /*tr*/ 'Canada': [
    'Toronto',
    'Montreal',
    'Vancouver',
    'Calgary',
    'Edmonton',
    'Ottawa',
    'Winnipeg',
    'Quebec City',
    'Hamilton',
    'Kitchener',
  ],
  /*tr*/ 'Australia': [
    'Sydney',
    'Melbourne',
    'Brisbane',
    'Perth',
    'Adelaide',
    'Gold Coast',
    'Canberra',
    'Newcastle',
    'Wollongong',
    'Hobart',
  ],
  /*tr*/ 'Nigeria': ['Lagos', 'Abuja', 'Kano', 'Ibadan', 'Port Harcourt', 'Benin City', 'Kaduna', 'Enugu', 'Aba', 'Jos'],
  /*tr*/ 'South Africa': [
    'Johannesburg',
    'Cape Town',
    'Durban',
    'Pretoria',
    'Port Elizabeth',
    'Bloemfontein',
    'East London',
    'Nelspruit',
    'Polokwane',
    'Kimberley',
  ],
  /*tr*/ 'Germany': [
    'Berlin',
    'Hamburg',
    'Munich',
    'Cologne',
    'Frankfurt',
    'Stuttgart',
    'Düsseldorf',
    'Leipzig',
    'Dortmund',
    'Essen',
  ],
  /*tr*/ 'France': [
    'Paris',
    'Marseille',
    'Lyon',
    'Toulouse',
    'Nice',
    'Nantes',
    'Montpellier',
    'Strasbourg',
    'Bordeaux',
    'Lille',
  ],
  /*tr*/ 'Spain': [
    'Madrid',
    'Barcelona',
    'Valencia',
    'Seville',
    'Zaragoza',
    'Málaga',
    'Murcia',
    'Palma',
    'Bilbao',
    'Alicante',
  ],
  /*tr*/ 'Italy': ['Rome', 'Milan', 'Naples', 'Turin', 'Palermo', 'Genoa', 'Bologna', 'Florence', 'Bari', 'Catania'],
  /*tr*/ 'United Arab Emirates': ['Dubai', 'Abu Dhabi', 'Sharjah', 'Ajman', 'Ras Al Khaimah', 'Fujairah', 'Umm Al Quwain'],
  /*tr*/ 'Saudi Arabia': ['Riyadh', 'Jeddah', 'Mecca', 'Medina', 'Dammam', 'Khobar', 'Tabuk', 'Abha', 'Taif', 'Buraidah'],
  /*tr*/ 'India': ['Mumbai', 'Delhi', 'Bangalore', 'Hyderabad', 'Chennai', 'Kolkata', 'Pune', 'Ahmedabad', 'Jaipur', 'Surat'],
  /*tr*/ 'China': [
    'Beijing',
    'Shanghai',
    'Guangzhou',
    'Shenzhen',
    'Chengdu',
    'Tianjin',
    'Wuhan',
    "Xi'an",
    'Hangzhou',
    'Nanjing',
  ],
  /*tr*/ 'Brazil': [
    'São Paulo',
    'Rio de Janeiro',
    'Brasília',
    'Salvador',
    'Fortaleza',
    'Belo Horizonte',
    'Manaus',
    'Curitiba',
    'Recife',
    'Porto Alegre',
  ],
  /*tr*/ 'Mexico': [
    'Mexico City',
    'Guadalajara',
    'Monterrey',
    'Puebla',
    'Tijuana',
    'León',
    'Juárez',
    'Zapopan',
    'Mérida',
    'Cancún',
  ],
  /*tr*/ 'Kenya': ['Nairobi', 'Mombasa', 'Kisumu', 'Nakuru', 'Eldoret', 'Thika', 'Malindi', 'Kitale', 'Garissa', 'Kakamega'],
  /*tr*/ 'Ghana': ['Accra', 'Kumasi', 'Tamale', 'Takoradi', 'Cape Coast', 'Sunyani', 'Koforidua', 'Ho', 'Wa', 'Bolgatanga'],
  /*tr*/ 'Egypt': [
    'Cairo',
    'Alexandria',
    'Giza',
    'Shubra El Kheima',
    'Port Said',
    'Suez',
    'Luxor',
    'Mansoura',
    'Tanta',
    'Asyut',
  ],
  /*tr*/ 'Singapore': ['Singapore'],
  /*tr*/ 'Japan': ['Tokyo', 'Yokohama', 'Osaka', 'Nagoya', 'Sapporo', 'Fukuoka', 'Kobe', 'Kyoto', 'Kawasaki', 'Saitama'],
  /*tr*/ 'Portugal': ['Lisbon', 'Porto', 'Amadora', 'Braga', 'Setúbal', 'Coimbra', 'Funchal', 'Almada', 'Aveiro', 'Faro'],
  /*tr*/ 'Netherlands': [
    'Amsterdam',
    'Rotterdam',
    'The Hague',
    'Utrecht',
    'Eindhoven',
    'Tilburg',
    'Groningen',
    'Almere',
    'Breda',
    'Nijmegen',
  ],
};

const listingDraftKey = 'real_estate_listing_draft';

const _labelOptions = [
  ReOption('featured', /*tr*/ 'Featured'),
  ReOption('for_sale', /*tr*/ 'For Sale'),
  ReOption('for_rent', /*tr*/ 'For Rent'),
  ReOption('new_listings', /*tr*/ 'New Listings'),
  ReOption('open_houses', /*tr*/ 'Open Houses'),
  ReOption('luxury_homes', /*tr*/ 'Luxury Homes'),
  ReOption('price_reduced', /*tr*/ 'Price Reduced'),
];

const _currencies = [
  /*tr*/ 'US Dollar (USD) - \$',
  /*tr*/ 'Euro (EUR) - €',
  /*tr*/ 'British Pound (GBP) - £',
  /*tr*/ 'Nigerian Naira (NGN) - ₦',
  /*tr*/ 'Japanese Yen (JPY) - ¥',
  /*tr*/ 'Canadian Dollar (CAD) - \$',
  /*tr*/ 'Australian Dollar (AUD) - \$',
];

const _propertyTypes = [
  ReOption('', /*tr*/ 'Select Type'),
  ReOption('house', /*tr*/ 'House'),
  ReOption('apartment', /*tr*/ 'Apartments'),
  ReOption('condo', /*tr*/ 'Condo'),
  ReOption('villa', /*tr*/ 'Villa'),
];

/// A const option list with its labels translated (the labels carry /*tr*/).
List<ReOption> _translated(List<ReOption> options) =>
    [for (final o in options) ReOption(o.value, o.label.tr, disabled: o.disabled)];

const _propertyStatuses = [
  ReOption('Select', /*tr*/ 'select'),
  ReOption('for_sale', /*tr*/ 'For Sale'),
  ReOption('for_rent', /*tr*/ 'For Rent'),
  ReOption('sold', /*tr*/ 'Sold'),
  ReOption('under_contract', /*tr*/ 'Under Contract'),
];

/// Opens the listing drawer; [edit] is the page's normalised listing
/// (`{id, image, raw}`) for edit mode. [onSaved] runs on success, before the
/// drawer closes (onListingCreated / onListingUpdated).
Future<void> showRealEstateListingDialog(BuildContext context, {Map<String, dynamic>? edit, VoidCallback? onSaved}) =>
    showRealEstateDrawer<void>(
      context,
      builder: (_) => RealEstateListingDialog(edit: edit, onSaved: onSaved),
    );

enum _Tab { basic, details, agent }

class RealEstateListingDialog extends ConsumerStatefulWidget {
  const RealEstateListingDialog({super.key, this.edit, this.onSaved});

  final Map<String, dynamic>? edit;
  final VoidCallback? onSaved;

  @override
  ConsumerState<RealEstateListingDialog> createState() => _RealEstateListingDialogState();
}

class _RealEstateListingDialogState extends ConsumerState<RealEstateListingDialog>
    with ReToastHost<RealEstateListingDialog> {
  bool get _isEdit => widget.edit != null;

  _Tab _tab = _Tab.basic;
  bool _loading = false;
  List<Map<String, dynamic>> _categories = const [];
  bool _categoriesLoading = true;
  List<Map<String, dynamic>> _projects = const [];
  bool _projectsLoading = true;
  String? _projectsError;
  bool _aiOpen = false;

  bool _draftSaved = false;
  bool _hasDraft = false;
  Timer? _autoSave;
  Timer? _draftSavedTimer;
  Timer? _closeTimer;

  // Select-backed fields.
  String _projectId = '';
  String _category = '';
  String _publishStatus = 'Published';
  String _label = 'featured';
  String _priceCurrency = 'US Dollar (USD) - \$';
  String _propertyType = '';
  String _propertyStatus = '';
  String _country = '';
  String _city = '';

  // Images: URLs from the library. In edit mode _featureImage stays null
  // unless replaced, so the current image is kept.
  String? _featureImage;
  String? _featurePreview;
  List<String> _otherImages = [];

  static const _textKeys = [
    'videoUrl',
    'title',
    'hashTags',
    'description',
    'price',
    'bedrooms',
    'bathrooms',
    'squareFeet',
    'features',
    'address',
    'contactName',
    'contactEmail',
    'contactPhone',
  ];
  final Map<String, TextEditingController> _t = {for (final k in _textKeys) k: TextEditingController()};

  @override
  void initState() {
    super.initState();
    _fetchProjects();
    _fetchCategories();
    final edit = widget.edit;
    if (edit != null) {
      final raw = edit['raw'] is Map ? Map<String, dynamic>.from(edit['raw'] as Map) : edit;
      _projectId = jsStr(raw['project_id']);
      _category = jsStr(raw['category_id']);
      final s = raw['status'];
      _publishStatus = s == 'Published' || s == 'published' || s == 1 ? 'Published' : 'Pending';
      _label = truthy(raw['label']) ? '${raw['label']}' : 'featured';
      _t['videoUrl']!.text = jsStr(raw['video_url']);
      _t['title']!.text = jsStr(raw['title']);
      _t['hashTags']!.text = jsStr(raw['tags']);
      _t['description']!.text = jsStr(raw['description']);
      _t['price']!.text = jsStr(raw['price']);
      _priceCurrency = truthy(raw['price_currency']) ? '${raw['price_currency']}' : 'US Dollar (USD) - \$';
      _propertyType = jsStr(raw['property_type']);
      _propertyStatus = jsStr(raw['property_status']);
      _t['bedrooms']!.text = jsStr(raw['bedrooms']);
      _t['bathrooms']!.text = jsStr(raw['bathrooms']);
      _t['squareFeet']!.text = jsStr(jsOr([raw['living_area'], raw['square_feet'], '']));
      _country = jsStr(raw['country']);
      _city = jsStr(raw['city']);
      _t['features']!.text = jsStr(raw['features']);
      _t['address']!.text = jsStr(raw['address']);
      _t['contactName']!.text = jsStr(raw['contact_name']);
      _t['contactEmail']!.text = jsStr(raw['contact_email']);
      _t['contactPhone']!.text = jsStr(raw['contact_phone']);
      final img = jsOr([edit['image'], raw['image_url'], null]);
      _featurePreview = truthy(img) ? '$img' : null;
    } else {
      _restoreDraft();
    }
  }

  @override
  void dispose() {
    _autoSave?.cancel();
    _draftSavedTimer?.cancel();
    _closeTimer?.cancel();
    for (final c in _t.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ── Loading ───────────────────────────────────────────────────────────────

  Future<void> _fetchProjects() async {
    setState(() {
      _projectsLoading = true;
      _projectsError = null;
    });
    try {
      final list = await ref.read(realEstateApiProvider).fetchProjects();
      if (mounted) setState(() => _projects = list);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _projects = const [];
          _projectsError = e.isUnauthorized ? 'Session expired. Please log in again.'.tr : e.message;
        });
      }
    } finally {
      if (mounted) setState(() => _projectsLoading = false);
    }
  }

  Future<void> _fetchCategories() async {
    try {
      final list = await ref.read(realEstateApiProvider).fetchCategories();
      if (mounted) setState(() => _categories = list);
    } on ApiException {
      // The web leaves the list as it was.
    } finally {
      if (mounted) setState(() => _categoriesLoading = false);
    }
  }

  // ── Draft ─────────────────────────────────────────────────────────────────

  Map<String, dynamic> _formJson() => {
    'projectId': _projectId,
    'category': _category,
    'featureImage': _featureImage,
    'otherImages': _otherImages,
    'publishStatus': _publishStatus,
    'label': _label,
    'videoUrl': _t['videoUrl']!.text,
    'title': _t['title']!.text,
    'hashTags': _t['hashTags']!.text,
    'description': _t['description']!.text,
    'price': _t['price']!.text,
    'priceCurrency': _priceCurrency,
    'propertyType': _propertyType,
    'propertyStatus': _propertyStatus,
    'bedrooms': _t['bedrooms']!.text,
    'bathrooms': _t['bathrooms']!.text,
    'squareFeet': _t['squareFeet']!.text,
    'country': _country,
    'city': _city,
    'features': _t['features']!.text,
    'address': _t['address']!.text,
    'contactName': _t['contactName']!.text,
    'contactEmail': _t['contactEmail']!.text,
    'contactPhone': _t['contactPhone']!.text,
  };

  void _applyForm(Map<String, dynamic> f) {
    String s(String k, [String fallback = '']) => f[k] == null ? fallback : '${f[k]}';
    _projectId = s('projectId');
    _category = s('category');
    _featureImage = f['featureImage'] is String ? f['featureImage'] as String : null;
    _otherImages = f['otherImages'] is List ? (f['otherImages'] as List).map((e) => '$e').toList() : [];
    _publishStatus = s('publishStatus', 'Published');
    _label = s('label', 'featured');
    _priceCurrency = s('priceCurrency', 'US Dollar (USD) - \$');
    _propertyType = s('propertyType');
    _propertyStatus = s('propertyStatus');
    _country = s('country');
    _city = s('city');
    for (final k in _textKeys) {
      _t[k]!.text = s(k);
    }
  }

  void _restoreDraft() {
    try {
      final saved = ref.read(sharedPreferencesProvider).getString(listingDraftKey);
      if (saved == null) return;
      final parsed = jsonDecode(saved);
      if (parsed is! Map) return;
      _applyForm(parsed['formData'] is Map ? Map<String, dynamic>.from(parsed['formData'] as Map) : const {});
      _featurePreview = parsed['featureImagePreview'] is String ? parsed['featureImagePreview'] as String : null;
      final previews = parsed['otherImagePreviews'];
      if (previews is List) {
        _otherImages = previews.map((p) => p is Map ? '${p['url'] ?? ''}' : '$p').where((u) => u.isNotEmpty).toList();
      }
      _hasDraft = true;
    } catch (_) {
      _applyForm(const {});
      _featurePreview = null;
      _hasDraft = false;
    }
  }

  /// persistDraft: debounced 800 ms, create mode only.
  void _persistDraft() {
    if (_isEdit) return;
    _autoSave?.cancel();
    _autoSave = Timer(const Duration(milliseconds: 800), () {
      try {
        ref
            .read(sharedPreferencesProvider)
            .setString(
              listingDraftKey,
              jsonEncode({
                'formData': _formJson(),
                'featureImagePreview': _featurePreview,
                'otherImagePreviews': [
                  for (final u in _otherImages) {'url': u},
                ],
              }),
            );
        if (!mounted) return;
        setState(() => _draftSaved = true);
        _draftSavedTimer?.cancel();
        _draftSavedTimer = Timer(const Duration(seconds: 2), () {
          if (mounted) setState(() => _draftSaved = false);
        });
      } catch (_) {}
    });
  }

  void _discardDraft() {
    _autoSave?.cancel();
    try {
      ref.read(sharedPreferencesProvider).remove(listingDraftKey);
    } catch (_) {}
    setState(() {
      _applyForm(const {});
      _featurePreview = null;
      _hasDraft = false;
    });
  }

  void _removeDraft() {
    _autoSave?.cancel();
    try {
      ref.read(sharedPreferencesProvider).remove(listingDraftKey);
    } catch (_) {}
  }

  /// handleInputChange for select-backed fields.
  void _set(VoidCallback change) {
    setState(change);
    _persistDraft();
  }

  // ── Images ────────────────────────────────────────────────────────────────

  Future<void> _openLibrary({required bool feature}) async {
    final picked = await showImageGallery(context);
    if (picked == null || !mounted) return;
    _set(() {
      if (feature) {
        _featurePreview = picked.url;
        _featureImage = picked.url;
      } else {
        _otherImages = [..._otherImages, picked.url];
      }
    });
  }

  // ── Submit ────────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    if (_loading) return;
    if (_t['title']!.text.isEmpty) return showDrawerToast('Please enter a title'.tr, error: true);
    if (_projectId.isEmpty) return showDrawerToast('Please select a Project'.tr, error: true);

    setState(() => _loading = true);
    final parts = _priceCurrency.split(' - ');
    final symbol = parts.length > 1 && parts[1].isNotEmpty ? parts[1] : _priceCurrency;
    final d = ListingSubmit(
      projectId: _projectId,
      category: _category,
      featureImage: _featureImage,
      otherImages: _otherImages,
      publishStatus: _publishStatus,
      label: _label,
      videoUrl: _t['videoUrl']!.text,
      title: _t['title']!.text,
      hashTags: _t['hashTags']!.text,
      description: _t['description']!.text,
      price: _t['price']!.text,
      priceCurrency: symbol,
      propertyType: _propertyType,
      propertyStatus: _propertyStatus,
      bedrooms: _t['bedrooms']!.text,
      bathrooms: _t['bathrooms']!.text,
      squareFeet: _t['squareFeet']!.text,
      country: _country,
      city: _city,
      features: _t['features']!.text,
      address: _t['address']!.text,
      contactName: _t['contactName']!.text,
      contactEmail: _t['contactEmail']!.text,
      contactPhone: _t['contactPhone']!.text,
    );
    final api = ref.read(realEstateApiProvider);
    try {
      if (_isEdit) {
        await api.updateProperty(widget.edit!['id'], d);
      } else {
        await api.createProperty(d);
      }
      if (!mounted) return;
      showDrawerToast(_isEdit ? 'Listing updated successfully!'.tr : 'Listing created successfully!'.tr);
      _removeDraft();
      widget.onSaved?.call();
      _closeTimer = Timer(const Duration(milliseconds: 1800), () {
        if (mounted) Navigator.of(context).pop();
      });
    } on ApiException catch (e) {
      if (mounted) showDrawerToast(e.message, error: true);
    } catch (_) {
      if (mounted) showDrawerToast('Something went wrong'.tr, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _cancel() {
    if (_loading) return;
    // A pending auto-save would otherwise be lost with the drawer.
    if (_autoSave?.isActive ?? false) {
      _autoSave!.cancel();
      if (!_isEdit) {
        try {
          ref
              .read(sharedPreferencesProvider)
              .setString(
                listingDraftKey,
                jsonEncode({
                  'formData': _formJson(),
                  'featureImagePreview': _featurePreview,
                  'otherImagePreviews': [
                    for (final u in _otherImages) {'url': u},
                  ],
                }),
              );
        } catch (_) {}
      }
    }
    Navigator.of(context).pop();
  }

  Future<void> _addCategory() => showRealEstateCategoryDialog(
    context,
    closeOnCreate: true,
    onCreated: (newCat) {
      final id = newCat['id'] ?? newCat['category_id'];
      final name = newCat['name'] ?? newCat['categoryName'];
      _set(() {
        _categories = [
          ..._categories,
          {'id': id, 'name': name},
        ];
        _category = '$id';
      });
    },
  );

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return PopScope(
      canPop: !_loading,
      child: ReDrawerPanel(
        onEscape: _cancel,
        toast: toast,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Align(
                alignment: Alignment.centerRight,
                child: ReCloseButton(onTap: _cancel),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SvgGlyph(ReGlyphs.home, size: 28, color: dark ? Tw.white : Tw.gray900),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _isEdit ? 'Edit Real Estate Listing'.tr : 'Create a New Real Estate Listing'.tr,
                          style: twText(
                            30,
                            lineHeight: 36,
                            weight: FontWeight.w700,
                            color: dark ? Tw.white : Tw.gray900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isEdit ? 'Update the listing details below.'.tr : 'Effortlessly Add and Showcase Properties: Upload key details, images, and features to create a standout listing.'.tr,
                    style: twText(14, color: dark ? Tw.gray400 : Tw.gray600),
                  ),
                  if (!_isEdit) ...[const SizedBox(height: 4), _draftStatus(dark)],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  for (final (i, (tab, label, icon)) in const [
                    (_Tab.basic, /*tr*/ 'Basic Information', LucideIcons.idCard),
                    (_Tab.details, /*tr*/ 'Property Details', LucideIcons.info),
                    (_Tab.agent, /*tr*/ 'Agent Contact', LucideIcons.user),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 16),
                    Expanded(
                      child: _TabButton(
                        label: label.tr,
                        icon: icon,
                        active: _tab == tab,
                        onTap: () => setState(() => _tab = tab),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: switch (_tab) {
                  _Tab.basic => _basic(dark),
                  _Tab.details => _details(),
                  _Tab.agent => _agent(),
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: dark ? Tw.darkCard : Tw.white,
                border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200)),
              ),
              // justify-between; wraps rather than overflowing a narrow window.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  ReSolidButton(
                    label: 'First'.tr,
                    color: Tw.gray400,
                    hoverColor: Tw.gray500,
                    onTap: () => setState(() => _tab = _Tab.basic),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ReSolidButton(
                        label: 'Back To Previous'.tr,
                        color: Tw.gray400,
                        hoverColor: Tw.gray500,
                        onTap: _tab == _Tab.basic
                            ? null
                            : () => setState(() => _tab = _tab == _Tab.agent ? _Tab.details : _Tab.basic),
                      ),
                      const SizedBox(width: 12),
                      ReSolidButton(
                        label: 'Next Step'.tr,
                        color: Tw.gray600,
                        hoverColor: Tw.gray700,
                        onTap: _tab == _Tab.agent
                            ? null
                            : () => setState(() => _tab = _tab == _Tab.basic ? _Tab.details : _Tab.agent),
                      ),
                    ],
                  ),
                  ReSolidButton(
                    label: _loading ? (_isEdit ? 'Saving...'.tr : 'Creating...'.tr) : (_isEdit ? 'Save Changes'.tr : 'Finish'.tr),
                    busy: _loading,
                    color: Tw.primary600,
                    hoverColor: Tw.primary700,
                    disabledColor: Tw.primary400,
                    onTap: _loading ? null : _submit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _draftStatus(bool dark) {
    final muted = dark ? Tw.gray500 : Tw.gray400;
    final style = twText(12, color: muted);
    if (_draftSaved) {
      return Row(
        children: [
          const Icon(LucideIcons.check, size: 12, color: ReColors.green500),
          const SizedBox(width: 4),
          Text('Draft saved'.tr, style: twText(12, color: ReColors.green500)),
        ],
      );
    }
    if (_hasDraft) {
      return Row(
        children: [
          Icon(LucideIcons.save, size: 12, color: muted),
          const SizedBox(width: 4),
          Text('Draft restored  ·  '.tr, style: style),
          Hoverable(
            tooltip: 'Discard the saved draft'.tr,
            onTap: _discardDraft,
            builder: (hover) => Text(
              'Discard'.tr,
              style: twText(12, color: hover ? Tw.red500 : muted, decoration: TextDecoration.underline),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Icon(LucideIcons.save, size: 12, color: muted),
        const SizedBox(width: 4),
        Text('Auto-saves as you type'.tr, style: style),
      ],
    );
  }

  Widget _progress(double fraction) {
    final dark = context.isDark;
    return Container(
      height: 4,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: dark ? Tw.darkBorder : Tw.gray200, borderRadius: BorderRadius.circular(999)),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: fraction,
        child: Container(
          decoration: BoxDecoration(color: Tw.teal500, borderRadius: BorderRadius.circular(999)),
        ),
      ),
    );
  }

  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: 24),
      Expanded(child: b),
    ],
  );

  Widget _field(String label, Widget input, {bool required = false, String? aside}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ReLabel(label, required: required, aside: aside),
      input,
    ],
  );

  Widget _text(String key, String placeholder, {int rows = 1, bool number = false, TextInputType? keyboard}) => ReInput(
    controller: _t[key]!,
    placeholder: placeholder,
    rows: rows,
    number: number,
    keyboardType: keyboard,
    onChanged: (_) => _persistDraft(),
  );

  List<Widget> _spaced(List<Widget> children) => [
    for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 24), c],
  ];

  Widget _basic(bool dark) {
    final project = _projectsLoading
        ? ReLoadingBox('Loading projects...'.tr)
        : _projectsError != null
        ? ReErrorBox(message: _projectsError!, onRetry: _fetchProjects)
        : ReSelect(
            value: _projectId,
            options: projectOptions(_projects),
            hoverAccent: true,
            onChanged: (v) => _set(() => _projectId = v),
          );

    final category = _categoriesLoading
        ? ReLoadingBox('Loading categories...'.tr)
        : Row(
            children: [
              Expanded(
                child: ReSelect(
                  value: _category,
                  options: [
                    ReOption('', 'Select Category'.tr),
                    for (final c in _categories) ReOption('${c['id']}', '${c['name'] ?? ''}'),
                    if (_categories.isEmpty) ReOption('', 'No categories found — create one'.tr, disabled: true),
                  ],
                  onChanged: (v) => _set(() => _category = v),
                ),
              ),
              const SizedBox(width: 8),
              Hoverable(
                tooltip: 'Add new category'.tr,
                onTap: _addCategory,
                builder: (hover) => AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 42,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: hover ? (dark ? ReColors.primary950.withValues(alpha: .2) : Tw.primary50) : null,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: dark ? Tw.darkBorder : Tw.gray300),
                  ),
                  child: Icon(LucideIcons.plus, size: 16, color: dark ? Tw.primary400 : Tw.primary600),
                ),
              ),
            ],
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _spaced([
        _progress(1 / 3),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _spaced([
            _pair(_field('Project'.tr, project, required: true), _field('Category'.tr, category)),
            _field('Feature Image'.tr, _featureImageBox(dark), aside: _isEdit ? '(leave blank to keep current)'.tr : null),
            _field('Other Images'.tr, _otherImagesBox(dark)),
            _pair(
              _field(
                'Publish Status'.tr,
                ReSelect(
                  value: _publishStatus,
                  options: [ReOption('Published', 'Published'.tr), ReOption('Pending', 'Pending'.tr)],
                  onChanged: (v) => _set(() => _publishStatus = v),
                ),
              ),
              _field(
                'Choose a Label'.tr,
                ReSelect(value: _label, options: _translated(_labelOptions), onChanged: (v) => _set(() => _label = v)),
              ),
            ),
          ]),
        ),
        _field('Video URL (Optional)'.tr, _text('videoUrl', 'URL to a property video'.tr)),
        _field('Title'.tr, _text('title', 'Property listing title'.tr), required: true),
        _field('Hash Tags (Separated by Comma)'.tr, _text('hashTags', 'realestate, forsale, modernhome'.tr, rows: 3)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(child: ReLabel('Description'.tr, bottom: 0)),
                  _AiButton(active: _aiOpen, onTap: () => setState(() => _aiOpen = !_aiOpen)),
                ],
              ),
            ),
            if (_aiOpen)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _AiWritingPanel(
                  contextTitle: _t['title']!.text,
                  onInsert: (text) {
                    final desc = _t['description']!.text;
                    _t['description']!.text = (desc.isNotEmpty ? '$desc\n\n' : '') + text;
                    _persistDraft();
                    setState(() {});
                  },
                  onClose: () => setState(() => _aiOpen = false),
                ),
              ),
            const SizedBox(height: 8),
            _text('description', 'Describe the property...'.tr, rows: 6),
          ],
        ),
      ]),
    );
  }

  Widget _featureImageBox(bool dark) {
    if (_featurePreview != null && _featurePreview!.isNotEmpty) {
      return Hoverable(
        builder: (hover) => Container(
          height: 176,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CachedNetworkImage(
                imageUrl: _featurePreview!,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => ColoredBox(color: dark ? Tw.darkBg : Tw.gray100),
              ),
              AnimatedOpacity(
                opacity: hover || kTouchUi ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: IgnorePointer(
                  ignoring: !(hover || kTouchUi),
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: .4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _OverlayButton(
                          label: 'Change'.tr,
                          icon: LucideIcons.pencil,
                          color: Tw.white.withValues(alpha: .9),
                          hoverColor: Tw.white,
                          fg: Tw.gray800,
                          onTap: () => _openLibrary(feature: true),
                        ),
                        const SizedBox(width: 12),
                        _OverlayButton(
                          label: 'Remove'.tr,
                          icon: LucideIcons.x,
                          color: Tw.red500.withValues(alpha: .9),
                          hoverColor: Tw.red600,
                          fg: Tw.white,
                          onTap: () => _set(() {
                            _featurePreview = null;
                            _featureImage = null;
                          }),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Hoverable(
      onTap: () => _openLibrary(feature: true),
      builder: (hover) {
        final fg = hover ? Tw.primary500 : Tw.gray400;
        return CustomPaint(
          painter: DashedBorderPainter(color: hover ? Tw.primary400 : (dark ? Tw.darkBorder : Tw.gray300), radius: 12),
          child: SizedBox(
            height: 128,
            width: double.infinity,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(LucideIcons.image, size: 24, color: fg),
                const SizedBox(height: 8),
                Text(
                  'Click to open Image Library'.tr,
                  style: twText(14, weight: FontWeight.w500, color: fg),
                ),
                const SizedBox(height: 8),
                Text('Search Pexels, upload, or use your gallery'.tr, style: twText(12, color: fg)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _otherImagesBox(bool dark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final (i, url) in _otherImages.indexed)
              Hoverable(
                builder: (hover) => Container(
                  width: 96,
                  height: 96,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: url,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => ColoredBox(color: dark ? Tw.darkBg : Tw.gray100),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: AnimatedOpacity(
                          opacity: hover || kTouchUi ? 1 : 0,
                          duration: const Duration(milliseconds: 150),
                          child: Hoverable(
                            tooltip: 'Remove image'.tr,
                            onTap: hover ? () => _set(() => _otherImages = [..._otherImages]..removeAt(i)) : null,
                            builder: (h) => Container(
                              width: 20,
                              height: 20,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: h ? Tw.red600 : Tw.red500, shape: BoxShape.circle),
                              child: const Icon(LucideIcons.x, size: 12, color: Tw.white),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Hoverable(
              onTap: () => _openLibrary(feature: false),
              builder: (hover) {
                final fg = hover ? Tw.primary500 : Tw.gray400;
                return CustomPaint(
                  painter: DashedBorderPainter(
                    color: hover ? Tw.primary400 : (dark ? Tw.darkBorder : Tw.gray300),
                    radius: 8,
                  ),
                  child: SizedBox(
                    width: 96,
                    height: 96,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(LucideIcons.plus, size: 20, color: fg),
                        const SizedBox(height: 4),
                        Text(
                          'Add Image'.tr,
                          style: twText(12, weight: FontWeight.w500, color: fg),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        if (_otherImages.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _otherImages.length == 1
                  ? '1 image selected'.tr
                  : '{n} images selected'.trf({'n': _otherImages.length}),
              style: twText(12, color: Tw.gray400),
            ),
          ),
      ],
    );
  }

  Widget _details() {
    final countries = countriesCities.keys.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _spaced([
        _progress(2 / 3),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _spaced([
            _pair(
              _field('Price'.tr, _text('price', 'Enter price'.tr, number: true)),
              _field(
                'Price Currency'.tr,
                ReSelect(
                  value: _priceCurrency,
                  options: [for (final c in _currencies) ReOption(c, c.tr)],
                  onChanged: (v) => _set(() => _priceCurrency = v),
                ),
              ),
            ),
            _pair(
              _field(
                'Property Type'.tr,
                ReSelect(
                  value: _propertyType,
                  options: _translated(_propertyTypes),
                  onChanged: (v) => _set(() => _propertyType = v),
                ),
              ),
              _field(
                'Property Status'.tr,
                ReSelect(
                  value: _propertyStatus,
                  options: _translated(_propertyStatuses),
                  onChanged: (v) => _set(() => _propertyStatus = v),
                ),
              ),
            ),
            _pair(
              _field('Number of Bedrooms'.tr, _text('bedrooms', 'Bedrooms'.tr, number: true)),
              _field('Number of Bathrooms'.tr, _text('bathrooms', 'Bathrooms'.tr, number: true)),
            ),
            _pair(
              _field('Size of the living area (sq ft)'.tr, _text('squareFeet', 'sq ft'.tr, number: true)),
              _field(
                'Country'.tr,
                ReSelect(
                  value: _country,
                  options: [ReOption('', 'Select Country'.tr), for (final c in countries) ReOption(c, c.tr)],
                  onChanged: (v) => _set(() {
                    _country = v;
                    _city = '';
                  }),
                ),
              ),
            ),
            _pair(
              _field(
                'City'.tr,
                ReSelect(
                  value: _city,
                  enabled: _country.isNotEmpty,
                  options: [
                    ReOption('', _country.isNotEmpty ? 'Select City'.tr : 'Select a country first'.tr),
                    for (final c in countriesCities[_country] ?? const <String>[]) ReOption(c, c),
                  ],
                  onChanged: (v) => _set(() => _city = v),
                ),
              ),
              const SizedBox(),
            ),
          ]),
        ),
        _field(
          'Features / Amenities (Separated by Comma)'.tr,
          _text('features', 'Pool, Garage, Garden, Air Conditioning'.tr, rows: 3),
        ),
        _field('Address'.tr, _text('address', 'Full street address'.tr)),
      ]),
    );
  }

  Widget _agent() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: _spaced([
      _progress(1),
      _field('Contact Name'.tr, _text('contactName', 'Agent or contact person name'.tr)),
      _field('Contact Email'.tr, _text('contactEmail', 'agent@example.com', keyboard: TextInputType.emailAddress)),
      _field('Contact Phone'.tr, _text('contactPhone', '+1 (555) 000-0000', keyboard: TextInputType.phone)),
    ]),
  );
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.label, required this.icon, required this.active, required this.onTap});

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) {
        final fg = active ? Tw.white : (dark ? Tw.gray400 : Tw.gray600);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? Tw.primary600
                : hover
                ? (dark ? Tw.gray700 : Tw.gray200)
                : (dark ? Tw.darkBg : Tw.gray50),
            borderRadius: BorderRadius.circular(8),
            boxShadow: active ? Tw.shadowLg : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14, weight: FontWeight.w600, color: fg),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _OverlayButton extends StatelessWidget {
  const _OverlayButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.hoverColor,
    required this.fg,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color hoverColor;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hoverable(
    onTap: onTap,
    builder: (hover) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: hover ? hoverColor : color,
        borderRadius: BorderRadius.circular(8),
        boxShadow: Tw.shadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: twText(12, weight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    ),
  );
}

/// AIButton.
class _AiButton extends StatelessWidget {
  const _AiButton({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) {
        final fg = active ? Tw.white : (dark ? ReColors.violet400 : ReColors.violet600);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: active
                ? ReColors.violet600
                : hover
                ? (dark ? ReColors.violet950.withValues(alpha: .3) : ReColors.violet50)
                : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: active ? ReColors.violet600 : (dark ? ReColors.violet700 : ReColors.violet300)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.sparkles, size: 14, color: fg),
              const SizedBox(width: 6),
              Text(
                'AI Write'.tr,
                style: twText(12, weight: FontWeight.w600, color: fg),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// AIWritingPanel (field="description").
class _AiWritingPanel extends ConsumerStatefulWidget {
  const _AiWritingPanel({required this.contextTitle, required this.onInsert, required this.onClose});

  final String contextTitle;
  final ValueChanged<String> onInsert;
  final VoidCallback onClose;

  @override
  ConsumerState<_AiWritingPanel> createState() => _AiWritingPanelState();
}

class _AiWritingPanelState extends ConsumerState<_AiWritingPanel> {
  final _prompt = TextEditingController();
  String _result = '';
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final prompt = _prompt.text;
    if (prompt.trim().isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _result = '';
    });
    try {
      final text = await ref
          .read(realEstateApiProvider)
          .generateContent(
            prompt: widget.contextTitle.isNotEmpty
                ? '$prompt || The property listing is titled: "${widget.contextTitle}"'
                : prompt,
            type: 'real estate Description',
          );
      if (mounted) setState(() => _result = text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to generate content. Please try again.'.tr);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final canRun = !_loading && _prompt.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? ReColors.violet950.withValues(alpha: .4) : ReColors.violet50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? ReColors.violet800 : ReColors.violet200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.sparkles, size: 16, color: dark ? ReColors.violet300 : ReColors.violet700),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'AI Writing Assistant'.tr,
                  style: twText(14, weight: FontWeight.w600, color: dark ? ReColors.violet300 : ReColors.violet700),
                ),
              ),
              Hoverable(
                tooltip: 'Close AI assistant'.tr,
                onTap: widget.onClose,
                builder: (hover) =>
                    Icon(LucideIcons.x, size: 16, color: hover ? (dark ? Tw.gray200 : Tw.gray600) : Tw.gray400),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ReInput(
                  controller: _prompt,
                  dense: true,
                  autofocus: true,
                  ring: ReColors.violet400,
                  border: dark ? ReColors.violet700 : ReColors.violet300,
                  placeholder: 'e.g. "Describe this property in an inviting way"'.tr,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _run(),
                ),
              ),
              const SizedBox(width: 8),
              MouseRegion(
                cursor: canRun ? SystemMouseCursors.click : SystemMouseCursors.basic,
                child: Hoverable(
                  onTap: canRun ? _run : null,
                  builder: (hover) => Opacity(
                    opacity: canRun ? 1 : .5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: canRun && hover ? ReColors.violet700 : ReColors.violet600,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _loading
                              ? const SpinIcon(size: 14, color: Tw.white)
                              : const Icon(LucideIcons.sparkles, size: 14, color: Tw.white),
                          const SizedBox(width: 6),
                          Text(
                            _loading ? 'Writing…'.tr : 'Generate'.tr,
                            style: twText(14, weight: FontWeight.w600, color: Tw.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: twText(12, color: Tw.red500))],
          if (_result.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              constraints: const BoxConstraints(maxHeight: 192),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: dark ? Tw.darkBg : Tw.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? ReColors.violet700 : ReColors.violet200),
              ),
              child: SingleChildScrollView(
                child: SelectableText(_result, style: twText(14, color: dark ? Tw.gray200 : Tw.gray800)),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _SmallButton(
                  label: 'Use this'.tr,
                  icon: LucideIcons.check,
                  color: ReColors.violet600,
                  hoverColor: ReColors.violet700,
                  fg: Tw.white,
                  onTap: () {
                    widget.onInsert(_result);
                    widget.onClose();
                  },
                ),
                const SizedBox(width: 8),
                _SmallButton(
                  label: 'Use & keep editing'.tr,
                  color: dark ? Tw.darkBorder : Tw.gray100,
                  hoverColor: Tw.gray200,
                  fg: dark ? Tw.gray200 : Tw.gray700,
                  hoverFg: Tw.gray700,
                  onTap: () {
                    widget.onInsert(_result);
                    setState(() => _result = '');
                    _prompt.clear();
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.label,
    this.icon,
    required this.color,
    required this.hoverColor,
    required this.fg,
    this.hoverFg,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final Color hoverColor;
  final Color fg;
  final Color? hoverFg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hoverable(
    onTap: onTap,
    builder: (hover) {
      final c = hover ? (hoverFg ?? fg) : fg;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: hover ? hoverColor : color, borderRadius: BorderRadius.circular(8)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 14, color: c), const SizedBox(width: 6)],
            Text(
              label,
              style: twText(12, weight: FontWeight.w600, color: c),
            ),
          ],
        ),
      );
    },
  );
}
