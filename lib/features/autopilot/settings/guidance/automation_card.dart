import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/hoverable.dart';
import '../../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../app_icon.dart';
import 'automation_catalog.dart';

/// guidance-hub/AutomationCard.jsx: one suggestion — what it does, which apps
/// it touches, and "Send to chat". The card itself is not a button; the
/// button stays pinned right even when there are no icons.
class AutomationCard extends StatelessWidget {
  const AutomationCard({super.key, required this.automation, required this.onSend, this.sending = false});

  final Automation automation;
  final ValueChanged<Automation> onSend;

  /// This card's send is in flight (never, today: the send is a navigation).
  final bool sending;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return _HoverBorder(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hover ? (dark ? Tw.gray600 : Tw.gray300) : (dark ? AppColors.darkBorder : Tw.gray200),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(automation.title.tr,
              style: twText(15, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900, lineHeight: 22.5)),
          const SizedBox(height: 6),
          Text(automation.detail.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 22.75)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [for (final app in automation.apps) AppIcon(app: app, framed: true)],
              ),
            ),
            const SizedBox(width: 8),
            _SendButton(sending: sending, onTap: () => onSend(automation)),
          ]),
        ]),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({required this.sending, required this.onTap});

  final bool sending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = dark ? Tw.white : Tw.gray900;
    Widget body(bool h) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: h && !sending
                ? (dark ? AppColors.darkBorder : Tw.gray200)
                : (dark ? AppColors.darkPage : Tw.gray100),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(LucideIcons.messageSquare, size: 16, color: fg),
            const SizedBox(width: 8),
            Text(sending ? 'Sending…'.tr : 'Send to chat'.tr, style: twText(14, weight: FontWeight.w500, color: fg)),
          ]),
        );
    if (sending) {
      return MouseRegion(cursor: SystemMouseCursors.forbidden, child: Opacity(opacity: .6, child: body(false)));
    }
    return Semantics(button: true, child: Hoverable(onTap: onTap, builder: body));
  }
}

/// Hover without a tap: only the button acts.
class _HoverBorder extends StatefulWidget {
  const _HoverBorder({required this.builder});

  final Widget Function(bool hover) builder;

  @override
  State<_HoverBorder> createState() => _HoverBorderState();
}

class _HoverBorderState extends State<_HoverBorder> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: widget.builder(_hover),
      );
}
