import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import 'real_estate_api.dart';
import 'real_estate_widgets.dart';

/// real-estate-categories/CreateRealEstateListingCategoryModal.jsx.

const realEstateCategoryOptions = [
  /*tr*/ 'Apartments',
  /*tr*/ 'Villas',
  /*tr*/ 'Commercial',
  /*tr*/ 'Land & Plots',
  /*tr*/ 'Office Spaces',
  /*tr*/ 'Short Lets',
  /*tr*/ 'Warehouses',
  /*tr*/ 'Student Housing',
  /*tr*/ 'Luxury Homes',
  /*tr*/ 'Affordable Housing',
  /*tr*/ 'New Developments',
  /*tr*/ 'Foreclosures',
];

/// `projects.filter(p => p.type === 'website' || p.type === 'mobile_app')`
/// as `<option>`s, with the disabled "none found" row.
List<ReOption> projectOptions(List<Map<String, dynamic>> projects) {
  final filtered = projects.where((p) => p['type'] == 'website' || p['type'] == 'mobile_app').toList();
  return [
    ReOption('', 'Select Project'.tr),
    for (final p in filtered)
      ReOption('${p['id']}', '{name} ({type})'.trf({'name': p['name'] ?? '', 'type': p['type'] == 'website' ? 'Website'.tr : 'Mobile App'.tr})),
    if (filtered.isEmpty) ReOption('', 'No website or mobile app projects found'.tr, disabled: true),
  ];
}

/// Opens the category drawer. [edit] is the raw category for edit mode.
/// [closeOnCreate]: the listing modal closes it the moment a category exists.
Future<void> showRealEstateCategoryDialog(
  BuildContext context, {
  Map<String, dynamic>? edit,
  ValueChanged<Map<String, dynamic>>? onCreated,
  ValueChanged<Map<String, dynamic>>? onUpdated,
  bool closeOnCreate = false,
}) =>
    showRealEstateDrawer<void>(
      context,
      entrance: DrawerEntrance.scaleIn,
      builder: (_) => RealEstateCategoryDialog(
        edit: edit,
        onCreated: onCreated,
        onUpdated: onUpdated,
        closeOnCreate: closeOnCreate,
      ),
    );

class RealEstateCategoryDialog extends ConsumerStatefulWidget {
  const RealEstateCategoryDialog({super.key, this.edit, this.onCreated, this.onUpdated, this.closeOnCreate = false});

  final Map<String, dynamic>? edit;
  final ValueChanged<Map<String, dynamic>>? onCreated;
  final ValueChanged<Map<String, dynamic>>? onUpdated;
  final bool closeOnCreate;

  @override
  ConsumerState<RealEstateCategoryDialog> createState() => _RealEstateCategoryDialogState();
}

