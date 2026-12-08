import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../projects/widgets/react_project_card.dart';
import 'templates_api.dart';

/// TemplateDetailsDialog in ReactTemplateDialogs.jsx: "Save as a template" on
/// a project, or with [editing] "Template details" on a template — the name,
/// category and description the gallery shows. True when saved.
Future<bool> showTemplateDetailsDialog(
  BuildContext context, {
  required TemplateProduct product,
  required String slug,
  required String name,
  required bool editing,
  String description = '',
  String? category,
}) async =>
    await showWoxeloDialog<bool>(
      context,
      builder: (_) => TemplateDetailsDialog(
        product: product,
        slug: slug,
        projectName: name,
        editing: editing,
        description: description,
        category: category,
      ),
    ) ??
    false;

class TemplateDetailsDialog extends ConsumerStatefulWidget {
  const TemplateDetailsDialog({
    super.key,
    required this.product,
    required this.slug,
    required this.projectName,
    required this.editing,
    this.description = '',
    this.category,
  });

  final TemplateProduct product;
  final String slug;
  final String projectName;
  final bool editing;
  final String description;
  final String? category;

  @override
  ConsumerState<TemplateDetailsDialog> createState() => _TemplateDetailsDialogState();
}

class _TemplateDetailsDialogState extends ConsumerState<TemplateDetailsDialog> {
  late final _name =
      TextEditingController(
          text: widget.editing ? widget.projectName : '{name} template'.trf({'name': widget.projectName}));
  late final _description = TextEditingController(text: widget.description);
  late String _category =
      widget.product.categories.contains(widget.category) ? widget.category! : widget.product.categories.first;
  String _error = '';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _setBusy(bool value) {
    setState(() => _busy = value);
    WoxeloDialogBusy.of(context)?.value = value;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final problem = templateNameProblem(_name.text);
    if (problem.isNotEmpty) {
      setState(() => _error = problem);
      return;
    }
    _setBusy(true);
    setState(() => _error = '');
    try {
      final message = await ref.read(templatesApiProvider).saveDetails(
            widget.product,
            widget.slug,
            editing: widget.editing,
            name: _name.text.trim(),
            category: _category,
            description: _description.text.trim(),
          );
      if (!mounted) return;
      showToast(context, message ?? (widget.editing ? 'Template details saved.'.tr : 'Template created.'.tr));
      _setBusy(false);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      final message = e.message.isNotEmpty ? e.message : 'Could not save the template.'.tr;
      setState(() => _error = message);
      showToast(context, message, error: true);
      _setBusy(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final name = widget.projectName;
    Widget label(String text, [String? hint]) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: text),
              if (hint != null)
                TextSpan(
                  text: ' $hint',
                  style: TextStyle(fontWeight: FontWeight.w400, color: dark ? Tw.gray400 : Tw.gray500),
                ),
            ]),
            style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray100 : Tw.gray900),
          ),
        );

    // Esc closes unless busy (the web's keydown listener).
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_busy) Navigator.of(context).maybePop();
        },
      },
      child: Container(
        width: 448,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: dark ? Tw.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: Tw.shadow2xl,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.editing ? 'Template details'.tr : 'Save as a template'.tr,
              style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          const SizedBox(height: 4),
          Text(
            widget.editing
                ? 'How this template shows in the gallery. To change its design, open it in the builder and edit it in chat.'.tr
                : 'A copy of "{name}" goes into the public template gallery. "{name}" itself stays as it is. '
                        "Your domain, payment keys, tracking codes and form entries aren't copied."
                    .trf({'name': name}),
            style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 12 * 1.625),
          ),
          const SizedBox(height: 16),
          label('Name'.tr),
          TextField(
            controller: _name,
            autofocus: true,
            inputFormatters: [LengthLimitingTextInputFormatter(120)],
            onSubmitted: (_) => _submit(),
            style: twText(14, color: dark ? Tw.white : Tw.gray900),
            decoration: twInputDecoration(context),
          ),
          const SizedBox(height: 12),
          label('Category'.tr),
          TwSelect(
            value: _category,
            options: widget.product.categories,
            labelOf: categoryLabel,
            onChanged: (v) => setState(() => _category = v),
          ),
          const SizedBox(height: 12),
          label('Description'.tr, '(shown in the gallery)'.tr),
          TextField(
            controller: _description,
            minLines: 3,
            maxLines: 3,
            inputFormatters: [LengthLimitingTextInputFormatter(500)],
            style: twText(14, color: dark ? Tw.white : Tw.gray900),
            decoration: twInputDecoration(context),
          ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_error, style: twText(12, color: dark ? Tw.red400 : Tw.red600)),
          ],
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TwButton(
              onTap: _busy ? null : () => Navigator.of(context).pop(false),
              color: dark ? Tw.gray800 : Tw.white,
              hoverColor: dark ? Tw.gray700 : Tw.gray50,
              border: dark ? Tw.gray700 : Tw.gray200,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('Cancel'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            ),
            const SizedBox(width: 8),
            TwButton(
              onTap: _busy ? null : _submit,
              color: Tw.primary600,
              hoverColor: Tw.primary700,
              shadow: Tw.shadowSm,
              disabledOpacity: .6,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (_busy) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
                Text(widget.editing ? 'Save details'.tr : 'Create template'.tr,
                    style: twText(14, weight: FontWeight.w600, color: Tw.white)),
              ]),
            ),
          ]),
        ]),
      ),
    );
  }
}
