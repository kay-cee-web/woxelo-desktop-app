import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The Woxelo wordmark. `logo-light.png` is the artwork for light backgrounds,
/// `logo-dark.png` for dark ones, as in the web sidebar.
class WoxeloLogo extends StatelessWidget {
  const WoxeloLogo({super.key, this.height = 30, this.forceDark = false});

  final double height;

  /// Use the dark-background artwork regardless of theme (e.g. on the brand panel).
  final bool forceDark;

  @override
  Widget build(BuildContext context) {
    final dark = forceDark || context.isDark;
    return Image.asset(
      dark ? 'assets/images/logo-dark.png' : 'assets/images/logo-light.png',
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Woxelo',
    );
  }
}
