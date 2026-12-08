import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart'
    show SpinIcon, Tw, TwButton, WoxeloDialogBusy, showWoxeloDialog, twText;
import '../../react_builder/panels/panel_shared.dart' show panelFieldDecoration, panelFieldText;

/// builder-settings/DeleteSiteDialog.jsx: deleting the whole site removes the
/// project, every page and the published site, with no undo. So the site's
/// name has to be typed before the button works.
///
/// [onDelete] returns what went wrong, shown in the dialog, or null once the
/// site is gone; the dialog then closes and resolves true.
Future<bool> showDeleteSiteDialog(
  BuildContext context, {
  required String siteName,
  required Future<String?> Function() onDelete,
}) async {
  final deleted = await showWoxeloDialog<bool>(
    context,
    barrierColor: const Color(0x80000000),
    builder: (_) => _DeleteSiteDialog(
      // website-builder-mode/page.jsx: `websiteData.name || "this site"`.
      expected: siteName.trim().isEmpty ? 'this site'.tr : siteName.trim(),
      onDelete: onDelete,
    ),
  );
  return deleted ?? false;
}

class _DeleteSiteDialog extends StatefulWidget {
  const _DeleteSiteDialog({required this.expected, required this.onDelete});

  final String expected;
  final Future<String?> Function() onDelete;

  @override
  State<_DeleteSiteDialog> createState() => _DeleteSiteDialogState();
}

class _DeleteSiteDialogState extends State<_DeleteSiteDialog> {
  final _typed = TextEditingController();
  bool _deleting = false;
  String _error = '';

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  /// Ignores case and outer spaces: the point is a deliberate confirmation,
  /// not a typing test.
  bool get _matches => _typed.text.trim().toLowerCase() == widget.expected.toLowerCase();

  Future<void> _delete() async {
    if (_deleting || !_matches) return;
    final busy = WoxeloDialogBusy.of(context);
    setState(() {
      _deleting = true;
      _error = '';
    });
    busy?.value = true;
    String? problem;
    try {
      problem = await widget.onDelete();
    } catch (e) {
      debugPrint('[deleteSite] $e');
      problem = 'Something went wrong. Please try again.'.tr;
    }
    if (!mounted) return;
    busy?.value = false;
    if (problem == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _deleting = false;
      _error = problem!.isEmpty ? 'Could not delete this site.'.tr : problem;
    });
  }

  void _close() {
    if (!_deleting) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final line = BorderSide(color: dark ? Tw.gray800 : Tw.gray200);
    final ink = dark ? Tw.white : Tw.gray900;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: Semantics(
        label: 'Delete site'.tr,
        scopesRoute: true,
        explicitChildNodes: true,
        child: Container(
          width: 448,
          decoration: BoxDecoration(
            color: dark ? Tw.gray900 : Tw.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: dark ? Tw.gray800 : Tw.gray200),
            boxShadow: Tw.shadow2xl,
          ),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(border: Border(bottom: line)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(LucideIcons.trash2, size: 16, color: dark ? Tw.red400 : Tw.red600),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Delete this site'.tr, style: twText(16, weight: FontWeight.w600, color: ink)),
                      const SizedBox(height: 2),
                      Text('This removes the project and everything in it.'.tr,
                          style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                    ]),
                  ),
                  TwButton(
                    onTap: _deleting ? null : _close,
                    tooltip: 'Close'.tr,
                    padding: const EdgeInsets.all(6),
                    hoverColor: dark ? Tw.gray800 : Tw.gray100,
                    child: const Icon(LucideIcons.x, size: 16, color: Tw.gray400),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: dark ? Tw.amber900.withValues(alpha: .2) : Tw.amber50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: dark ? Tw.amber800 : Tw.amber200),
                    ),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(LucideIcons.triangleAlert, size: 16, color: dark ? Tw.amber400 : Tw.amber600),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "Every page, the chat history and the published site go with it. This can't be undone.".tr,
                          style: twText(12, color: dark ? Tw.amber200 : Tw.amber800, lineHeight: 19.5),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  Text.rich(
                    TextSpan(children: [
                      // One sentence for translators; the name goes where {name} is.
                      for (final (i, part) in 'Type {name} to confirm'.tr.split('{name}').indexed) ...[
                        if (i > 0)
                          TextSpan(text: widget.expected, style: TextStyle(fontWeight: FontWeight.w600, color: ink)),
                        TextSpan(text: part),
                      ],
                    ]),
                    style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700),
                  ),
                  const SizedBox(height: 6),
                  Semantics(
                    label: 'Site name confirmation'.tr,
                    child: TextField(
                      controller: _typed,
                      autofocus: true,
                      readOnly: _deleting,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => unawaited(_delete()),
                      // Enter with the wrong name must not lose the focus.
                      onEditingComplete: () {},
                      style: panelFieldText(context),
                      decoration: panelFieldDecoration(context, hint: widget.expected),
                    ),
                  ),
                  if (_error.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(_error, style: twText(12, color: dark ? Tw.red400 : Tw.red600, lineHeight: 19.5)),
                  ],
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(border: Border(top: line)),
                child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TwButton(
                    onTap: _deleting ? null : _close,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    hoverColor: dark ? Tw.gray800 : Tw.gray100,
                    child: Text('Cancel'.tr,
                        style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
                  ),
                  const SizedBox(width: 8),
                  TwButton(
                    onTap: !_matches || _deleting ? null : () => unawaited(_delete()),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    color: Tw.red600,
                    hoverColor: Tw.red700,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (_deleting) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
                      Text(_deleting ? 'Deleting…'.tr : 'Delete site'.tr,
                          style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
