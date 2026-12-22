import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import '../shell/page_frame.dart';
import 'panels/appearance_panel.dart';
import 'panels/change_password_panel.dart';
import 'panels/danger_zone_panel.dart';
import 'panels/delete_account_panel.dart';
import 'panels/notifications_panel.dart';
import 'panels/plans_billing_panel.dart';
import 'panels/resell_panel.dart';
import 'panels/user_details_panel.dart';
import 'settings_shared.dart';

/// (SidebarPages)/settings/page.jsx + SettingsContent.jsx + SettingsTabs.jsx +
/// tabsConfig.jsx. The active tab lives in the URL (`/settings?tab=<slug>`),
/// so links deep-link straight into a tab.
class SettingsTab {
  const SettingsTab(this.slug, this.label, this.icon, this.panel);

  final String slug;
  final String label;
  final IconData icon;
  final Widget Function() panel;
}

/// SETTINGS_TABS. Team is commented out on the web too.
final settingsTabs = [
  SettingsTab('user-details', /*tr*/ 'User Details', LucideIcons.user, () => const UserDetailsPanel()),
  SettingsTab('change-password', /*tr*/ 'Change Password', LucideIcons.keyRound, () => const ChangePasswordPanel()),
  SettingsTab('appearance', /*tr*/ 'Appearance', LucideIcons.palette, () => const AppearancePanel()),
  SettingsTab('notifications', /*tr*/ 'Notifications', LucideIcons.bell, () => const NotificationsPanel()),
  SettingsTab('resell', /*tr*/ 'Resell', LucideIcons.creditCard, () => const ResellPanel()),
  SettingsTab('plans-billing', /*tr*/ 'Plans and Billing', LucideIcons.wallet, () => const PlansBillingPanel()),
  SettingsTab('danger-zone', /*tr*/ 'Danger Zone', LucideIcons.shieldAlert, () => const DangerZonePanel()),
  SettingsTab('delete-account', /*tr*/ 'Delete Account', LucideIcons.userX, () => const DeleteAccountPanel()),
];

const defaultSettingsTab = 'user-details';

/// resolveTab: unknown or missing slugs fall back to User Details.
SettingsTab resolveSettingsTab(String? slug) => settingsTabs.firstWhere(
      (t) => t.slug == slug,
      orElse: () => settingsTabs.firstWhere((t) => t.slug == defaultSettingsTab),
    );

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.tab});

  /// `?tab=` from the URL.
  final String? tab;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final active = resolveSettingsTab(tab);
    return PageFrame(children: [
      Text('Settings & Profile'.tr,
          style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 32)
              .copyWith(letterSpacing: -.6)),
      const SizedBox(height: 2),
      Text('Manage your identity, password, and account preferences.'.tr,
          style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
      const SizedBox(height: 20),
      SettingsTabBar(
        activeSlug: active.slug,
        onSelect: (slug) {
          if (slug != active.slug) context.go('/settings?tab=$slug');
        },
      ),
      const SizedBox(height: 20),
      // Keyed by slug so each tab mounts fresh, as on the web.
      KeyedSubtree(key: ValueKey(active.slug), child: active.panel()),
      const SizedBox(height: 48),
    ]);
  }
}

/// SettingsTabs.jsx: a horizontal tab bar in a card, scrolling sideways when
/// the window is too narrow, with an underline under the active tab.
class SettingsTabBar extends StatelessWidget {
  const SettingsTabBar({super.key, required this.activeSlug, required this.onSelect});

  final String activeSlug;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      decoration: settingsCardDecoration(context),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final (i, t) in settingsTabs.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Semantics(
              selected: t.slug == activeSlug,
              button: true,
              child: Hoverable(
                onTap: () => onSelect(t.slug),
                builder: (hover) {
                  final on = t.slug == activeSlug;
                  final color = on
                      ? (dark ? Tw.primary400 : Tw.primary600)
                      : (hover ? (dark ? Tw.gray200 : Tw.gray800) : (dark ? Tw.gray400 : Tw.gray500));
                  return Stack(children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(t.icon, size: 16, color: color),
                        const SizedBox(width: 8),
                        Text(t.label.tr, style: twText(14, weight: FontWeight.w500, color: color)),
                      ]),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: AnimatedOpacity(
                        opacity: on ? 1 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: Container(
                          height: 2,
                          decoration: BoxDecoration(color: Tw.primary600, borderRadius: BorderRadius.circular(999)),
                        ),
                      ),
                    ),
                  ]);
                },
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
