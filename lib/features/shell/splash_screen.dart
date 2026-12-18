import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/woxelo_logo.dart';
import '../auth/auth_controller.dart';

/// Shown for the moment it takes to check a saved session at launch, and —
/// when the server could not be reached for that check — with a way to retry
/// that keeps the saved login, or to sign in afresh.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    // Riverpod retries a failed check by itself; the message stays up meanwhile.
    final offline = auth.hasError;
    final muted = context.isDark ? AppColors.gray400 : AppColors.gray500;

    return Scaffold(
      backgroundColor: context.palette.card,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const WoxeloLogo(height: 40),
                const SizedBox(height: 28),
                if (!offline)
                  const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                else ...[
                  Text("Can't reach Woxelo right now.".tr,
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text('Check your internet connection and try again.'.tr,
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: muted)),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => ref.invalidate(authControllerProvider),
                    child: Text('Try again'.tr),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => ref.read(authControllerProvider.notifier).logout(),
                    child: Text('Sign in with another account'.tr),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
