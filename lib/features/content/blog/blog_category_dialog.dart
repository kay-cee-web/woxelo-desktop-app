import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import 'blog_api.dart';
import 'blog_form_widgets.dart';

/// blog-post-categories/CreateBlogCategoryModal.jsx — the full-height panel
/// on the right for creating or editing a category.

/// Resolves to the saved record (`result.data`) or null when dismissed.
Future<Map<String, dynamic>?> showBlogCategoryDialog(BuildContext context, {BlogCategory? editing}) =>
    showBlogDialog<Map<String, dynamic>>(context, builder: (_) => BlogCategoryDialog(editing: editing));

class BlogCategoryDialog extends ConsumerStatefulWidget {
  const BlogCategoryDialog({super.key, this.editing});

  final BlogCategory? editing;

  @override
  ConsumerState<BlogCategoryDialog> createState() => _BlogCategoryDialogState();
}

class _BlogCategoryDialogState extends ConsumerState<BlogCategoryDialog> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  String _projectId = '';
  String _status = 'Published';

  List<BlogProject> _projects = const [];
  bool _projectsLoading = false;
  String? _projectsError;
  bool _loading = false;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final cat = widget.editing;
    if (cat != null) {
      final raw = cat.raw;
      String pick(Object? a, String b) => a != null && '$a'.isNotEmpty ? '$a' : b;
      _projectId = pick(raw['project_id'], cat.projectId);
      _name.text = pick(raw['name'], cat.name);
      _description.text = pick(raw['description'], cat.description);
      _status = pick(raw['status'], cat.status.isEmpty ? 'Published' : cat.status);
    }
    _loadProjects();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _loadProjects() async {
    setState(() {
      _projectsLoading = true;
      _projectsError = null;
    });
    try {
      final list = await ref.read(blogApiProvider).fetchProjects();
      if (mounted) setState(() => _projects = list);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _projects = const [];
          _projectsError = e.isUnauthorized || e.message.contains('Unauthenticated')
              ? 'Session expired. Please log in again.'.tr
              : e.message;
        });
      }
    } finally {
      if (mounted) setState(() => _projectsLoading = false);
    }
  }

  Future<void> _submit() async {
    if (_loading || _projectsLoading) return;
    final name = _name.text.trim();
    if (name.isEmpty) return showToast(context, 'Please enter a category name'.tr, error: true);
    if (!_isEdit && _projectId.isEmpty) return showToast(context, 'Please select a Project'.tr, error: true);

    setState(() => _loading = true);
    setDialogBusy(context, true);
    final description = _description.text.trim();
    final api = ref.read(blogApiProvider);
    try {
      final Map<String, dynamic> saved;
      if (_isEdit) {
        saved = await api.updateCategory(widget.editing!.id!, {
          'name': name,
          'description': description.isEmpty ? null : description,
          'status': _status,
          if (_projectId.isNotEmpty) 'project_id': _projectId,
        });
      } else {
        saved = await api.createCategory({
          'name': name,
          'description': description.isEmpty ? null : description,
          'project_id': _projectId,
          'status': _status,
        });
      }
      if (!mounted) return;
      setDialogBusy(context, false);
      Navigator.of(context).pop(saved);
      return;
    } on ApiException catch (e) {
      if (mounted) {
        showToast(
            context,
            e.message.isNotEmpty ? e.message : (_isEdit ? 'Failed to update category'.tr : 'Failed to create category'.tr),
            error: true);
      }
    }
    if (!mounted) return;
    setDialogBusy(context, false);
    setState(() => _loading = false);
  }

  void _cancel() {
    if (_loading) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final divider = dark ? Tw.darkBorder : Tw.gray200;
    final busy = _loading || _projectsLoading;
    return Container(
      width: 768,
      height: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Top bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: Align(alignment: Alignment.centerRight, child: BlogCloseButton(onTap: _cancel, tone: true)),
        ),
        // Header
        Container(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: divider))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_isEdit ? 'Edit Blog Category'.tr : 'Create a New Blog Category'.tr,
                style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 4),
            Text('Organize Your Blog Posts by Creating Categories to Improve Navigation and Content Discovery'.tr,
                style: twText(14, color: dark ? Tw.gray400 : Tw.gray700)),
          ]),
        ),
        // Body
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              BlogLabel('Project'.tr, required: !_isEdit, strong: true, bottom: 8),
              _projectField(dark),
              const SizedBox(height: 24),
              BlogLabel('Category Name'.tr, required: true, strong: true, bottom: 8),
              BlogTextField(
                controller: _name,
                style: FieldStyle.category,
                placeholder: 'e.g. Product Updates'.tr,
                maxLength: 100,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 24),
              BlogLabel('Status'.tr, strong: true, bottom: 8),
              BlogSelect(
                value: _status,
                style: FieldStyle.category,
                options: [SelectOption('Published', 'Published'.tr), SelectOption('Pending', 'Pending'.tr)],
                onChanged: (v) => setState(() => _status = v),
              ),
              const SizedBox(height: 24),
              BlogLabel('Category Description'.tr, strong: true, bottom: 8),
              BlogTextField(
                controller: _description,
                lines: 12,
                style: const FieldStyle(radius: 8, vertical: 12),
                placeholder: 'Brief description of this category (optional)'.tr,
              ),
            ]),
          ),
        ),
        // Footer
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: divider))),
          child: Row(children: [
            _PillButton(
              label: _loading
                  ? (_isEdit ? 'Saving...'.tr : 'Creating...'.tr)
                  : (_isEdit ? 'Save Changes'.tr : 'Create'.tr),
              color: busy ? const Color(0xFF6088EC) : Tw.primary600,
              hoverColor: busy ? null : Tw.primary700,
              onTap: busy ? null : _submit,
            ),
            const SizedBox(width: 12),
            _PillButton(label: 'Cancel'.tr, color: Tw.gray600, hoverColor: Tw.gray700, onTap: _cancel),
          ]),
        ),
      ]),
    );
  }

  Widget _projectField(bool dark) {
    if (_projectsLoading) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: dark ? Tw.gray800 : Tw.gray50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
        ),
        child: Row(children: [
          const SpinIcon(size: 20, color: Tw.primary600),
          const SizedBox(width: 8),
          Text('Loading projects...'.tr, style: twText(14, color: Tw.gray500)),
        ]),
      );
    }
    if (_projectsError != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Tw.red300),
        ),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Error: {message}'.trf({'message': _projectsError}), style: twText(14, color: dark ? Tw.red300 : Tw.red700)),
          const SizedBox(width: 8),
          Hoverable(
            onTap: _loadProjects,
            builder: (_) => Text('Retry'.tr,
                style: twText(14, color: const Color(0xFF2563EB), decoration: TextDecoration.underline)),
          ),
        ]),
      );
    }
    final filtered = _projects.where((p) => p.type == 'website' || p.type == 'mobile_app').toList();
    return BlogSelect(
      value: _projectId,
      style: FieldStyle.categoryProject,
      options: [
        SelectOption('', 'Select Project'.tr),
        for (final p in filtered) SelectOption(
            p.id,
            p.type == 'website'
                ? '{name} (Website)'.trf({'name': p.name})
                : '{name} (Mobile App)'.trf({'name': p.name}),
          ),
        if (filtered.isEmpty) SelectOption('', 'No website or mobile app projects found'.tr, disabled: true),
      ],
      onChanged: (v) => setState(() => _projectId = v),
    );
  }
}

/// `px-5 py-2 rounded-full font-semibold text-white`.
class _PillButton extends StatelessWidget {
  const _PillButton({required this.label, required this.color, required this.onTap, this.hoverColor});

  final String label;
  final Color color;
  final Color? hoverColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            color: hover && hoverColor != null ? hoverColor : color,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(label, style: twText(16, weight: FontWeight.w600, color: Tw.white)),
        ),
      );
}
