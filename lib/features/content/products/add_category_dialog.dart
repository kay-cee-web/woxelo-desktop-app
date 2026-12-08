import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show Tw;
import 'product_widgets.dart';
import 'products_data.dart';

/// products-categories/AddCategoryModal.jsx.
const categoryOptions = [
  /*tr*/ 'Electronics',
  /*tr*/ 'Clothing & Apparel',
  /*tr*/ 'Home & Garden',
  /*tr*/ 'Sports & Outdoors',
  /*tr*/ 'Health & Beauty',
  /*tr*/ 'Toys & Games',
  /*tr*/ 'Books & Media',
  /*tr*/ 'Automotive',
  /*tr*/ 'Food & Groceries',
  /*tr*/ 'Jewelry & Accessories',
  /*tr*/ 'Office Supplies',
  /*tr*/ 'Pet Supplies',
];

/// Opens the category sheet. [onCreated] / [onUpdated] get the saved record
/// as soon as the request succeeds; the sheet then shows its toast and closes
/// 1.8 s later, unless [closeOnSave] (the product modal closes it at once).
Future<void> showAddCategoryDialog(
  BuildContext context, {
  Json? editCategory,
  ValueChanged<Json>? onCreated,
  ValueChanged<Json>? onUpdated,
  bool closeOnSave = false,
}) =>
    showSideSheet<void>(
      context,
      slide: false,
      builder: (_) => AddCategoryDialog(
        editCategory: editCategory,
        onCreated: onCreated,
        onUpdated: onUpdated,
        closeOnSave: closeOnSave,
      ),
    );

class AddCategoryDialog extends ConsumerStatefulWidget {
  const AddCategoryDialog({super.key, this.editCategory, this.onCreated, this.onUpdated, this.closeOnSave = false});

  /// The page's raw category row.
  final Json? editCategory;
  final ValueChanged<Json>? onCreated;
  final ValueChanged<Json>? onUpdated;
  final bool closeOnSave;

