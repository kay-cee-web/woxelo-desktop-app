import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import 'ada_api.dart';
import 'ada_widgets.dart';

/// ada-compliance/CreateAccessibilityWidgetModal.jsx — the panel that slides
/// in at the top right (`mt-20 max-w-2xl`) to create or edit a widget.
///
/// Resolves true after a successful save (the web's `onSuccess`).
Future<bool> showAdaWidgetDialog(BuildContext context, {AdaWidget? editing}) async {
  final saved = await showAdaDialog<bool>(
    context,
    alignment: Alignment.topRight,
    padding: const EdgeInsets.only(top: 80),
    barrierColor: const Color(0x99000000),
    builder: (_) => AdaWidgetDialog(editing: editing),
  );
  return saved ?? false;
}

class AdaWidgetDialog extends ConsumerStatefulWidget {
  const AdaWidgetDialog({super.key, this.editing});

  final AdaWidget? editing;

  @override
  ConsumerState<AdaWidgetDialog> createState() => _AdaWidgetDialogState();
}

class _AdaWidgetDialogState extends ConsumerState<AdaWidgetDialog> {
  late final _url = TextEditingController(text: widget.editing?.url ?? '');
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final _email = TextEditingController(text: widget.editing?.email ?? '');
  late int _status = widget.editing == null ? 1 : (widget.editing!.active ? 1 : 0);
  bool _loading = false;

  bool get _isEditing => widget.editing != null;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (_url.text.isEmpty) return showToast(context, 'Please enter a website URL.'.tr, error: true);
    if (_name.text.trim().isEmpty) return showToast(context, 'Please enter your brand name.'.tr, error: true);
    if (_email.text.trim().isEmpty) return showToast(context, 'Please enter your brand email.'.tr, error: true);
    // <input type="email"> blocks the submit natively on a malformed address.
    if (!emailPattern.hasMatch(_email.text.trim())) {
      return showToast(context, 'Please enter a valid email address.'.tr, error: true);
    }

    setState(() => _loading = true);
    setAdaDialogBusy(context, true);
    final payload = {'website': _url.text, 'name': _name.text, 'email': _email.text, 'status': _status};
    final api = ref.read(adaApiProvider);
    try {
      if (_isEditing) {
        await api.update(widget.editing!.id!, payload);
      } else {
        await api.create(payload);
      }
      if (!mounted) return;
      setAdaDialogBusy(context, false);
      Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      // err.response.data.error || errors.status[0] || data.message || err.message
      final status = e.fieldErrors['status'];
      final message = e.message.isNotEmpty
          ? e.message
          : (status != null && status.isNotEmpty ? status.first : 'Something went wrong. Please try again.'.tr);
      if (mounted) showToast(context, message, error: true);
    } catch (e) {
      if (mounted) showToast(context, 'Something went wrong. Please try again.'.tr, error: true);
    }
    if (!mounted) return;
    setAdaDialogBusy(context, false);
    setState(() => _loading = false);
  }

  void _cancel() {
    if (_loading) return;
    Navigator.of(context).maybePop(false);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final screen = MediaQuery.sizeOf(context);
    return Container(
      width: screen.width < 672 ? screen.width : 672,
      constraints: BoxConstraints(maxHeight: screen.height - 80),
      decoration: BoxDecoration(color: dark ? Tw.gray900 : Tw.white, boxShadow: Tw.shadow2xl),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Header
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray200))),
            child: Text(
              _isEditing ? 'Edit Accessibility Widget'.tr : 'Create an ADA & WCAG Compliance and\nAccessibility Widget'.tr,
              style: twText(24, lineHeight: 32, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900),
            ),
          ),
          // Body
          Padding(
            padding: const EdgeInsets.all(32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(
                _isEditing
                    ? 'Update your widget details below.'.tr
                    : 'Design and Implement an Automated Widget to Ensure Your Website Adheres to ADA & WCAG Standards, Enhancing Accessibility for All Users'.tr,
                style: twText(16, lineHeight: 26, color: dark ? Tw.gray300 : Tw.gray600),
              ),
              const SizedBox(height: 32),
              _label('Website URL'.tr),
              AdaInput(
                controller: _url,
                icon: LucideIcons.globe,
                placeholder: 'https://yoursite.com',
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              _label('Brand Name'.tr),
              AdaInput(
                controller: _name,
                icon: LucideIcons.user,
                placeholder: 'Your brand name'.tr,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              _label('Brand Email'.tr),
              AdaInput(
                controller: _email,
                icon: LucideIcons.mail,
                placeholder: 'info@yourbrand.com',
                keyboardType: TextInputType.emailAddress,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              _label('Status'.tr),
              Row(children: [
                AdaSwitch(value: _status == 1, onChanged: () => setState(() => _status = _status == 1 ? 0 : 1)),
                const SizedBox(width: 12),
                Text(_status == 1 ? 'Active'.tr : 'Inactive'.tr,
                    style: twText(14,
                        weight: FontWeight.w500,
                        color: _status == 1
                            ? (dark ? AdaColors.green400 : AdaColors.green600)
                            : (dark ? Tw.gray500 : Tw.gray400))),
              ]),
              const SizedBox(height: 20),
              Container(height: 1, color: dark ? Tw.gray800 : Tw.gray100),
              const SizedBox(height: 24),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                AdaButton(
                  onTap: _loading ? null : _cancel,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  // bg-gray-100 has no dark variant; only the hover does.
                  color: Tw.gray100,
                  hoverColor: dark ? Tw.gray800 : Tw.gray200,
                  builder: (hover) {
                    final fg = hover ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600);
                    return Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('Cancel'.tr, style: twText(14, weight: FontWeight.w500, color: fg)),
                      const SizedBox(width: 8),
                      Icon(LucideIcons.x, size: 19, color: fg),
                    ]);
                  },
                ),
                const SizedBox(width: 12),
                AdaButton(
                  onTap: _loading ? null : _submit,
                  disabledOpacity: .6,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  color: Tw.primary600,
                  hoverColor: Tw.primary700,
                  shadow: Tw.shadowSm,
                  builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_loading) ...[
                      const AdaSpinner(size: 16),
                      const SizedBox(width: 8),
                      Text(_isEditing ? 'Saving...'.tr : 'Creating...'.tr,
                          style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                    ] else ...[
                      Text(_isEditing ? 'Save Changes'.tr : 'Create Widget'.tr,
                          style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                      const SizedBox(width: 8),
                      const Icon(LucideIcons.arrowRight, size: 16, color: Tw.white),
                    ],
                  ]),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: twText(14, weight: FontWeight.w600, color: context.isDark ? Tw.gray300 : Tw.gray700)),
      );
}
