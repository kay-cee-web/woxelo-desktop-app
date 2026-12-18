import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../gallery/image_gallery.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, TwButton, DashedBorderPainter;
import 'add_category_dialog.dart';
import 'product_widgets.dart';
import 'products_data.dart';

/// product-management/AddProductModal.jsx.

/// The value is sent to the server; the label is translated where shown.
const productCurrencies = [
  /*tr*/ 'Cuban Peso (CUP) - \$', /*tr*/ 'US Dollar (USD) - \$', /*tr*/ 'Euro (EUR) - €',
  /*tr*/ 'British Pound (GBP) - £', /*tr*/ 'Japanese Yen (JPY) - ¥', /*tr*/ 'Canadian Dollar (CAD) - \$',
  /*tr*/ 'Australian Dollar (AUD) - \$', /*tr*/ 'Swiss Franc (CHF) - Fr', /*tr*/ 'Chinese Yuan (CNY) - ¥',
  /*tr*/ 'Indian Rupee (INR) - ₹', /*tr*/ 'Mexican Peso (MXN) - \$', /*tr*/ 'Brazilian Real (BRL) - R\$',
  /*tr*/ 'South African Rand (ZAR) - R', /*tr*/ 'Nigerian Naira (NGN) - ₦', /*tr*/ 'Singapore Dollar (SGD) - \$',
];

const productLabels = [
  SelectOption('featured', /*tr*/ 'Featured'),
  SelectOption('bestsellers', /*tr*/ 'Bestsellers'),
  SelectOption('trending', /*tr*/ 'Trending'),
  SelectOption('new_arrivals', /*tr*/ 'New Arrivals'),
  SelectOption('staff_picks', /*tr*/ 'Staff Picks'),
];

final _imageUrl = RegExp(r'''^https?://[^\s"'\\]+\.(webp|jpe?g|png|gif|avif|svg)(\?[^\s"'\\]*)?$''', caseSensitive: false);

/// The edit-mode unwrapping of `other_images`: plain array, JSON array, JSON
/// string or comma list; anything not already a full image URL is dropped.
List<String> parseOtherImages(Json raw) {
  dynamic v = [raw['other_images_url'], raw['other_images'], raw['otherImages']].firstWhere(truthy, orElse: () => null);
  for (var i = 0; i < 5 && v is String; i++) {
    try {
      final next = jsonDecode(v);
      if (next == v) break;
      v = next;
    } catch (_) {
      break;
    }
  }
  final List items = v is List ? v : (v is String ? v.split(',') : const []);
  return items.whereType<String>().map((s) => s.trim()).where(_imageUrl.hasMatch).toList();
}

/// Opens the product sheet. [onSaved] runs once a create/update succeeds.
Future<void> showAddProductDialog(BuildContext context, {Json? editProduct, VoidCallback? onSaved}) =>
    showSideSheet<void>(context, builder: (_) => AddProductDialog(editProduct: editProduct, onSaved: onSaved));

class AddProductDialog extends ConsumerStatefulWidget {
  const AddProductDialog({super.key, this.editProduct, this.onSaved});

  /// The raw product row.
  final Json? editProduct;
  final VoidCallback? onSaved;

  @override
  ConsumerState<AddProductDialog> createState() => _AddProductDialogState();
}

class _AddProductDialogState extends ConsumerState<AddProductDialog> with SheetToast {
  bool get _edit => widget.editProduct != null;

  String _tab = 'basic';
  List<Json> _projects = [];
  bool _projectsLoading = false;
  List<Json> _categories = [];
  bool _categoriesLoading = false;
  bool _loading = false;
  bool _closing = false;
  String? _productImagePreview;
  ProductForm _form = ProductForm();

  final _actualPrice = TextEditingController();
  final _discountPrice = TextEditingController();
  final _sku = TextEditingController();
  final _sizes = TextEditingController();
  final _name = TextEditingController();
  final _tags = TextEditingController();
  final _description = TextEditingController();
  String _paragraph = 'Paragraph';

  @override
  void initState() {
    super.initState();
    _syncControllers();
    _init();
  }

