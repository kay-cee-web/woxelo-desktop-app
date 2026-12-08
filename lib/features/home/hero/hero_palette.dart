import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Port of hero-sky/heroSkyPalette.js — the parts the Home hero uses:
/// `HERO_TEXT` (via [heroText]) and `HERO_BAND` (via [heroBandStyle]).

/// Tailwind `blue-400`, used in the dark headline gradient.
const _blue400 = Color(0xFF60A5FA);

/// HERO_TEXT — hero typography for a hero sitting on the plain page surface.
@immutable
class HeroText {
  const HeroText({
    required this.titleGradient,
    required this.subtitle,
    required this.badgeText,
    required this.badgeBorder,
    required this.badgeBackground,
    required this.badgeShadow,
    required this.badgeDot,
    required this.badgePing,
    required this.tabActiveBackground,
    required this.tabActiveText,
    required this.tabInactiveText,
    required this.tabInactiveHoverText,
    required this.tabInactiveHoverBackground,
    required this.icon,
  });

  /// `bg-gradient-to-r from-… via-… to-… bg-clip-text text-transparent`.
  final LinearGradient titleGradient;
  final Color subtitle;
  final Color badgeText;

  /// badgeShell: `border-… bg-… [shadow-sm]`.
  final Color badgeBorder;
  final Color badgeBackground;
  final List<BoxShadow> badgeShadow;
  final Color badgeDot;
  final Color badgePing;

  /// tabActive: `bg-primary-600 text-white shadow-sm`.
  final Color tabActiveBackground;
  final Color tabActiveText;

  /// tabInactive: `text-… hover:text-… hover:bg-…`.
  final Color tabInactiveText;
  final Color tabInactiveHoverText;
  final Color tabInactiveHoverBackground;
  final Color icon;

  /// Tailwind `shadow-sm`.
  static const shadowSm = [BoxShadow(color: Color(0x0D000000), offset: Offset(0, 1), blurRadius: 2)];

  static const light = HeroText(
    titleGradient: LinearGradient(colors: [Color(0xFF0F1733), Color(0xFF1C2C63), AppColors.primary]),
    subtitle: AppColors.gray600,
    badgeText: AppColors.gray600,
    badgeBorder: AppColors.gray200,
    badgeBackground: Colors.white,
    badgeShadow: shadowSm,
    badgeDot: AppColors.primary,
    badgePing: AppColors.primary400,
    tabActiveBackground: AppColors.primary,
    tabActiveText: Colors.white,
    tabInactiveText: AppColors.gray500,
    tabInactiveHoverText: AppColors.gray900,
    tabInactiveHoverBackground: AppColors.gray100,
    icon: AppColors.gray600,
  );

  static const dark = HeroText(
    titleGradient: LinearGradient(colors: [AppColors.primary400, _blue400, AppColors.primary300]),
    subtitle: AppColors.gray400,
    badgeText: AppColors.gray300,
    badgeBorder: AppColors.darkBorder,
    badgeBackground: AppColors.darkCard,
    badgeShadow: [],
    badgeDot: AppColors.primary500,
    badgePing: AppColors.primary400,
    tabActiveBackground: AppColors.primary,
    tabActiveText: Colors.white,
    tabInactiveText: AppColors.gray400,
    tabInactiveHoverText: Colors.white,
    tabInactiveHoverBackground: Color(0x1AFFFFFF), // white/10
    icon: AppColors.gray300,
  );
}

/// `heroText(darkMode)`.
HeroText heroText(bool dark) => dark ? HeroText.dark : HeroText.light;

/// HERO_BAND — the hero container's own backdrop. Stops end on the app surface
/// (gray-50 / dark.bg) and are stretched to the hero's height (`100% 100%`), so
/// the band always resolves at the hero's bottom edge.
abstract final class HeroBand {
  static const light = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFFFFFF), Color(0xFFFBFCFF), Color(0xFFF4F8FE), Color(0xFFE9F0FC), Color(0xFFF9FAFB)],
    stops: [0, 0.20, 0.46, 0.76, 1],
  );

  static const dark = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF1B2533), Color(0xFF171F2C), Color(0xFF131920)],
    stops: [0, 0.45, 1],
  );
}

/// `heroBandStyle(darkMode)` — use as a Container/DecoratedBox decoration.
BoxDecoration heroBandStyle(bool dark) => BoxDecoration(gradient: dark ? HeroBand.dark : HeroBand.light);