class _RealEstateCategoryDialogState extends ConsumerState<RealEstateCategoryDialog>
    with ReToastHost<RealEstateCategoryDialog> {
  bool get _isEdit => widget.edit != null;

  String _projectId = '';
  String _categoryName = '';
  String _status = 'Published';
  final _name = TextEditingController();
  final _description = TextEditingController();

  List<Map<String, dynamic>> _projects = const [];
  bool _projectsLoading = true;
  String? _projectsError;
  bool _loading = false;
  Timer? _closeTimer;

  @override
  void initState() {
    super.initState();
    _fetchProjects();
    final raw = widget.edit;
    if (raw != null) {
      _projectId = jsStr(raw['project_id']);
      _categoryName = '${raw['name'] ?? ''}';
      _name.text = _categoryName;
      _description.text = '${raw['description'] ?? ''}';
      _status = raw['status'] == 'Published' || raw['status'] == 'published' ? 'Published' : 'Pending';
    }
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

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

  Future<void> _submit() async {
    if (_loading || _projectsLoading) return;
    if (_categoryName.isEmpty) return showDrawerToast('Please select a Category'.tr, error: true);
    if (_projectId.isEmpty) return showDrawerToast('Please select a Project'.tr, error: true);

    setState(() => _loading = true);
    final api = ref.read(realEstateApiProvider);
    try {
      if (_isEdit) {
        final data = await api.updateCategory(widget.edit!['id'],
            name: _categoryName, description: _description.text.trim(), projectId: _projectId, status: _status);
        if (!mounted) return;
        showDrawerToast('Category updated successfully!'.tr);
        widget.onUpdated?.call(data);
      } else {
        final data = await api.createCategory(
            name: _categoryName, description: _description.text.trim(), projectId: _projectId, status: _status);
        if (!mounted) return;
        showDrawerToast('Category created successfully!'.tr);
        widget.onCreated?.call(data);
        if (widget.closeOnCreate) {
          Navigator.of(context).pop();
          return;
        }
      }
      _closeTimer = Timer(const Duration(milliseconds: 1800), () {
        if (mounted) Navigator.of(context).pop();
      });
    } on ApiException catch (e) {
      if (mounted) showDrawerToast(e.message, error: true);
    } catch (e) {
      if (mounted) showDrawerToast('Something went wrong'.tr, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _cancel() {
    if (_loading) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final submitDisabled = _loading || _projectsLoading;
    return PopScope(
      canPop: !_loading,
      child: ReDrawerPanel(
        onEscape: _cancel,
        toast: toast,
        radius: 8,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Align(alignment: Alignment.centerRight, child: ReCloseButton(onTap: _cancel)),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_isEdit ? 'Edit Real Estate Category'.tr : 'Create a New Real Estate Category'.tr,
                  style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 4),
              Text(
                _isEdit
                    ? 'Update the category details below.'.tr
                    : 'Effortlessly Organize and Classify Properties: Add and define new categories to streamline property listings and enhance the browsing experience.'.tr,
                style: twText(14, color: dark ? Tw.gray400 : Tw.gray700),
              ),
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ReLabel('Project'.tr),
                if (_projectsLoading)
                  ReLoadingBox('Loading projects...'.tr)
                else if (_projectsError != null)
                  ReErrorBox(message: _projectsError!, onRetry: _fetchProjects)
                else
                  ReSelect(
                    value: _projectId,
                    options: projectOptions(_projects),
                    hoverAccent: true,
                    // Plain `border` here: Tailwind's default gray-200.
                    border: dark ? Tw.darkBorder : Tw.gray200,
                    onChanged: (v) => setState(() => _projectId = v),
                  ),
                const SizedBox(height: 24),
                ReLabel('Category'.tr),
                if (_isEdit)
                  ReInput(
                    controller: _name,
                    onChanged: (v) => setState(() => _categoryName = v),
                    onSubmitted: (_) => _submit(),
                  )
                else
                  ReSelect(
                    value: _categoryName,
                    hoverAccent: true,
                    options: [
                      ReOption('', 'Select Category'.tr),
                      for (final c in realEstateCategoryOptions) ReOption(c, c.tr),
                    ],
                    onChanged: (v) => setState(() => _categoryName = v),
                  ),
                const SizedBox(height: 24),
                ReLabel('Status'.tr),
                ReSelect(
                  value: _status,
                  hoverAccent: true,
                  options: [ReOption('Published', 'Published'.tr), ReOption('Pending', 'Pending'.tr)],
                  onChanged: (v) => setState(() => _status = v),
                ),
                const SizedBox(height: 24),
                ReLabel('Category Description'.tr),
                ReInput(
                  controller: _description,
                  rows: 12,
                  placeholder: 'Brief description of this category (optional)'.tr,
                ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Row(children: [
              ReSolidButton(
                label: _loading ? (_isEdit ? 'Saving...'.tr : 'Creating...'.tr) : (_isEdit ? 'Save Changes'.tr : 'Create'.tr),
                busy: _loading,
                pill: true,
                horizontalPadding: 20,
                color: Tw.primary600,
                hoverColor: Tw.primary700,
                disabledColor: Tw.primary400,
                onTap: submitDisabled ? null : _submit,
              ),
              const SizedBox(width: 12),
              ReSolidButton(
                label: 'Cancel'.tr,
                pill: true,
                horizontalPadding: 20,
                color: Tw.gray600,
                hoverColor: Tw.gray700,
                disabledOpacity: .6,
                onTap: _loading ? null : _cancel,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
