import '../settings/billing/buy_tokens_dialog.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../auth/widgets/auth_ui.dart' show placeholderSpans;
import 'data/shell_data.dart';

/// integrations/ConnectAiBanner.jsx: shown while the account has no AI
/// integration, everywhere except the Integrations page, until dismissed.
class ConnectAiBanner extends ConsumerWidget {
  const ConnectAiBanner({super.key, required this.location});

  final String location;

  static const _providers = [
    (LucideIcons.sparkles, Color(0xFFD97757)), // Anthropic
    (LucideIcons.bot, Color(0xFF10A37F)), // OpenAI
    (LucideIcons.brain, Color(0xFF4285F4)), // Gemini
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(integrationsCountProvider).value;
    final dismissed = ref.watch(bannerDismissedProvider);
    if (count != 0 || dismissed || location == '/integrations') return const SizedBox.shrink();

    final dark = context.isDark;
    final link = TextStyle(
      fontWeight: FontWeight.w600,
      color: dark ? AppColors.primary300 : AppColors.primary700,
      decoration: TextDecoration.underline,
      decorationColor: dark ? AppColors.primary300 : AppColors.primary700,
    );

    // min-h-11 px-11 py-2 bg-primary-100 text-sm.
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      color: dark ? const Color(0xFF1E2A4A) : AppColors.primary100,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 44, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // -space-x-1.5 overlapping provider marks.
                SizedBox(
                  width: 24 + 18.0 * (_providers.length - 1),
                  height: 24,
                  child: Stack(
                    children: [
                      for (final (i, (icon, color)) in _providers.indexed)
                        Positioned(
                          left: i * 18.0,
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: dark ? const Color(0xFF1D1D67) : AppColors.primary100),
                              boxShadow: const [
                                BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1)),
                              ],
                            ),
                            child: Icon(icon, size: 14, color: color),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(fontSize: 14, color: dark ? AppColors.gray100 : AppColors.gray900),
                      children: placeholderSpans('Skip the manual work: {connect} or {buy}.'.tr, {
                        'connect': WidgetSpan(
                          alignment: PlaceholderAlignment.baseline,
                          baseline: TextBaseline.alphabetic,
                          child: _Link('connect your own AI'.tr, link, () => AppLinks.open(context, '/integrations')),
                        ),
                        'buy': WidgetSpan(
                          alignment: PlaceholderAlignment.baseline,
                          baseline: TextBaseline.alphabetic,
                          // BuyTokensModal, blue as on the web; the sheet refreshes the balance itself.
                          child: _Link('buy tokens'.tr, link, () => showBuyTokensDialog(context, tone: 'blue')),
                        ),
                      }),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
          // absolute right-3 top-1/2.
          Positioned(
            right: 12,
            child: Hoverable(
              tooltip: 'Dismiss'.tr,
              onTap: () => ref.read(bannerDismissedProvider.notifier).dismiss(),
              builder: (hover) => Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: hover ? (dark ? AppColors.primary700 : AppColors.primary200) : null,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(LucideIcons.x, size: 16, color: dark ? AppColors.gray300 : AppColors.gray600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.text, this.style, this.onTap);

  final String text;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hoverable(
    onTap: onTap,
    builder: (hover) => Text(
      text,
      style: style.copyWith(fontSize: 14, decoration: hover ? TextDecoration.none : TextDecoration.underline),
    ),
  );
}
