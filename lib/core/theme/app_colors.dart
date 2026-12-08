import 'package:flutter/material.dart';

/// Brand and surface colours, taken from the web app's tailwind.config.js so
/// the desktop app reads as the same product.
abstract final class AppColors {
  // primary-* in tailwind.config.js
  static const primary50 = Color(0xFFF0F4FD);
  static const primary100 = Color(0xFFD6E2F9);
  static const primary400 = Color(0xFF6088EC);
  static const primary = Color(0xFF3669EC); // primary-600, the brand colour
  static const primary700 = Color(0xFF1D1D67);
  static const primary200 = Color(0xFFB8CCF5);
  static const primary300 = Color(0xFF91AFF0);
  static const primary500 = Color(0xFF6088EC);

  // Tailwind accents the web app uses directly.
  static const amber500 = Color(0xFFF59E0B);
  static const orange400 = Color(0xFFFB923C);
  static const red500 = Color(0xFFEF4444);
  static const green400 = Color(0xFF4ADE80);
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald700 = Color(0xFF047857);

  /// `#e7e6e6` — TOP_BAR_BORDER, the header and logo-block bottom line.
  static const topBarBorder = Color(0xFFE7E6E6);

  static const violet = Color(0xFF7C3AED);
  static const orange = Color(0xFFEA580C);
  static const emerald = Color(0xFF059669);

  static const success = Color(0xFF10B981);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFDC2626);

  // Light surfaces — APP_SURFACE is bg-gray-50, cards are white.
  static const lightPage = Color(0xFFF9FAFB);
  static const lightCard = Colors.white;
  static const lightBorder = Color(0xFFE7EAEE);
  static const lightTopBarBorder = Color(0xFFE7E6E6);

  // dark-* in tailwind.config.js
  static const darkPage = Color(0xFF131920);
  static const darkCard = Color(0xFF1B232D);
  static const darkBorder = Color(0xFF263240);
  static const darkText = Color(0xFF898C90);
  static const darkBold = Color(0xFFCFD1D2);

  // Tailwind grays, used for text and hover states.
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray300 = Color(0xFFD1D5DB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray700 = Color(0xFF374151);
  static const gray800 = Color(0xFF1F2937);
  static const gray900 = Color(0xFF111827);
}

/// Theme-aware colours that Material's ColorScheme has no slot for.
@immutable
class WoxeloPalette extends ThemeExtension<WoxeloPalette> {
  const WoxeloPalette({
    required this.page,
    required this.card,
    required this.border,
    required this.hover,
    required this.textStrong,
    required this.text,
    required this.textMuted,
    required this.activeNavBg,
    required this.activeNavFg,
  });

  final Color page;
  final Color card;
  final Color border;
  final Color hover;
  final Color textStrong;
  final Color text;
  final Color textMuted;
  final Color activeNavBg;
  final Color activeNavFg;

  static const light = WoxeloPalette(
    page: AppColors.lightPage,
    card: AppColors.lightCard,
    border: AppColors.lightBorder,
    hover: AppColors.gray50,
    textStrong: AppColors.gray900,
    text: AppColors.gray700,
    textMuted: AppColors.gray500,
    activeNavBg: AppColors.primary50,
    activeNavFg: AppColors.primary,
  );

  static const dark = WoxeloPalette(
    page: AppColors.darkPage,
    card: AppColors.darkCard,
    border: AppColors.darkBorder,
    hover: Color(0x801F2937),
    textStrong: Colors.white,
    text: AppColors.gray300,
    textMuted: AppColors.gray400,
    activeNavBg: AppColors.gray800,
    activeNavFg: AppColors.primary400,
  );

  @override
  WoxeloPalette copyWith({
    Color? page,
    Color? card,
    Color? border,
    Color? hover,
    Color? textStrong,
    Color? text,
    Color? textMuted,
    Color? activeNavBg,
    Color? activeNavFg,
  }) =>
      WoxeloPalette(
        page: page ?? this.page,
        card: card ?? this.card,
        border: border ?? this.border,
        hover: hover ?? this.hover,
        textStrong: textStrong ?? this.textStrong,
        text: text ?? this.text,
        textMuted: textMuted ?? this.textMuted,
        activeNavBg: activeNavBg ?? this.activeNavBg,
        activeNavFg: activeNavFg ?? this.activeNavFg,
      );

  @override
  WoxeloPalette lerp(WoxeloPalette? other, double t) {
    if (other == null) return this;
    return WoxeloPalette(
      page: Color.lerp(page, other.page, t)!,
      card: Color.lerp(card, other.card, t)!,
      border: Color.lerp(border, other.border, t)!,
      hover: Color.lerp(hover, other.hover, t)!,
      textStrong: Color.lerp(textStrong, other.textStrong, t)!,
      text: Color.lerp(text, other.text, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      activeNavBg: Color.lerp(activeNavBg, other.activeNavBg, t)!,
      activeNavFg: Color.lerp(activeNavFg, other.activeNavFg, t)!,
    );
  }
}

extension WoxeloPaletteX on BuildContext {
  WoxeloPalette get palette => Theme.of(this).extension<WoxeloPalette>()!;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