  @override
  void dispose() {
    for (final c in [_actualPrice, _discountPrice, _sku, _sizes, _name, _tags, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncControllers() {
    _actualPrice.text = _form.actualPrice;
    _discountPrice.text = _form.discountPrice;
    _sku.text = _form.sku;
    _sizes.text = _form.productSizes;
    _name.text = _form.productName;
    _tags.text = _form.productTags;
    _description.text = _form.productDescription;
  }

  void _readControllers() {
    _form
      ..actualPrice = _actualPrice.text
      ..discountPrice = _discountPrice.text
      ..sku = _sku.text
      ..productSizes = _sizes.text
      ..productName = _name.text
      ..productTags = _tags.text
      ..productDescription = _description.text;
  }

  Future<List<Json>> _loadProjects() async {
    setState(() => _projectsLoading = true);
    List<Json> list = const [];
    try {
      list = await ref.read(productsApiProvider).fetchProjects();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _projects = list;
        _projectsLoading = false;
      });
    }
    return list;
  }

  Future<List<Json>> _loadCategories() async {
    setState(() => _categoriesLoading = true);
    List<Json> list = const [];
    try {
      list = await ref.read(productsApiProvider).fetchCategories();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _categories = list;
        _categoriesLoading = false;
      });
    }
    return list;
  }

  String _s(Object? v) => truthy(v) ? '$v' : '';

  Future<void> _init() async {
    final results = await Future.wait([_loadProjects(), _loadCategories()]);
    if (!mounted) return;
    final raw = widget.editProduct;
    if (raw == null) return;
    final projectList = results[0];
    final categoryList = results[1];
    final existingOtherImages = parseOtherImages(raw);

    final rawProjectId = _s(raw['project_id']).isNotEmpty
        ? _s(raw['project_id'])
        : (_s(raw['websitebuilder_id']).isNotEmpty ? _s(raw['websitebuilder_id']) : _s(raw['mobileapp_id']));
    final matchedProject = projectList
        .where((p) => '${p['id']}' == rawProjectId || (p['item'] is Map && '${(p['item'] as Map)['id']}' == rawProjectId))
        .firstOrNull;
    final categoryId = _s(raw['productcategory_id']).isNotEmpty ? _s(raw['productcategory_id']) : _s(raw['category_id']);
    final matchedCategory = categoryList.where((c) => '${c['id']}' == categoryId).firstOrNull;
    final rawCurrency = raw['currrency'] == null ? '' : '${raw['currrency']}';
    final matchedCurrency = productCurrencies.where((c) => c.contains('($rawCurrency)')).firstOrNull ??
        productCurrencies.where((c) => c.startsWith(rawCurrency)).firstOrNull ??
        'Cuban Peso (CUP) - \$';
    final schedule = _s(raw['scheduledatetime']);

    setState(() {
      _productImagePreview = [raw['feature_image_url'], raw['feature_image'], raw['image_url']]
          .where(truthy)
          .map((v) => '$v')
          .firstOrNull;
      _form = ProductForm(
        projectId: matchedProject != null ? '${matchedProject['id']}' : rawProjectId,
        projectType: truthy(raw['mobileapp_id']) ? 'mobile_app' : 'website',
        category: matchedCategory != null ? '${matchedCategory['id']}' : categoryId,
        otherImages: existingOtherImages,
        currency: matchedCurrency,
        actualPrice: _s(raw['base_price']),
        discountPrice: _s(raw['discount_price']),
        label: _s(raw['productlabel']).isEmpty ? 'featured' : _s(raw['productlabel']),
        productSizes: _s(raw['product_sizes']).isNotEmpty ? _s(raw['product_sizes']) : _s(raw['sizes']),
        publishStatus: raw['status'] == 1 || raw['status'] == 'Published' ? 'Published' : 'Pending',
        productName: _s(raw['name']),
        productTags: _s(raw['tags']),
        productDescription: _s(raw['description']),
        sku: _s(raw['sku']),
        scheduledatetime: schedule.isNotEmpty ? schedule.substring(0, schedule.length < 16 ? schedule.length : 16) : null,
      );
      _syncControllers();
      _tab = 'basic';
    });
  }

  void _cancel() {
    if (_loading || _closing) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  void _nextStep() {
    if (_tab != 'basic') return;
    if (_form.projectId.isEmpty) return showSheetToast('Please select a Project'.tr, error: true);
    setState(() => _tab = 'details');
  }

  Future<void> _openLibrary(String target) async {
    final image = await showImageGallery(context);
    if (image == null || !mounted) return;
    setState(() {
      if (target == 'product') {
        _productImagePreview = image.url;
        _form.productImage = image.url;
      } else {
        _form.otherImages = [..._form.otherImages, image.url];
      }
    });
  }

  Future<void> _newCategory() async {
    Json? created;
    await showAddCategoryDialog(context, closeOnSave: true, onCreated: (c) => created = c);
    if (created == null || !mounted) return;
    final list = await _loadCategories();
    if (!mounted) return;
    final match = list.where((c) => '${c['id']}' == '${created!['id']}').firstOrNull ?? created!;
    if (truthy(match['id'])) setState(() => _form.category = '${match['id']}');
    showSheetToast('Category created successfully!'.tr);
  }

  Future<void> _submit() async {
    if (_loading) return;
    _readControllers();
    if (_form.projectId.isEmpty) {
      setState(() => _tab = 'basic');
      return showSheetToast('Please select a Project'.tr, error: true);
    }
    if (_form.productName.trim().isEmpty) return showSheetToast('Please enter a Product Name'.tr, error: true);

    setState(() => _loading = true);
    // handleSubmit hands the API the currency *symbol* ('$' from
    // 'US Dollar (USD) - $'), which is what the backend then stores.
    final parts = _form.currency.split(' - ');
    final submit = _form.copy()..currency = parts.length > 1 ? parts[1] : _form.currency;
    final api = ref.read(productsApiProvider);
    try {
      if (_edit) {
        await api.updateProduct(widget.editProduct!['id'], submit);
      } else {
        await api.createProduct(submit);
      }
      if (!mounted) return;
      setState(() => _loading = false);
      showSheetToast(_edit ? 'Product updated successfully!'.tr : 'Product created successfully!'.tr);
      widget.onSaved?.call();
      await Future<void>.delayed(const Duration(milliseconds: 1800));
      if (mounted) _cancel();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showSheetToast(e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      showSheetToast('Something went wrong'.tr, error: true);
    }
  }

  void _enter() => _tab == 'basic' ? _nextStep() : _submit();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final divider = BorderSide(color: dark ? Tw.darkBorder : Tw.gray200);

    return PopScope(
      canPop: !_loading,
      child: SideSheetFrame(
        onEscape: _cancel,
        toast: toastWidget,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Align(alignment: Alignment.centerRight, child: SheetCloseButton(onTap: _cancel)),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            decoration: BoxDecoration(border: Border(bottom: divider)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_edit ? 'Edit Product'.tr : 'Add New Product'.tr,
                  style: TextStyle(
                      fontSize: 30, height: 36 / 30, fontWeight: FontWeight.w700, color: dark ? Colors.white : Tw.gray900)),
              const SizedBox(height: 4),
              Text(
                  _edit
                      ? 'Update the product details below.'.tr
                      : 'Seamlessly Introduce New Items to Your Inventory with Detailed Descriptions and Specifications.'.tr,
                  style: TextStyle(fontSize: 14, height: 20 / 14, color: dark ? Tw.gray400 : Tw.gray700)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: Row(children: [
              for (final (i, (key, label, icon)) in const [
                ('basic', /*tr*/ 'Basic Information', LucideIcons.idCard),
                ('details', /*tr*/ 'Product Details', LucideIcons.info),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 16),
                Expanded(
                  child: Hoverable(
                    onTap: () {
                      _readControllers();
                      setState(() => _tab = key);
                    },
                    builder: (hover) {
                      final active = _tab == key;
                      final fg = active ? Colors.white : (dark ? Tw.gray400 : Tw.gray600);
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                        decoration: BoxDecoration(
                          color: active
                              ? Tw.primary600
                              : hover
                                  ? (dark ? Tw.gray700 : Tw.gray200)
                                  : (dark ? Tw.darkBg : Tw.gray100),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: active ? Tw.shadowLg : null,
                        ),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(icon, size: 20, color: fg),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(label.tr,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: fg)),
                          ),
                        ]),
                      );
                    },
                  ),
                ),
              ],
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
              child: _tab == 'basic' ? _basic(context) : _details(context),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: dark ? Tw.darkCard : Colors.white, border: Border(top: divider)),
            child: Row(children: [
              SheetButton(
                label: 'First'.tr,
                onTap: _loading
                    ? null
                    : () {
                        _readControllers();
                        setState(() => _tab = 'basic');
                      },
                color: Tw.gray400,
                hoverColor: Tw.gray500,
              ),
              // justify-between: the middle pair centred, wrapping on a narrow sheet.
              Expanded(
                child: Center(
                  child: Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    SheetButton(
                      label: 'Back To Previous'.tr,
                      onTap: _tab == 'basic' || _loading
                          ? null
                          : () {
                              _readControllers();
                              setState(() => _tab = 'basic');
                            },
                      color: Tw.gray400,
                      hoverColor: Tw.gray500,
                    ),
                    SheetButton(
                      label: 'Next Step'.tr,
                      onTap: _tab == 'details' || _loading
                          ? null
                          : () {
                              _readControllers();
                              _nextStep();
                            },
                      color: Tw.gray600,
                      hoverColor: Tw.gray700,
                    ),
                  ]),
                ),
              ),
              SheetButton(
                label: _loading ? 'Saving...'.tr : (_edit ? 'Save Changes'.tr : 'Finish'.tr),
                busy: _loading,
                onTap: _loading ? null : _submit,
                color: Tw.primary600,
                hoverColor: Tw.primary700,
                disabledColor: Tw.primary400,
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _progress(double fraction) {
    final dark = context.isDark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 4,
        color: dark ? Tw.darkBorder : Tw.gray200,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: fraction,
          child: Container(decoration: BoxDecoration(color: Tw.teal500, borderRadius: BorderRadius.circular(999))),
        ),
      ),
    );
  }

  /// `grid grid-cols-2 gap-6` — a pair of cells side by side.
  Widget _pair(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: a),
        const SizedBox(width: 24),
        Expanded(child: b),
      ]);

  Widget _basic(BuildContext context) {
    final projects = storeProjects(_projects);
    const gap = SizedBox(height: 24);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _progress(.5),
      gap,
      FieldLabel('Project'.tr, required: true),
      if (_projectsLoading)
        LoadingField('Loading projects...'.tr)
      else
        WebSelect(
          value: _form.projectId,
          hoverPrimary: true,
          onChanged: (v) => setState(() {
            final selected = _projects.where((p) => '${p['id']}' == v).firstOrNull;
            _form.projectId = v;
            _form.projectType = selected == null || !truthy(selected['type']) ? 'website' : '${selected['type']}';
          }),
          options: [
            SelectOption('', 'Select Project'.tr),
            for (final p in projects) SelectOption('${p['id']}', projectOptionLabel(p)),
          ],
        ),
      gap,
      _pair(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(child: FieldLabel('Product Category'.tr, bottom: 0)),
              Hoverable(
                onTap: _newCategory,
                tooltip: 'Create a product category'.tr,
                builder: (hover) {
                  final c = hover ? Tw.primary700 : Tw.primary600;
                  return Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.plus, size: 14, color: c),
                    const SizedBox(width: 4),
                    Text('New Category'.tr, style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: c)),
                  ]);
                },
              ),
            ]),
          ),
          if (_categoriesLoading)
            LoadingField('Loading categories...'.tr, iconSize: 16)
          else
            WebSelect(
              value: _form.category,
              onChanged: (v) => setState(() => _form.category = v),
              options: [
                SelectOption('', 'Select Category'.tr),
                for (final c in _categories) SelectOption('${c['id']}', '${c['name']}'),
              ],
            ),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FieldLabel('Currency'.tr),
          WebSelect(
            value: _form.currency,
            onChanged: (v) => setState(() => _form.currency = v),
            options: [for (final c in productCurrencies) SelectOption(c, c.tr)],
          ),
        ]),
      ),
      gap,
      FieldLabel('Product Image'.tr, note: _edit ? '(leave blank to keep current)'.tr : null),
      if (_productImagePreview != null)
        _ProductImagePreview(
          url: _productImagePreview!,
          onChange: () => _openLibrary('product'),
          onRemove: () => setState(() {
            _productImagePreview = null;
            _form.productImage = null;
          }),
        )
      else
        _DashedButton(
          height: 128,
          radius: 12,
          onTap: () => _openLibrary('product'),
          builder: (c) => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(LucideIcons.image, size: 24, color: c),
            const SizedBox(height: 8),
            Text('Click to open Image Library'.tr,
                style: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: c)),
            const SizedBox(height: 8),
            Text('Search Pexels, upload, or use your gallery'.tr, style: TextStyle(fontSize: 12, height: 16 / 12, color: c)),
          ]),
        ),
      gap,
      FieldLabel('Other Images'.tr),
      Wrap(spacing: 12, runSpacing: 12, children: [
        for (final (i, url) in _form.otherImages.indexed)
          _OtherImageTile(
            url: url,
            onRemove: () => setState(() => _form.otherImages = [..._form.otherImages]..removeAt(i)),
          ),
        _DashedButton(
          width: 96,
          height: 96,
          radius: 8,
          onTap: () => _openLibrary('other'),
          builder: (c) => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(LucideIcons.plus, size: 20, color: c),
            const SizedBox(height: 4),
            Text('Add Image'.tr, style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500, color: c)),
          ]),
        ),
      ]),
      if (_form.otherImages.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              _form.otherImages.length == 1
                  ? '1 image selected'.tr
                  : '{n} images selected'.trf({'n': _form.otherImages.length}),
              style: const TextStyle(fontSize: 12, height: 16 / 12, color: Tw.gray400)),
        ),
      gap,
      _pair(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FieldLabel('Product Actual Price'.tr),
          WebInput(controller: _actualPrice, hint: 'e.g. 2000'.tr, onSubmitted: _enter),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FieldLabel('Product Discount Price'.tr),
          WebInput(controller: _discountPrice, hint: 'e.g. 1800'.tr, onSubmitted: _enter),
        ]),
      ),
      gap,
      _pair(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FieldLabel('Choose a Label'.tr),
          WebSelect(value: _form.label, options: [for (final o in productLabels) SelectOption(o.value, o.label.tr)], onChanged: (v) => setState(() => _form.label = v)),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FieldLabel('SKU / License Code'.tr),
          WebInput(controller: _sku, hint: 'e.g. SKU-ABC123'.tr, onSubmitted: _enter),
        ]),
      ),
      gap,
      _pair(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FieldLabel('Schedule Date & Time'.tr),
          DateTimeField(value: _form.scheduledatetime, onChanged: (v) => setState(() => _form.scheduledatetime = v)),
        ]),
        const SizedBox(),
      ),
    ]);
  }

  Widget _details(BuildContext context) {
    final dark = context.isDark;
    const gap = SizedBox(height: 24);
    final frame = dark ? Tw.darkBorder : Tw.gray300;
    Widget menuButton(String label) => TwButton(
          onTap: () {},
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          radius: 4,
          hoverColor: dark ? Tw.darkBg : Tw.gray100,
          child: Text(label, style: TextStyle(fontSize: 14, height: 20 / 14, color: dark ? Tw.gray300 : Tw.gray700)),
        );
    Widget styleButton(String label, TextStyle style, String tooltip) => TwButton(
          onTap: () {},
          tooltip: tooltip,
          padding: const EdgeInsets.all(4),
          radius: 4,
          hoverColor: dark ? Tw.darkBg : Tw.gray100,
          child: Text(label, style: style.copyWith(fontSize: 16, height: 24 / 16, color: dark ? Tw.gray300 : Tw.gray700)),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _progress(1),
      gap,
      _pair(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FieldLabel('Product Sizes (Separated by Comma)'.tr),
          WebInput(controller: _sizes, hint: 'e.g. S, M, L, XL'.tr, onSubmitted: _enter),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FieldLabel('Publish Status'.tr),
          WebSelect(
            value: _form.publishStatus,
            onChanged: (v) => setState(() => _form.publishStatus = v),
            options: [SelectOption('Published', 'Published'.tr), SelectOption('Pending', 'Pending'.tr)],
          ),
        ]),
      ),
      gap,
      FieldLabel('Product Name'.tr, required: true),
      WebInput(controller: _name, hint: 'Product name'.tr, onSubmitted: _enter),
      gap,
      FieldLabel('Product Tags (Separated by Comma)'.tr),
      WebInput(controller: _tags, rows: 4, hint: 'e.g. fashion, summer, sale'.tr),
      gap,
      FieldLabel('Product Description'.tr),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.darkBg : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: frame),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: frame))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(spacing: 4, runSpacing: 4, children: [
                  for (final m in const [/*tr*/ 'File', /*tr*/ 'Edit', /*tr*/ 'View', /*tr*/ 'Insert', /*tr*/ 'Format', /*tr*/ 'Tools', /*tr*/ 'Table', /*tr*/ 'Help'])
                    menuButton(m.tr),
                ]),
              ),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200))),
                child: Row(children: [
                  WebSelect(
                    dense: true,
                    value: _paragraph,
                    onChanged: (v) => setState(() => _paragraph = v),
                    options: [
                      SelectOption('Paragraph', 'Paragraph'.tr),
                      SelectOption('Heading 1', 'Heading 1'.tr),
                      SelectOption('Heading 2', 'Heading 2'.tr),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Container(width: 1, height: 24, color: frame),
                  const SizedBox(width: 8),
                  styleButton('B', const TextStyle(fontWeight: FontWeight.w700), 'Bold'.tr),
                  const SizedBox(width: 8),
                  styleButton('I', const TextStyle(fontStyle: FontStyle.italic), 'Italic'.tr),
                ]),
              ),
            ]),
          ),
          WebInput(controller: _description, rows: 8, fontSize: 16, bare: true),
        ]),
      ),
    ]);
  }
}

