import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart' show showToast;
import '../../auth/auth_controller.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../account/account_api.dart';
import '../account/account_widgets.dart';
import '../settings_shared.dart';

/// (components)/settings/ChangePasswordPanel.jsx: "Change Password".tr tab.
/// Current/new/confirm entry, live strength + requirement feedback, and
/// handlePasswordUpdate → updatePassword (PUT /password-update/{user.id}).
class ChangePasswordPanel extends ConsumerStatefulWidget {
  const ChangePasswordPanel({super.key});

  @override
  ConsumerState<ChangePasswordPanel> createState() => _ChangePasswordPanelState();
}

class _ChangePasswordPanelState extends ConsumerState<ChangePasswordPanel> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_current, _new, _confirm]) {
      c.addListener(_changed);
    }
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _error(String? msg) =>
      showToast(context, msg == null || msg.isEmpty ? 'Something went wrong.'.tr : msg, error: true);

  Future<void> _submit() async {
    final current = _current.text;
    final next = _new.text;
    if (current.trim().isEmpty) return _error('Please enter your current password.'.tr);
    if (next.trim().isEmpty) return _error('Please enter a new password.'.tr);
    if (next.length < 8) return _error('New password must be at least 8 characters.'.tr);
    if (passwordStrength(next)?.level == 'weak') {
      return _error('Password is too weak. Add uppercase, numbers, or symbols.'.tr);
    }
    if (next != _confirm.text) return _error('Passwords do not match.'.tr);

    setState(() => _loading = true);
    try {
      final user = await ref.read(authControllerProvider.future);
      final message = await ref.read(accountApiProvider).updatePassword(
            userId: user?.id,
            currentPassword: current,
            newPassword: next,
          );
      if (!mounted) return;
      showToast(context, message.isNotEmpty ? message : 'Password updated successfully.'.tr);
      _current.clear();
      _new.clear();
      _confirm.clear();
    } on ApiException catch (e) {
      if (mounted) _error(e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final next = _new.text;
    final confirm = _confirm.text;
    final strength = passwordStrength(next);
    final match = confirm.isNotEmpty && next == confirm;
    final mismatch = confirm.isNotEmpty && next != confirm;
    final disabled = _loading ||
        _current.text.isEmpty ||
        next.isEmpty ||
        confirm.isEmpty ||
        mismatch ||
        strength?.level == 'weak';

    return SectionCard(
      title: 'Change Password'.tr,
      icon: LucideIcons.keyRound,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _PwRow(
          label: 'Current'.tr,
          child: SettingsPasswordInput(controller: _current, hint: 'Enter current password'.tr),
        ),
        const SizedBox(height: 20),
        _PwRow(
          label: 'New'.tr,
          child: SettingsPasswordInput(controller: _new, hint: 'Min. 8 characters'.tr, showStrength: true),
        ),
        const SizedBox(height: 20),
        _PwRow(
          label: 'Confirm'.tr,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SettingsPasswordInput(controller: _confirm, hint: 'Repeat new password'.tr),
            if (confirm.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  Icon(match ? LucideIcons.circleCheck : LucideIcons.x,
                      size: 11, color: match ? AccountColors.green500 : Tw.red500),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(match ? 'Passwords match'.tr : 'Passwords do not match',
                        style: twText(11, color: match ? AccountColors.green500 : Tw.red500, lineHeight: 16)),
                  ),
                ]),
              ),
          ]),
        ),
        if (next.isNotEmpty && strength != null) ...[
          const SizedBox(height: 20),
          _Requirements(password: next),
        ],
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerRight,
          child: AccountButton(
            label: 'Update Password'.tr,
            icon: LucideIcons.circleCheck,
            busy: _loading,
            minWidth: 170,
            disabledColor: dark ? Tw.gray700 : Tw.gray200,
            onTap: disabled ? null : _submit,
          ),
        ),
      ]),
    );
  }
}

/// The panel's own label row: like FieldRow but without the label icon (the
/// web comments it out). w-36 label column, stacked below `sm`.
class _PwRow extends StatelessWidget {
  const _PwRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final labelText = Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(label, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray600)),
    );
    if (MediaQuery.sizeOf(context).width < 640) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [labelText, const SizedBox(height: 8), child]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 144, child: labelText),
      const SizedBox(width: 16),
      Expanded(child: child),
    ]);
  }
}

/// "Password requirements".tr: a two-column checklist.
class _Requirements extends StatelessWidget {
  const _Requirements({required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final p = password;
    // The last entry repeats the first check; the web lists it that way.
    final items = [
      (p.length >= 8, 'At least 8 characters'.tr),
      (RegExp('[A-Z]').hasMatch(p), 'Uppercase letter'.tr),
      (RegExp('[a-z]').hasMatch(p), 'Lowercase letter'.tr),
      (RegExp('[0-9]').hasMatch(p), 'Number'.tr),
      (RegExp('[^A-Za-z0-9]').hasMatch(p), 'Special character'.tr),
      (p.length >= 8, '8+ characters (recommended)'.tr),
    ];
    Widget item((bool, String) e) {
      final (ok, label) = e;
      return Row(children: [
        Container(
          width: 14,
          height: 14,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: ok ? AccountColors.green500 : (dark ? Tw.gray600 : Tw.gray200),
          ),
          child: ok ? const Icon(LucideIcons.circleCheck, size: 9, color: Tw.white) : null,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(label,
              style: twText(11,
                  color: ok ? (dark ? AccountColors.green400 : AccountColors.green600) : Tw.gray400, lineHeight: 16)),
        ),
      ]);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: dark ? Tw.gray700.withValues(alpha: .4) : Tw.gray50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray100),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Password requirements'.tr,
            style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray600)),
        const SizedBox(height: 8),
        for (var i = 0; i < items.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 4),
          Row(children: [
            Expanded(child: item(items[i])),
            const SizedBox(width: 4),
            Expanded(child: item(items[i + 1])),
          ]),
        ],
      ]),
    );
  }
}
