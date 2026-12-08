import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/woxelo_logo.dart';

/// Shown for the moment it takes to check a saved session at launch.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.card,
      body: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            WoxeloLogo(height: 40),
            SizedBox(height: 28),
            SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
          ],
        ),
      ),
    );
  }
}