/// The h-44 preview with Change / Remove on hover.
class _ProductImagePreview extends StatelessWidget {
  const _ProductImagePreview({required this.url, required this.onChange, required this.onRemove});

  final String url;
  final VoidCallback onChange;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      builder: (hover) => Container(
        height: 176,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        ),
        child: Stack(fit: StackFit.expand, children: [
          CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => ColoredBox(color: dark ? Tw.darkBg : Tw.gray100),
          ),
          AnimatedOpacity(
            opacity: hover || kTouchUi ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: IgnorePointer(
              ignoring: !(hover || kTouchUi),
              child: ColoredBox(
                color: const Color(0x66000000),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  TwButton(
                    onTap: onChange,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    color: const Color(0xE6FFFFFF),
                    hoverColor: Colors.white,
                    shadow: Tw.shadow,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(LucideIcons.pencil, size: 14, color: Tw.gray800),
                      const SizedBox(width: 6),
                      Text('Change'.tr, style: const TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: Tw.gray800)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  TwButton(
                    onTap: onRemove,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    color: const Color(0xE6EF4444),
                    hoverColor: Tw.red600,
                    shadow: Tw.shadow,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(LucideIcons.x, size: 14, color: Colors.white),
                      const SizedBox(width: 6),
                      Text('Remove'.tr, style: const TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: Colors.white)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// A 96×96 "Other Images" thumbnail with the hover remove dot.
class _OtherImageTile extends StatelessWidget {
  const _OtherImageTile({required this.url, required this.onRemove});

  final String url;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      builder: (hover) => Container(
        width: 96,
        height: 96,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        ),
        child: Stack(fit: StackFit.expand, children: [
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
              child: TwButton(
                onTap: onRemove,
                tooltip: 'Remove image'.tr,
                width: 20,
                height: 20,
                radius: 999,
                alignment: Alignment.center,
                color: Tw.red500,
                hoverColor: Tw.red600,
                child: const Icon(LucideIcons.x, size: 12, color: Colors.white),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// `border-2 border-dashed border-gray-300 hover:border-primary-400
/// hover:text-primary-500` pick buttons.
class _DashedButton extends StatelessWidget {
  const _DashedButton({required this.height, required this.radius, required this.onTap, required this.builder, this.width});

  final double? width;
  final double height;
  final double radius;
  final VoidCallback onTap;
  final Widget Function(Color color) builder;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => CustomPaint(
        painter: DashedBorderPainter(
          color: hover ? Tw.primary400 : (dark ? Tw.darkBorder : Tw.gray300),
          radius: radius,
          strokeWidth: 2,
        ),
        child: SizedBox(
          width: width ?? double.infinity,
          height: height,
          child: builder(hover ? Tw.primary500 : Tw.gray400),
        ),
      ),
    );
  }
}
