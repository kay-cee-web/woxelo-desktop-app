import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../settings_shared.dart';
import 'billing_buttons.dart';

/// (components)/settings/SubscriptionHeader.jsx: the "Current Subscription".tr
/// summary card at the top of the Plans & Billing tab. Purely presentational —
/// the panel supplies the resolved values and owns "Upgrade plan".tr and "Buy
/// tokens".
class SubscriptionHeader extends StatelessWidget {
  const SubscriptionHeader({
    super.key,
    required this.planName,
    required this.registered,
    required this.renews,
    required this.detail,
    required this.email,
    required this.onUpgrade,
    required this.onBuyTokens,
  });

  final String planName;
  final String registered;
  final String renews;
  final String detail;
  final String? email;
  final VoidCallback onUpgrade;
  final VoidCallback onBuyTokens;

  static String billingLine(String detail, String? email) {
    final to = email == null || email.isEmpty ? '—' : email;
    return detail.isNotEmpty
        ? '{detail} · billed to {email}'.trf({'detail': detail, 'email': to})
        : 'billed to {email}'.trf({'email': to});
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final sm = MediaQuery.sizeOf(context).width >= 640;
    final divider = dark ? Tw.gray700 : Tw.gray100;

    final stats = [
      _HeaderStat(icon: LucideIcons.shieldCheck, label: 'Plan'.tr, value: planName),
      _HeaderStat(icon: LucideIcons.calendar, label: 'Registered'.tr, value: registered),
      _HeaderStat(icon: LucideIcons.sparkles, label: 'Renews'.tr, value: renews),
    ];

    final line = billingLine(detail, email);
    final summary = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark ? Tw.primary900.withValues(alpha: .4) : Tw.primary50,
        ),
        child: Icon(LucideIcons.badgeCheck, size: 18, color: dark ? Tw.primary400 : Tw.primary600),
      ),
      const SizedBox(width: 12),
      // Width is capped so long plan text stops well short of the buttons;
      // the tooltips keep the cut-off text readable on hover.
      Flexible(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: sm ? 448 : double.infinity),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Tooltip(
              message: "You're on the {plan} plan".trf({'plan': planName}),
              waitDuration: const Duration(milliseconds: 500),
              child: Text("You're on the {plan} plan".trf({'plan': planName}),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            ),
            Tooltip(
              message: line,
              waitDuration: const Duration(milliseconds: 500),
              child: Text(line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
            ),
          ]),
        ),
      ),
    ]);

    const btnPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 10);
    final buyTokens =
        BillingButton(label: 'Buy tokens'.tr, icon: LucideIcons.coins, padding: btnPadding, onTap: onBuyTokens);
    final upgrade = BillingButton(
        label: 'Upgrade plan'.tr, trailingIcon: LucideIcons.sparkles, padding: btnPadding, onTap: onUpgrade);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: settingsCardDecoration(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Gradient banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF0E0E34), Color(0xFF1D1D67)]),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Current Subscription'.tr, style: twText(18, weight: FontWeight.w700, color: Tw.white)),
            Text('Your active plan and renewal details'.tr,
                style: twText(14, color: Tw.white.withValues(alpha: .8))),
          ]),
        ),

        // Plan / Registered / Renews
        Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: divider))),
          child: sm
              ? IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (i, s) in stats.indexed) ...[
                      if (i > 0) VerticalDivider(width: 1, thickness: 1, color: divider),
                      Expanded(child: s),
                    ],
                  ]),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (i, s) in stats.indexed) ...[
                    if (i > 0) Divider(height: 1, thickness: 1, color: divider),
                    s,
                  ],
                ]),
        ),

        // Current-plan summary + upgrade CTA
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          color: dark ? Tw.gray700.withValues(alpha: .3) : Tw.gray50.withValues(alpha: .7),
          child: sm
              ? Row(children: [
                  Expanded(child: summary),
                  const SizedBox(width: 16),
                  buyTokens,
                  const SizedBox(width: 8),
                  upgrade,
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  summary,
                  const SizedBox(height: 16),
                  buyTokens,
                  const SizedBox(height: 8),
                  upgrade,
                ]),
        ),
      ]),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final sm = MediaQuery.sizeOf(context).width >= 640;
    final muted = dark ? Tw.gray500 : Tw.gray400;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: sm ? 24 : 16, vertical: 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 13, color: muted),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: twText(12, weight: FontWeight.w500, color: muted))),
        ]),
        const SizedBox(height: 4),
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: twText(sm ? 18 : 16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
      ]),
    );
  }
}
