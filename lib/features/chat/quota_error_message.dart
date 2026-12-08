import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show twText;
import '../settings/billing/buy_tokens_dialog.dart';
import '../settings/billing/plans_config.dart' show jsNumber;
import '../settings/billing/token_tones.dart';

/// chat/QuotaErrorMessage.jsx's BuyTokensButton: opens the top-up sheet.
/// [tone] is the host editor's accent (see token_tones.dart).
class BuyTokensButton extends StatelessWidget {
  const BuyTokensButton({super.key, this.tone = 'amber', this.onPurchased});

  final String tone;
  final void Function(Map<String, dynamic>? balance, Map<String, dynamic> purchase)? onPurchased;

  @override
  Widget build(BuildContext context) {
    final t = resolveTone(tone);
    return Hoverable(
      onTap: () => showBuyTokensDialog(context, tone: tone, onPurchased: onPurchased),
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: hover ? t.buttonHover : t.button,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.coins, size: 14, color: Colors.white),
            const SizedBox(width: 6),
            Text('Buy more Token'.tr, style: twText(12, weight: FontWeight.w500, color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

/// chat/QuotaErrorMessage.jsx: the AI bubble shown when the backend refuses a
/// prompt because the workspace is out of tokens. Tinted in the host's
/// [tone] rather than red — nothing broke, the user just has to top up.
///
/// [remaining] shows only when the endpoint reported it.
class QuotaErrorMessage extends StatelessWidget {
  const QuotaErrorMessage({super.key, required this.message, this.remaining, this.tone = 'amber', this.onPurchased});

  final String message;
  final num? remaining;
  final String tone;
  final void Function(Map<String, dynamic>? balance, Map<String, dynamic> purchase)? onPurchased;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final t = resolveTone(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: t.cardBg(dark),
        border: Border.all(color: t.cardBorder(dark)),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(2),
          topRight: Radius.circular(16),
          bottomLeft: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.triangleAlert, size: 16, color: t.icon(dark)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Usage Limit Reached'.tr, style: twText(14, weight: FontWeight.w600, color: t.heading(dark))),
                const SizedBox(height: 4),
                Text(
                  message.isEmpty ? 'You have reached your usage limit.'.tr : message,
                  style: twText(14, color: t.body(dark), lineHeight: 14 * 1.625),
                ),
                if (remaining != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Remaining tokens: {count}'.trf({'count': jsNumber(remaining!)}), style: twText(12, color: t.hint(dark))),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Please upgrade your plan or wait for your quota to reset to continue.'.tr,
                    style: twText(12, color: t.hint(dark)),
                  ),
                ),
                const SizedBox(height: 12),
                BuyTokensButton(tone: tone, onPurchased: onPurchased),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
