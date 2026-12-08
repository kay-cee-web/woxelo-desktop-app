import 'dart:async';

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
import '../settings_shared.dart';

/// (components)/settings/DangerZonePanel.jsx: "Danger Zone".tr tab. Logout and
/// account deletion behind the DeleteModal confirmation.
class DangerZonePanel extends ConsumerWidget {
  const DangerZonePanel({super.key});

  /// handleDeleteAccount: on success a toast, then logout 1.5s later.
  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    // Read up front: the panel may be gone by the time the timer fires.
    final auth = ref.read(authControllerProvider.notifier);
    try {
      await ref.read(accountApiProvider).deleteAccount();
      if (context.mounted) showToast(context, 'Account deleted. Logging out...'.tr);
      Timer(const Duration(milliseconds: 1500), auth.logout);
    } on ApiException catch (e) {
      if (context.mounted) {
        showToast(context, e.message.isNotEmpty ? e.message : 'Something went wrong.'.tr, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final logout = SettingsButton(
      label: 'Logout'.tr,
      icon: LucideIcons.logOut,
      color: dark ? Tw.gray700 : Tw.gray900,
      hoverColor: dark ? Tw.gray600 : Tw.gray700,
      onTap: () => ref.read(authControllerProvider.notifier).logout(),
    );
    final delete = SettingsButton(
      label: 'Delete Account'.tr,
      icon: LucideIcons.trash2,
      color: Tw.red500,
      hoverColor: Tw.red600,
      onTap: () => showDeleteAccountDialog(context, onConfirm: () => _deleteAccount(context, ref)),
    );
    final wide = MediaQuery.sizeOf(context).width >= 640;

    return SectionCard(
      title: 'Danger Zone'.tr,
      icon: LucideIcons.shieldAlert,
      iconColor: Tw.red500,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (wide)
          Row(mainAxisSize: MainAxisSize.min, children: [logout, const SizedBox(width: 12), delete])
        else ...[
          logout,
          const SizedBox(height: 12),
          delete,
        ],
        const SizedBox(height: 12),
        Text('Deleting your account permanently removes all data and cannot be recovered.'.tr,
            style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
      ]),
    );
  }
}
