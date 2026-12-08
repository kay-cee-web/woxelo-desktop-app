import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../settings_shared.dart';
import 'account_widgets.dart';

/// (components)/settings/LicenseCodeBox.jsx: the reveal-on-demand "Have a
/// license code?" redemption box of the Plans & Billing tab. Presentational:
/// the parent owns the code ([controller]), the apply call and the auto-hide
/// timer. Plays the web's `animate-slideDown` (200ms ease-out, from 10px up
/// and 95% height) when it appears.
class LicenseCodeBox extends StatelessWidget {
  const LicenseCodeBox({
    super.key,
    required this.controller,
    required this.onApply,
    required this.onClose,
    this.applying = false,
  });

  final TextEditingController controller;
  final VoidCallback onApply;
  final VoidCallback onClose;
  final bool applying;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, -10 * (1 - t)),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(1, .95 + .05 * t, 1),
            child: child,
          ),
        ),
      ),
      child: _Box(controller: controller, onApply: onApply, onClose: onClose, applying: applying),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.controller, required this.onApply, required this.onClose, required this.applying});

  final TextEditingController controller;
  final VoidCallback onApply;
  final VoidCallback onClose;
  final bool applying;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final wide = MediaQuery.sizeOf(context).width >= 640;
    OutlineInputBorder outline(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
    final border = dark ? Tw.gray600 : Tw.gray200;

    final intro = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark ? Tw.primary900.withValues(alpha: .4) : Tw.primary50,
        ),
        child: Icon(LucideIcons.ticket, size: 18, color: dark ? Tw.primary400 : Tw.primary600),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Have a license code?'.tr,
              style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          Text('Redeem a key to activate or upgrade your plan instantly — no card required.'.tr,
              style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
        ]),
      ),
    ]);

    final input = ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Opacity(
        opacity: applying ? .5 : 1,
        child: TextField(
          controller: controller,
          enabled: !applying,
          onSubmitted: (_) => onApply(),
          style: twText(14, color: dark ? Tw.white : Tw.gray900),
          decoration: InputDecoration(
            hintText: 'e.g. WOXELO-PRO-XXXX-XXXX'.tr,
            hintStyle: twText(14, color: dark ? Tw.gray500 : Tw.gray400),
            isDense: true,
            filled: true,
            fillColor: dark ? Tw.gray700 : Tw.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            border: outline(border),
            enabledBorder: outline(border),
            disabledBorder: outline(border),
            focusedBorder: outline(Tw.primary500, 2),
          ),
        ),
      ),
    );

    final button = ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final disabled = applying || controller.text.trim().isEmpty;
        return applying
            ? Container(
                constraints: const BoxConstraints(minWidth: 120),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: dark ? Tw.gray600 : Tw.gray300, borderRadius: BorderRadius.circular(8)),
                child: const SpinIcon(size: 15, color: Tw.white),
              )
            : AccountButton(
                label: 'Apply code'.tr,
                minWidth: 120,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                disabledColor: dark ? Tw.gray600 : Tw.gray300,
                onTap: disabled ? null : onApply,
              );
      },
    );

    return Container(
      decoration: settingsCardDecoration(context),
      child: Stack(children: [
        Padding(
          // p-6 plus pr-6 keeping clear of the dismiss icon.
          padding: const EdgeInsets.fromLTRB(24, 24, 48, 24),
          child: wide
              ? Row(children: [
                  Expanded(child: intro),
                  const SizedBox(width: 16),
                  SizedBox(width: 256, child: input),
                  const SizedBox(width: 12),
                  button,
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  intro,
                  const SizedBox(height: 16),
                  input,
                  const SizedBox(height: 12),
                  button,
                ]),
        ),
        // Dismiss: absolute top-3 right-3.
        Positioned(
          top: 12,
          right: 12,
          child: Hoverable(
            tooltip: 'Close license code box'.tr,
            onTap: onClose,
            builder: (hover) =>
                Icon(LucideIcons.x, size: 16, color: hover ? (dark ? Tw.gray300 : Tw.gray600) : Tw.gray400),
          ),
        ),
      ]),
    );
  }
}
