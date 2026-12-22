import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart' show showToast;
import '../../auth/auth_controller.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../account/account_api.dart';
import '../settings_shared.dart';

/// (components)/settings/DeleteAccountPanel.jsx: explains what is lost, then
/// deletes the account behind a two-step dialog (type your email, then enter
/// the emailed code) and logs the user out.
class DeleteAccountPanel extends ConsumerWidget {
  const DeleteAccountPanel({super.key});

  static const _losses = [
    /*tr*/ 'Your profile and login credentials',
    /*tr*/ 'All your websites, apps and projects',
    /*tr*/ 'Your templates, media and saved content',
    /*tr*/ 'Your subscription and billing history access',
  ];

  Future<void> _delete(BuildContext context, WidgetRef ref, String email) async {
    // Read up front: the panel may be gone by the time the timer fires.
    final auth = ref.read(authControllerProvider.notifier);
    final account = ref.read(accountApiProvider);
    final deleted = await showDeleteAccountDialog(
      context,
      email: email,
      onRequestCode: account.requestAccountDeletion,
      onConfirm: account.confirmAccountDeletion,
    );
    if (!deleted) return;
    if (context.mounted) showToast(context, 'Account deleted. Logging out...'.tr);
    Timer(const Duration(milliseconds: 1500), auth.logout);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    // Watched, so the address is loaded by the time the button is pressed.
    final email = ref.watch(authControllerProvider).value?.email ?? '';
    final muted = dark ? Tw.gray400 : Tw.gray500;
    return SectionCard(
      title: 'Delete Account'.tr,
      icon: LucideIcons.userX,
      iconColor: Tw.red500,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.amber.withValues(alpha: dark ? .12 : .08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.amber.withValues(alpha: .4)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(LucideIcons.triangleAlert, size: 16, color: dark ? Colors.amber.shade400 : Colors.amber.shade700),
            const SizedBox(width: 10),
            Expanded(
              child: Text("Deleting your account is permanent. It can't be undone or recovered.".tr,
                  style: twText(14, color: dark ? Colors.amber.shade200 : Colors.amber.shade900)),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        Text('This will permanently remove:'.tr,
            style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
        const SizedBox(height: 8),
        for (final loss in _losses)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('  \u2022  ', style: twText(14, color: muted)),
              Expanded(child: Text(loss.tr, style: twText(14, color: muted))),
            ]),
          ),
        const SizedBox(height: 16),
        SettingsButton(
          label: 'Delete my account'.tr,
          icon: LucideIcons.trash2,
          color: Tw.red500,
          hoverColor: Tw.red600,
          onTap: () => _delete(context, ref, email),
        ),
      ]),
    );
  }
}