  @override
  ConsumerState<AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends ConsumerState<AddCategoryDialog> with SheetToast {
  bool get _edit => widget.editCategory != null;

  late String _projectId;
  late String _categoryName;
  late String _status;
  late final _name = TextEditingController(text: _categoryName);
  late final _description = TextEditingController();
  bool _loading = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    final raw = widget.editCategory;
    _projectId = raw == null || !truthy(raw['project_id']) ? '' : '${raw['project_id']}';
    _categoryName = raw == null || !truthy(raw['name']) ? '' : '${raw['name']}';
    _status = raw == null || !truthy(raw['status']) ? 'Published' : '${raw['status']}';
    _description.text = raw == null || !truthy(raw['description']) ? '' : '${raw['description']}';
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _cancel() {
    if (_loading || _closing) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (_categoryName.isEmpty) return showSheetToast('Please select a Category'.tr, error: true);
    if (_projectId.isEmpty) return showSheetToast('Please select a Project'.tr, error: true);

    setState(() => _loading = true);
    final form = CategoryForm(
      projectId: _projectId,
      categoryName: _categoryName,
      categoryDescription: _description.text.trim(),
      status: _status,
    );
    final api = ref.read(productsApiProvider);
    try {
      final saved = _edit ? await api.updateCategory(widget.editCategory!['id'], form) : await api.createCategory(form);
      if (!mounted) return;
      setState(() => _loading = false);
      showSheetToast(_edit ? 'Category updated successfully!'.tr : 'Category created successfully!'.tr);
      if (_edit) {
        widget.onUpdated?.call(saved);
      } else {
        widget.onCreated?.call(saved);
      }
      if (widget.closeOnSave) {
        _cancel();
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 1800));
        if (mounted) _cancel();
      }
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

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final projects = ref.watch(productProjectsProvider);
    final projectsLoading = projects.isLoading;
    final divider = BorderSide(color: dark ? Tw.darkBorder : Tw.gray200);

    final Widget projectField;
    if (projectsLoading) {
      projectField = LoadingField('Loading projects...'.tr);
    } else if (projects.hasError) {
      final message = projects.error is ApiException ? (projects.error as ApiException).message : '${projects.error}';
      projectField = Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Tw.red300),
        ),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Error: {message}'.trf({'message': message}), style: TextStyle(fontSize: 14, height: 20 / 14, color: dark ? Tw.red300 : Tw.red700)),
          const SizedBox(width: 8),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => ref.invalidate(productProjectsProvider),
              child: Text('Retry'.tr,
                  style: const TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      color: Color(0xFF2563EB),
                      decoration: TextDecoration.underline,
                      decorationColor: Color(0xFF2563EB))),
            ),
          ),
        ]),
      );
    } else {
      final list = storeProjects(projects.value ?? const []);
      projectField = WebSelect(
        value: _projectId,
        hoverPrimary: true,
        border: Tw.gray200,
        onChanged: (v) => setState(() => _projectId = v),
        options: [
          SelectOption('', 'Select Project'.tr),
          for (final p in list) SelectOption('${p['id']}', projectOptionLabel(p)),
          if (list.isEmpty) SelectOption('', 'No website or mobile app projects found'.tr, disabled: true),
        ],
      );
    }

    final disabled = _loading || projectsLoading;

    return PopScope(
      canPop: !_loading,
      child: SideSheetFrame(
        radius: 8,
        onEscape: _cancel,
        toast: toastWidget,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Align(alignment: Alignment.centerRight, child: SheetCloseButton(onTap: _cancel)),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            decoration: BoxDecoration(border: Border(bottom: divider)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_edit ? 'Edit Product Category'.tr : 'Create a New Product Category'.tr,
                  style: TextStyle(
                      fontSize: 30, height: 36 / 30, fontWeight: FontWeight.w700, color: dark ? Colors.white : Tw.gray900)),
              const SizedBox(height: 4),
              Text(
                  _edit
                      ? 'Update the category details below.'.tr
                      : 'Organize Your Products by Creating Categories to Simplify Browsing and Improve Customer Experience'.tr,
                  style: TextStyle(fontSize: 14, height: 20 / 14, color: dark ? Tw.gray400 : Tw.gray600)),
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                FieldLabel('Project'.tr),
                projectField,
                const SizedBox(height: 24),
                FieldLabel('Category'.tr, required: true),
                if (_edit)
                  WebInput(
                    controller: _name,
                    hoverPrimary: true,
                    onChanged: (v) => _categoryName = v,
                    onSubmitted: _submit,
                  )
                else
                  WebSelect(
                    value: _categoryName,
                    hoverPrimary: true,
                    onChanged: (v) => setState(() => _categoryName = v),
                    options: [
                      SelectOption('', 'Select Category'.tr),
                      for (final c in categoryOptions) SelectOption(c, c.tr),
                    ],
                  ),
                const SizedBox(height: 24),
                FieldLabel('Status'.tr),
                WebSelect(
                  value: _status,
                  hoverPrimary: true,
                  onChanged: (v) => setState(() => _status = v),
                  options: [SelectOption('Published', 'Published'.tr), SelectOption('Pending', 'Pending'.tr)],
                ),
                const SizedBox(height: 24),
                FieldLabel('Category Description'.tr),
                WebInput(
                  controller: _description,
                  rows: 12,
                  hint: 'Brief description of this category (optional)'.tr,
                ),
              ]),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(border: Border(top: divider)),
            child: Row(children: [
              SheetButton(
                label: _loading ? (_edit ? 'Saving...'.tr : 'Creating...'.tr) : (_edit ? 'Save Changes'.tr : 'Create'.tr),
                busy: _loading,
                pill: true,
                horizontal: 20,
                onTap: disabled ? null : _submit,
                color: Tw.primary600,
                hoverColor: Tw.primary700,
                disabledColor: Tw.primary400,
              ),
              const SizedBox(width: 12),
              SheetButton(
                label: 'Cancel'.tr,
                pill: true,
                horizontal: 20,
                onTap: _loading ? null : _cancel,
                color: Tw.gray600,
                hoverColor: Tw.gray700,
                disabledOpacity: .6,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
