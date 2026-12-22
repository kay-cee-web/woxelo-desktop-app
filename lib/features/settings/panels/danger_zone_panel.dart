import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../auth/auth_controller.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../settings_shared.dart';

/// (components)/settings/DangerZonePanel.jsx: "Danger Zone" tab. Logout, plus
/// a pointer to the dedicated Delete Account tab.
class DangerZonePanel extends ConsumerWidget {
  const DangerZonePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final muted = twText(12, color: dark ? Tw.gray500 : Tw.gray400);

    return SectionCard(
      title: 'Danger Zone'.tr,
      icon: LucideIcons.shieldAlert,
      iconColor: Tw.red500,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SettingsButton(
          label: 'Logout'.tr,
          icon: LucideIcons.logOut,
          color: dark ? Tw.gray700 : Tw.gray900,
          hoverColor: dark ? Tw.gray600 : Tw.gray700,
          onTap: () => ref.read(authControllerProvider.notifier).logout(),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 4, children: [
          Text('Want to remove your account?'.tr, style: muted),
          Hoverable(
            onTap: () => context.go('/settings?tab=delete-account'),
            builder: (hover) => Text('Go to Delete Account'.tr,
                style: twText(12, weight: FontWeight.w500, color: Tw.red500)
                    .copyWith(decoration: hover ? TextDecoration.underline : null)),
          ),
        ]),
      ]),
    );
  }
}
